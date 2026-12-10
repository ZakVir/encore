import Foundation

/// Why asking Claude for a transition failed. The host sees `errorDescription`; the app falls back to the rule table
/// (`AutoTransition.choose`) when this is thrown.
public enum ClaudeMixAdvisorError: Error, LocalizedError, Equatable {
    case badKey
    case busy
    case refused
    case incomplete
    case http(Int, String)
    case network(String)
    case badResponse(String)

    public var errorDescription: String? {
        switch self {
        case .badKey: "Claude didn't accept that API key."
        case .busy: "Claude is busy right now. Try again in a moment."
        case .refused: "Claude declined to pick this transition."
        case .incomplete: "Claude ran out of room before it finished its answer."
        case .http(let status, let message):
            message.isEmpty ? "Claude returned an error (\(status))." : "Claude returned an error (\(status)): \(message)"
        case .network(let description): "Couldn't reach Claude: \(description)"
        case .badResponse(let detail): "Claude's answer wasn't in the form Encore expected: \(detail)"
        }
    }
}

/// Optional "let Claude pick the transition": when the host has saved an Anthropic API key, the app asks Claude for
/// the transitions into and out of a song dropped into a playing party, instead of using the rule table.
/// Only analysis numbers and song titles/artists are sent (never audio, never file paths).
///
/// Uses the Messages API over plain HTTP; there is no Swift SDK.
public struct ClaudeMixAdvisor: Sendable {
    public static let defaultModel = "claude-opus-5-5"

    static let endpoint = URL(string: "https://api.anthropic.com/v1/messages")!
    static let apiVersion = "2026-10-21"
    static let betaHeader = "server-side-fallback-2026-07-01"
    static let timeout: TimeInterval = 120

    let apiKey: String
    let model: String
    let session: URLSession

    public init(apiKey: String, model: String = ClaudeMixAdvisor.defaultModel, session: URLSession = .shared) {
        self.apiKey = apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
        self.model = model
        self.session = session
    }

    /// Asks Claude for the transition into `new` (from `previous`) and out of it (into `next`). Either side may be nil
    /// (no neighbour). `notBeforeBar` is the earliest bar of `previous` a live transition may start on.
    public func choose(previous: Track?, new: Track, next: Track?, setName: String, setKind: MixSet.Kind,
                       maxStretchPercent: Double, notBeforeBar: Int?) async throws -> (incoming: TransitionChoice?, outgoing: TransitionChoice?) {
        if previous == nil && next == nil { return (nil, nil) }
        let body = try requestBody(previous: previous, new: new, next: next, setName: setName, setKind: setKind,
                                   maxStretchPercent: maxStretchPercent, notBeforeBar: notBeforeBar)
        var request = URLRequest(url: Self.endpoint)
        request.httpMethod = "POST"
        request.timeoutInterval = Self.timeout
        request.setValue("application/json", forHTTPHeaderField: "content-type")
        request.setValue(apiKey, forHTTPHeaderField: "x-api-key")
        request.setValue(Self.apiVersion, forHTTPHeaderField: "anthropic-version")
        request.setValue(Self.betaHeader, forHTTPHeaderField: "anthropic-beta")
        request.httpBody = body

        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await session.data(for: request)
        } catch is CancellationError {
            throw CancellationError()
        } catch {
            throw ClaudeMixAdvisorError.network(error.localizedDescription)
        }
        guard let http = response as? HTTPURLResponse else {
            throw ClaudeMixAdvisorError.badResponse("no HTTP response")
        }
        guard (200..<300).contains(http.statusCode) else {
            throw Self.httpError(status: http.statusCode, body: data)
        }
        return try Self.parse(responseData: data)
    }

    // MARK: Request

    func requestBody(previous: Track?, new: Track, next: Track?, setName: String, setKind: MixSet.Kind,
                     maxStretchPercent: Double, notBeforeBar: Int?) throws -> Data {
        let payload = SongData(previous: previous, new: new, next: next, setName: setName, setKind: setKind,
                               maxStretchPercent: maxStretchPercent, notBeforeBar: notBeforeBar)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        let json = String(decoding: try encoder.encode(payload), as: UTF8.self)
        let question = """
            Song data (JSON):
            \(json)

            Pick the transition into "new" from "previous" (incoming) and the transition out of "new" into "next" \
            (outgoing). For incoming, out_bar is a bar of "previous" and in_bar a bar of "new". For outgoing, out_bar \
            is a bar of "new" and in_bar a bar of "next". Use null for a side whose neighbour is missing.
            """
        let format: [String: Any] = ["type": "json_schema", "schema": Self.outputSchema()]
        let outputConfig: [String: Any] = ["effort": "medium", "format": format]
        let message: [String: Any] = ["role": "user", "content": question]
        let body: [String: Any] = [
            "model": model,
            "max_tokens": 16000,
            "thinking": ["type": "adaptive"],
            "output_config": outputConfig,
            "fallbacks": "default",
            "system": Self.systemPrompt,
            "messages": [message],
        ]
        return try JSONSerialization.data(withJSONObject: body, options: [.sortedKeys, .withoutEscapingSlashes])
    }

    static let systemPrompt = """
        You are an expert party DJ planning two transitions for a live party mix: into a song the host just added, \
        and out of it into the song that follows.

        Rules:
        - out_bar and in_bar must be phrase starts (start_bar) of the respective songs.
        - out_bar + length_bars must be at most bar_count + 1 of the song you leave.
        - For the incoming transition, out_bar must be at least not_before_bar (a live transition needs time to prepare).
        - Prefer leaving a song on an outro or instrumental phrase and landing on a vocal-free intro (see entry_cues \
        and vocal_activity, 0 = no vocals, 1 = lead vocal).
        - Avoid two lead vocals overlapping; check vocal_activity of both songs across the transition bars.
        - Set tempo_match true only if the tempo gap is at most max_stretch_percent.
        - Pick the technique by tempo gap and Camelot compatibility: blend or quick_blend when the keys are compatible \
        and the tempos are close; filter_sweep or echo_out when keys clash or tempos differ a lot; cut only for drama.
        - Match the set's kind: background sets want long, smooth blends; dance sets want energetic transitions; \
        ceremony and entrance sets want clean ones.
        - automation may be an empty array (the standard curves for the technique are used) or give curves for any of \
        vol_out, vol_in, low_out, low_in, hp_in, lp_out, fx_send, echo_feedback: points with t and v from 0 to 1, in \
        time order.
        - reason is one short plain sentence the host can read.
        - Return null for a side whose neighbour is missing.
        """

    /// The structured-output schema: every object lists all its properties as required and forbids extras.
    static func outputSchema() -> [String: Any] {
        func dict(_ value: [String: Any]) -> [String: Any] { value }
        func object(_ properties: [String: Any]) -> [String: Any] {
            dict(["type": "object", "properties": properties, "required": properties.keys.sorted(), "additionalProperties": false])
        }
        let point = object(["t": dict(["type": "number"]), "v": dict(["type": "number"])])
        let lane = object([
            "lane": dict(["type": "string", "enum": AutomationLane.allCases.map(\.rawValue)]),
            "points": dict(["type": "array", "items": point]),
        ])
        let choice = object([
            "technique": dict(["type": "string", "enum": Technique.allCases.map(\.rawValue)]),
            "length_bars": dict(["type": "integer"]),
            "out_bar": dict(["type": "integer"]),
            "in_bar": dict(["type": "integer"]),
            "tempo_match": dict(["type": "boolean"]),
            "automation": dict(["type": "array", "items": lane]),
            "reason": dict(["type": "string"]),
        ])
        let anyOf: [Any] = [choice, dict(["type": "null"])]
        let nullableChoice = dict(["anyOf": anyOf])
        return object(["incoming": nullableChoice, "outgoing": nullableChoice])
    }

    // MARK: Response

    static func parse(responseData: Data) throws -> (incoming: TransitionChoice?, outgoing: TransitionChoice?) {
        let message: Message
        do {
            message = try JSONDecoder().decode(Message.self, from: responseData)
        } catch {
            throw ClaudeMixAdvisorError.badResponse("the reply wasn't a message")
        }
        switch message.stopReason {
        case "refusal": throw ClaudeMixAdvisorError.refused
        case "max_tokens": throw ClaudeMixAdvisorError.incomplete
        default: break
        }
        guard let text = message.content?.first(where: { $0.type == "text" })?.text, !text.isEmpty else {
            throw ClaudeMixAdvisorError.badResponse("no text in the reply")
        }
        let answer: Answer
        do {
            answer = try JSONDecoder().decode(Answer.self, from: Data(text.utf8))
        } catch {
            throw ClaudeMixAdvisorError.badResponse("the answer wasn't the expected JSON")
        }
        return (try answer.incoming.map(convert), try answer.outgoing.map(convert))
    }

    static func httpError(status: Int, body: Data) -> ClaudeMixAdvisorError {
        let message = (try? JSONDecoder().decode(APIError.self, from: body))?.error.message ?? ""
        switch status {
        case 401, 403: return .badKey
        case 429, 529: return .busy
        default: return .http(status, message)
        }
    }

    private static func convert(_ dto: ChoiceDTO) throws -> TransitionChoice {
        guard let technique = Technique(rawValue: dto.technique) else {
            throw ClaudeMixAdvisorError.badResponse("unknown technique “\(dto.technique)”")
        }
        var lanes: [String: [CurvePoint]] = [:]
        for lane in dto.automation ?? [] {
            guard let known = AutomationLane(rawValue: lane.lane) else { continue }
            let points = lane.points
                .filter { $0.t.isFinite && $0.v.isFinite }
                .map { CurvePoint(min(max($0.t, 0), 1), min(max($0.v, 0), 1)) }
                .sorted { $0.t < $1.t }
            if !points.isEmpty { lanes[known.rawValue] = points }
        }
        let reason = dto.reason.trimmingCharacters(in: .whitespacesAndNewlines)
        return TransitionChoice(technique: technique, lengthBars: max(0, dto.lengthBars),
                                outBar: dto.outBar.flatMap { $0 >= 1 ? $0 : nil },
                                inBar: dto.inBar.flatMap { $0 >= 1 ? $0 : nil },
                                tempoMatch: dto.tempoMatch, automation: lanes.isEmpty ? nil : lanes,
                                reason: reason.isEmpty ? "Chosen by Claude." : reason)
    }

    // MARK: Wire types

    private struct Message: Decodable {
        struct Block: Decodable {
            var type: String
            var text: String?
        }
        var stopReason: String?
        var content: [Block]?

        enum CodingKeys: String, CodingKey {
            case content
            case stopReason = "stop_reason"
        }
    }

    private struct APIError: Decodable {
        struct Detail: Decodable {
            var type: String?
            var message: String?
        }
        var error: Detail
    }

    private struct Answer: Decodable {
        var incoming: ChoiceDTO?
        var outgoing: ChoiceDTO?
    }

    private struct ChoiceDTO: Decodable {
        struct Lane: Decodable {
            struct Point: Decodable {
                var t: Double
                var v: Double
            }
            var lane: String
            var points: [Point]
        }

        var technique: String
        var lengthBars: Int
        var outBar: Int?
        var inBar: Int?
        var tempoMatch: Bool
        var automation: [Lane]?
        var reason: String

        enum CodingKeys: String, CodingKey {
            case technique, automation, reason
            case lengthBars = "length_bars"
            case outBar = "out_bar"
            case inBar = "in_bar"
            case tempoMatch = "tempo_match"
        }
    }

    // MARK: What Claude is told (analysis numbers, titles and artists only)

    private struct SongData: Encodable {
        var set: SetInfo
        var maxStretchPercent: Double
        var notBeforeBar: Int?
        var previous: TrackInfo?
        var new: TrackInfo
        var next: TrackInfo?
        var gapPreviousToNewPercent: Double?
        var gapNewToNextPercent: Double?
        var keysCompatiblePreviousToNew: Bool?
        var keysCompatibleNewToNext: Bool?

        enum CodingKeys: String, CodingKey {
            case set, previous, new, next
            case maxStretchPercent = "max_stretch_percent"
            case notBeforeBar = "not_before_bar"
            case gapPreviousToNewPercent = "bpm_gap_previous_to_new_percent"
            case gapNewToNextPercent = "bpm_gap_new_to_next_percent"
            case keysCompatiblePreviousToNew = "keys_compatible_previous_to_new"
            case keysCompatibleNewToNext = "keys_compatible_new_to_next"
        }

        init(previous: Track?, new: Track, next: Track?, setName: String, setKind: MixSet.Kind,
             maxStretchPercent: Double, notBeforeBar: Int?) {
            set = SetInfo(name: setName, kind: setKind.rawValue)
            self.maxStretchPercent = ClaudeMixAdvisor.round(maxStretchPercent, places: 1)
            self.notBeforeBar = notBeforeBar
            self.previous = previous.map(TrackInfo.init)
            self.new = TrackInfo(new)
            self.next = next.map(TrackInfo.init)
            gapPreviousToNewPercent = previous.map { ClaudeMixAdvisor.gap(from: $0, to: new) }
            gapNewToNextPercent = next.map { ClaudeMixAdvisor.gap(from: new, to: $0) }
            keysCompatiblePreviousToNew = previous.map { ClaudeMixAdvisor.compatible($0, new) }
            keysCompatibleNewToNext = next.map { ClaudeMixAdvisor.compatible(new, $0) }
        }
    }

    private struct SetInfo: Encodable {
        var name: String
        var kind: String
    }

    private struct TrackInfo: Encodable {
        struct PhraseInfo: Encodable {
            var startBar: Int
            var bars: Int
            var label: String

            enum CodingKeys: String, CodingKey {
                case bars, label
                case startBar = "start_bar"
            }
        }

        struct CueInfo: Encodable {
            var rank: Int
            var bar: Int
            var label: String
            var vocalFree: Bool

            enum CodingKeys: String, CodingKey {
                case rank, bar, label
                case vocalFree = "vocal_free"
            }
        }

        struct CuePointInfo: Encodable {
            var name: String
            var bar: Int?
            var time: Double
        }

        var id: String
        var title: String
        var artist: String
        var bpm: Double
        var key: String
        var camelot: String
        var energy: Int
        var genre: String
        var duration: Double
        var barCount: Int
        var phrases: [PhraseInfo]
        var vocalActivity: [Double]
        var entryCues: [CueInfo]
        var cuePoints: [CuePointInfo]

        enum CodingKeys: String, CodingKey {
            case id, title, artist, bpm, key, camelot, energy, genre, duration, phrases
            case barCount = "bar_count"
            case vocalActivity = "vocal_activity"
            case entryCues = "entry_cues"
            case cuePoints = "cue_points"
        }

        init(_ track: Track) {
            id = track.id
            title = track.title
            artist = track.artist
            bpm = ClaudeMixAdvisor.round(track.bpm, places: 1)
            key = track.key
            camelot = track.camelot
            energy = track.energy
            genre = track.genre
            duration = ClaudeMixAdvisor.round(track.duration, places: 1)
            barCount = track.barCount
            phrases = track.phrases.map { PhraseInfo(startBar: $0.startBar, bars: $0.bars, label: $0.label.rawValue) }
            vocalActivity = track.vocalActivity.map { ClaudeMixAdvisor.round($0, places: 1) }
            entryCues = track.entryCues.map { CueInfo(rank: $0.rank, bar: $0.bar, label: $0.label, vocalFree: $0.vocalFree) }
            cuePoints = track.cuePoints.map { CuePointInfo(name: $0.name, bar: $0.bar, time: ClaudeMixAdvisor.round($0.time, places: 1)) }
        }
    }

    static func round(_ value: Double, places: Int) -> Double {
        guard value.isFinite else { return 0 }
        let factor = pow(10, Double(places))
        return (value * factor).rounded() / factor
    }

    static func gap(from a: Track, to b: Track) -> Double {
        round(abs(b.bpm - a.bpm) / max(a.bpm, 1) * 100, places: 1)
    }

    static func compatible(_ a: Track, _ b: Track) -> Bool {
        Camelot(a.camelot).flatMap { x in Camelot(b.camelot).map { x.isCompatible(with: $0) } } ?? false
    }
}

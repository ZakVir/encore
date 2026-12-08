import EncoreKit
import Foundation

/// A genre allocation in a party brief, with `share` normalized from `0` to `1`.
public struct GenreShare: Codable, Sendable, Equatable, Identifiable {
    public var id: UUID
    public var name: String
    public var share: Double

    enum CodingKeys: String, CodingKey {
        case name
        case share
    }

    public init(id: UUID = UUID(), name: String, share: Double) {
        self.id = id
        self.name = name
        self.share = share
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.id = UUID()
        self.name = try container.decode(String.self, forKey: .name)
        self.share = try container.decode(Double.self, forKey: .share)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(name, forKey: .name)
        try container.encode(share, forKey: .share)
    }
}

/// A special dance, performance, or ceremony planned in a party brief.
public struct DanceBrief: Codable, Sendable, Equatable, Identifiable {
    public var id: UUID
    public var name: String
    public var kind: Moment.Kind
    public var songs: [String]
    public var start: String?
    public var end: String?
    public var performers: String
    public var when: String
    public var holdBefore: Bool

    enum CodingKeys: String, CodingKey {
        case name
        case kind
        case songs
        case start
        case end
        case performers
        case when
        case holdBefore = "hold_before"
    }

    public init(
        id: UUID = UUID(),
        name: String = "",
        kind: Moment.Kind = .performance,
        songs: [String] = [],
        start: String? = nil,
        end: String? = nil,
        performers: String = "",
        when: String = "",
        holdBefore: Bool = true
    ) {
        self.id = id
        self.name = name
        self.kind = kind
        self.songs = songs
        self.start = start
        self.end = end
        self.performers = performers
        self.when = when
        self.holdBefore = holdBefore
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.id = UUID()
        self.name = try container.decode(String.self, forKey: .name)
        self.kind = try container.decode(Moment.Kind.self, forKey: .kind)
        self.songs = try container.decode([String].self, forKey: .songs)
        self.start = try container.decodeIfPresent(String.self, forKey: .start)
        self.end = try container.decodeIfPresent(String.self, forKey: .end)
        self.performers = try container.decode(String.self, forKey: .performers)
        self.when = try container.decode(String.self, forKey: .when)
        self.holdBefore = try container.decode(Bool.self, forKey: .holdBefore)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(name, forKey: .name)
        try container.encode(kind, forKey: .kind)
        try container.encode(songs, forKey: .songs)
        try container.encodeIfPresent(start, forKey: .start)
        try container.encodeIfPresent(end, forKey: .end)
        try container.encode(performers, forKey: .performers)
        try container.encode(when, forKey: .when)
        try container.encode(holdBefore, forKey: .holdBefore)
    }
}

/// The party brief saved to `~/Music/Encore/Briefs/<party>/brief.json` and handed to the AI DJ.
public struct PartyBrief: Codable, Sendable, Equatable {
    public var event: Event
    public var genres: [GenreShare]
    public var yourSongs: [String]
    public var mustPlay: [String]
    public var dances: [DanceBrief]
    public var announcements: [String]
    public var doNotPlay: [String]
    public var rules: Rules

    enum CodingKeys: String, CodingKey {
        case event
        case genres
        case yourSongs = "your_songs"
        case mustPlay = "must_play"
        case dances
        case announcements
        case doNotPlay = "do_not_play"
        case rules
    }

    public init(
        event: Event = Event(
            name: "Cousin's Party",
            date: "2026-12-20",
            timezone: TimeZone.current.identifier,
            venue: "Community Hall",
            startTime: "18:00",
            runOfShow: [
                RunOfShowItem(time: "18:00", label: "Cocktail Hour"),
                RunOfShowItem(time: "19:00", label: "Couple's Entrance"),
                RunOfShowItem(time: "21:30", label: "Cake Cutting")
            ]
        ),
        genres: [GenreShare] = [
            GenreShare(name: "Bollywood", share: 0.35),
            GenreShare(name: "Bhangra", share: 0.25),
            GenreShare(name: "Hip-Hop", share: 0.20),
            GenreShare(name: "Pop Throwbacks", share: 0.12),
            GenreShare(name: "House", share: 0.08)
        ],
        yourSongs: [String] = [
            "Dil Nachda — Your pick",
            "Golden Hour Bhangra — Kiran Dhillon",
            "Saffron Skies — Arjun Mehra"
        ],
        mustPlay: [String] = [
            "Couple's entrance · 7:00 PM · Saffron Skies",
            "Cake cutting · 9:30 PM · Slow song",
            "Last song · 10:55 PM · One More Song"
        ],
        dances: [DanceBrief] = [
            DanceBrief(
                name: "Family Dance Medley",
                kind: .performance,
                songs: ["Saffron Skies", "Golden Hour Bhangra"],
                start: "0:00",
                end: "1:00",
                performers: "The cousins, The aunties",
                when: "After Warm-up",
                holdBefore: true
            )
        ],
        announcements: [String] = [
            "Toasts after the Family Dance Medley · music waits",
            "Cake cutting speech · music waits"
        ],
        doNotPlay: [String] = [],
        rules: Rules = Rules()
    ) {
        self.event = event
        self.genres = genres
        self.yourSongs = yourSongs
        self.mustPlay = mustPlay
        self.dances = dances
        self.announcements = announcements
        self.doNotPlay = doNotPlay
        self.rules = rules
    }

    /// Saves a `PartyBrief` to `<folder>/<sanitized-event-name>/brief.json`.
    @discardableResult
    public static func save(_ brief: PartyBrief, to folder: URL) throws -> URL {
        let safeName = brief.event.name
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "/", with: "-")
        let partyFolder = folder.appending(path: safeName.isEmpty ? "Untitled Party" : safeName)
        try FileManager.default.createDirectory(at: partyFolder, withIntermediateDirectories: true)
        let destination = partyFolder.appending(path: "brief.json")

        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        let data = try encoder.encode(brief)
        try data.write(to: destination, options: .atomic)
        return destination
    }

    /// Convenience instance wrapper for `PartyBrief.save(_:to:)`.
    @discardableResult
    public func save(to folder: URL) throws -> URL {
        try Self.save(self, to: folder)
    }

    /// Returns a filled-in version of the `>>> REPLACE` sections of the AI DJ mixing prompt.
    public func mixingPrompt() -> String {
        let safePartyName = event.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? "Untitled Party"
            : event.name.trimmingCharacters(in: .whitespacesAndNewlines)

        let runOfShowText = event.runOfShow.isEmpty
            ? "None specified"
            : event.runOfShow.map { "\($0.time) \($0.label)" }.joined(separator: "; ")

        let genresText = genres.isEmpty
            ? "- Open format"
            : genres.map { "- \($0.name): \(Int(($0.share * 100).rounded()))%" }.joined(separator: "\n")

        let yourSongsText = yourSongs.filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty }.isEmpty
            ? "- None specified"
            : yourSongs.filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty }
                .map { "- \($0)" }
                .joined(separator: "\n")

        let mustPlayText = mustPlay.filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty }.isEmpty
            ? "- None specified"
            : mustPlay.filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty }
                .map { "- \($0)" }
                .joined(separator: "\n")

        let dancesText = dances.isEmpty
            ? "- None specified"
            : dances.map { dance in
                let songList = dance.songs.isEmpty ? "TBD" : dance.songs.joined(separator: ", ")
                let range: String
                if let start = dance.start, !start.isEmpty, let end = dance.end, !end.isEmpty {
                    range = " (\(start)–\(end))"
                } else {
                    range = ""
                }
                let hold = dance.holdBefore ? "hold point before" : "continuous"
                return "- \(dance.name) · \(dance.kind.rawValue) · \(songList)\(range) · \(dance.when) · \(hold) · performers: \(dance.performers)"
            }.joined(separator: "\n")

        let announcementsText = announcements.filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty }.isEmpty
            ? "- None"
            : announcements.filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty }
                .map { "- \($0)" }
                .joined(separator: "\n")

        let doNotPlayText = doNotPlay.filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty }.isEmpty
            ? "- None"
            : doNotPlay.filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty }
                .map { "- \($0)" }
                .joined(separator: "\n")

        return """
        You are a world-class open-format party DJ AND a senior audio/Python engineer. Turn my songs into a mix that sounds like a $500–1,000/hour professional DJ played it live, including every special dance moment, and compile the whole party into ONE `.encore` file that the Encore app imports automatically. Work autonomously. Stop only where this prompt says STOP, or if something is truly blocking.

        ## Inputs
        - MUSIC_FOLDER = "~/Music/PartySongs"
        - BRIEF = "~/Music/Encore/Briefs/\(safePartyName)/brief.json"

        ## Event
        - Whose party / occasion: \(safePartyName)
        - Date and start time: \(event.date) \(event.startTime ?? "18:00") (\(event.timezone))
        - Venue: \(event.venue ?? "TBD")
        - Run of show (times): \(runOfShowText)

        ## Genres (share of the night)
        \(genresText)

        ## My songs (always kept, even if explicit)
        \(yourSongsText)

        ## Must-play moments
        \(mustPlayText)

        ## Special dances & ceremonies
        \(dancesText)

        ## Announcements / speeches
        \(announcementsText)

        ## Do-not-play
        \(doNotPlayText)

        ## Rules
        - User picks always allowed (even if explicit): \(rules.userPicksAlwaysAllowed ? "yes" : "no")
        - AI additions must be CLEAN: \(rules.additionsMustBeClean ? "yes" : "no")
        - Lyric profanity blur: \(rules.lyricBlur ? "yes" : "no")
        - No same artist back-to-back: \(rules.noSameArtistBackToBack ? "yes" : "no")
        - Max tempo stretch: \(Int(rules.maxStretchPercent.rounded()))%

        Follow `HANDOFF_PROMPT.md` and `Format/encore.schema.json`, validate with `encore validate`, test skips with `encore skiptest --count 500`, and save the finished package to `~/Music/Encore/Mixes/\(safePartyName).encore`.
        """
    }
}

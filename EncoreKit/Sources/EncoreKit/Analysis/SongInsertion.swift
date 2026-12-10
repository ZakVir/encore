import Foundation

/// A song the app analysed itself (dropped in by the host): the track with its beat grid, phrases, key, energy,
/// vocal estimate and entry cues, plus a waveform for drawing.
public struct AnalyzedTrack: Sendable {
    public var track: Track
    public var waveform: WaveformFile?

    public init(track: Track, waveform: WaveformFile? = nil) {
        self.track = track
        self.waveform = waveform
    }
}

/// How one song should go into the next: what the rule table (or Claude) picked. Bars are 1-based; `outBar` must be
/// a phrase start of the outgoing song and `inBar` one of the incoming song (nil = choose automatically).
public struct TransitionChoice: Codable, Sendable, Equatable {
    public var technique: Technique
    public var lengthBars: Int
    public var outBar: Int?
    public var inBar: Int?
    /// Stretch the incoming song to the outgoing tempo during the blend (only within `max_stretch_percent`).
    public var tempoMatch: Bool
    /// Optional automation curves (lane → points over 0…1); nil = the standard curves for the technique.
    public var automation: [String: [CurvePoint]]?
    public var reason: String

    enum CodingKeys: String, CodingKey {
        case technique, automation, reason
        case lengthBars = "length_bars"
        case outBar = "out_bar"
        case inBar = "in_bar"
        case tempoMatch = "tempo_match"
    }

    public init(technique: Technique, lengthBars: Int, outBar: Int? = nil, inBar: Int? = nil, tempoMatch: Bool = false,
                automation: [String: [CurvePoint]]? = nil, reason: String) {
        self.technique = technique
        self.lengthBars = lengthBars
        self.outBar = outBar
        self.inBar = inBar
        self.tempoMatch = tempoMatch
        self.automation = automation
        self.reason = reason
    }
}

// MARK: - Automatic transitions

/// The rule table for transitions into and out of a song added on the fly (same thinking as Emergency Skip):
/// tempos within the stretch limit and compatible keys blend with tempo matching; close tempos with clashing keys
/// filter-sweep; big tempo gaps echo out. Always on phrase starts, so the file stays valid.
public enum AutoTransition {
    public static func choose(from a: Track, to b: Track, maxStretchPercent: Double = 6) -> TransitionChoice {
        let gap = abs(b.bpm - a.bpm) / max(a.bpm, 1) * 100
        let keys = Camelot(a.camelot).flatMap { x in Camelot(b.camelot).map { x.isCompatible(with: $0) } } ?? false
        if gap <= maxStretchPercent && keys {
            return TransitionChoice(technique: .blend, lengthBars: 8, tempoMatch: gap > 0.1,
                                    reason: "\(a.camelot) → \(b.camelot) and \(Int(a.bpm.rounded())) → \(Int(b.bpm.rounded())) BPM: an 8-bar blend with a bass swap, tempo-matched.")
        }
        if gap <= maxStretchPercent {
            return TransitionChoice(technique: .filterSweep, lengthBars: 4, tempoMatch: gap > 0.1,
                                    reason: "\(a.camelot) and \(b.camelot) clash: a 4-bar filter sweep so the keys don't overlap.")
        }
        return TransitionChoice(technique: .echoOut, lengthBars: 4,
                                reason: "\(Int(a.bpm.rounded())) → \(Int(b.bpm.rounded())) BPM is too far to blend: a 4-bar echo out, then a clean entry.")
    }

    /// The latest phrase start in `track` where a `lengthBars` transition fits and that starts at or after `notBefore`
    /// seconds into the song (live insertions need time to prepare).
    public static func outBar(in track: Track, lengthBars: Int, notBefore: Double = 0) -> Int? {
        let limit = track.barCount + 1 - lengthBars
        return track.phrases.map(\.startBar).sorted().last { bar in
            bar >= 1 && bar <= limit && (track.time(ofBar: bar) ?? -1) >= notBefore
        }
    }

    /// Builds a valid transition from `a` to `b` following `choice`, shortening it if needed to fit.
    /// Nil if no phrase start of `a` at or after `notBefore` can take even a 1-bar transition.
    public static func make(id: String, from a: Track, to b: Track, choice: TransitionChoice, notBefore: Double = 0,
                            rules: Rules = Rules()) -> Transition? {
        let wanted = max(choice.technique == .cut ? 0 : 1, choice.lengthBars)
        let lengths = ([wanted] + [16, 8, 4, 2, 1].filter { $0 < wanted }).filter { $0 >= 0 }
        var picked: (out: Int, length: Int)?
        for length in lengths {
            if let out = choice.outBar, a.phrases.contains(where: { $0.startBar == out }),
               out + length <= a.barCount + 1, (a.time(ofBar: out) ?? -1) >= notBefore {
                picked = (out, length)
                break
            }
            if let out = outBar(in: a, lengthBars: length, notBefore: notBefore) {
                picked = (out, length)
                break
            }
        }
        guard let picked else { return nil }
        let starts = b.phrases.map(\.startBar).sorted()
        let inBar = choice.inBar.flatMap { bar in starts.contains(bar) && bar <= b.barCount ? bar : nil } ?? starts.first ?? 1
        let gap = abs(b.bpm - a.bpm) / max(b.bpm, 1) * 100
        let tempoPlan = choice.tempoMatch && gap > 0.1 && gap <= rules.maxStretchPercent && picked.length > 0
            ? TempoPlan(fromBPM: a.bpm, toBPM: a.bpm, curve: .sCurve, rampBackBars: 16) : nil
        let automation = choice.automation ?? Curves.standard(for: choice.technique)
        return Transition(id: id, from: a.id, to: b.id, technique: choice.technique, outBar: picked.out, inBar: inBar,
                          lengthBars: picked.length, tempoPlan: tempoPlan, automation: automation,
                          stems: StemChoice(), reason: choice.reason, qc: QCResult(status: .unchecked), dirty: true)
    }
}

// MARK: - Adding a song to the night

public enum SongInsertionError: Error, LocalizedError, Equatable {
    case unknownSet(String)
    case performanceSet(String)
    case unknownTrack(String)
    case noRoom(String)

    public var errorDescription: String? {
        switch self {
        case .unknownSet(let id): "There's no set “\(id)” in this party."
        case .performanceSet(let name): "“\(name)” is a performance and plays exactly as cut, so songs can't be added to it."
        case .unknownTrack(let id): "“\(id)” isn't in this set."
        case .noRoom(let title): "“\(title)” is too close to its end to mix out of. Try again on the next song."
        }
    }
}

/// Puts a new song into a set's plan, with transitions in and out, so the file stays valid.
public enum SongInsertion {
    public enum Placement: Sendable, Equatable {
        /// Right after this song in this set ("Play Next" uses the song playing now).
        case after(trackID: String, setID: String)
        /// At the end of a set (before its loop back or its way into the next set).
        case endOfSet(String)

        public var setID: String {
            switch self {
            case .after(_, let setID): setID
            case .endOfSet(let setID): setID
            }
        }
    }

    public struct Result: Sendable {
        public var manifest: Manifest
        public var trackID: String
        public var incoming: Transition?
        public var outgoing: Transition?
        /// One plain-English line for the host, e.g. "Echo out of Saffron Skies at bar 25, then a blend into …".
        public var summary: String
    }

    /// The songs either side of where `placement` puts a new song (for Claude, and for showing the plan first).
    public static func neighbours(in manifest: Manifest, placement: Placement) -> (previous: Track?, next: Track?) {
        guard let spot = try? locate(manifest: manifest, placement: placement) else { return (nil, nil) }
        return (spot.previous.flatMap { manifest.tracks[$0] }, spot.next.flatMap { manifest.tracks[$0] })
    }

    /// A short, unique track id from the title, e.g. "midnight-baraat" or "midnight-baraat-2".
    public static func uniqueID(for title: String, in manifest: Manifest) -> String {
        let slug = title.lowercased().map { $0.isLetter || $0.isNumber ? $0 : "-" }.reduce(into: "") { result, ch in
            if ch == "-", result.last == "-" { return }
            result.append(ch)
        }.trimmingCharacters(in: CharacterSet(charactersIn: "-"))
        let base = slug.isEmpty ? "song" : String(slug.prefix(40))
        var id = base
        var n = 2
        while manifest.tracks[id] != nil { id = "\(base)-\(n)"; n += 1 }
        return id
    }

    struct Spot {
        var setIndex: Int
        var blockIndex: Int
        /// Insert at this entry index in the block.
        var entryIndex: Int
        var previous: String?
        var next: String?
        /// The next song is past the set's end (its loop back, or the next set's first song).
        var nextIsLoop = false
        var nextIsExit = false
    }

    static func locate(manifest: Manifest, placement: Placement) throws -> Spot {
        guard let setIndex = manifest.sets.firstIndex(where: { $0.id == placement.setID }) else {
            throw SongInsertionError.unknownSet(placement.setID)
        }
        let set = manifest.sets[setIndex]
        let mainBlocks = set.timeline.indices.filter { set.timeline[$0].kind == .main }
        func following(block: Int, entry: Int) -> (id: String?, loop: Bool, exit: Bool) {
            if entry + 1 < set.timeline[block].entries.count { return (set.timeline[block].entries[entry + 1].trackID, false, false) }
            if block + 1 < set.timeline.count {
                let nextBlock = set.timeline[block + 1]
                return (nextBlock.kind == .main ? nextBlock.entries.first?.trackID : nil, false, false)
            }
            switch set.end.mode {
            case .loop: return (set.firstTrackID, true, false)
            case .nextSet: return (manifest.nextSet(after: set.id)?.firstTrackID, false, true)
            default: return (nil, false, false)
            }
        }
        switch placement {
        case .after(let trackID, _):
            for block in set.timeline.indices {
                if let entry = set.timeline[block].entries.firstIndex(where: { $0.trackID == trackID }) {
                    let next = following(block: block, entry: entry)
                    return Spot(setIndex: setIndex, blockIndex: block, entryIndex: entry + 1, previous: trackID,
                                next: next.id, nextIsLoop: next.loop, nextIsExit: next.exit)
                }
            }
            throw SongInsertionError.unknownTrack(trackID)
        case .endOfSet:
            guard let block = mainBlocks.last(where: { !set.timeline[$0].entries.isEmpty }) ?? mainBlocks.last else {
                // A set with no song block yet: start one.
                return Spot(setIndex: setIndex, blockIndex: -1, entryIndex: 0, previous: nil, next: nil)
            }
            let entries = set.timeline[block].entries
            if entries.isEmpty { return Spot(setIndex: setIndex, blockIndex: block, entryIndex: 0, previous: nil, next: nil) }
            let next = block == set.timeline.indices.last ? following(block: block, entry: entries.count - 1) : (nil, false, false)
            return Spot(setIndex: setIndex, blockIndex: block, entryIndex: entries.count, previous: entries.last?.trackID,
                        next: next.0, nextIsLoop: next.1, nextIsExit: next.2)
        }
    }

    /// Adds `analyzed` to `manifest` at `placement`, with an incoming transition from the previous song and an
    /// outgoing one into the next (or the set's loop / way into the next set). `notBefore` is the earliest point in
    /// the previous song (seconds) where the incoming transition may start (live: a few seconds from now).
    public static func insert(_ analyzed: AnalyzedTrack, into manifest: Manifest, placement: Placement, notBefore: Double = 0,
                              incomingChoice: TransitionChoice? = nil, outgoingChoice: TransitionChoice? = nil) throws -> Result {
        var manifest = manifest
        let spot = try locate(manifest: manifest, placement: placement)
        let set = manifest.sets[spot.setIndex]
        guard set.kind != .performance else { throw SongInsertionError.performanceSet(set.name) }
        var track = analyzed.track
        if let bench = manifest.tracks[track.id], bench.file == track.file {
            // A bench song (already in the file, in no set): placed as it is, with the mini's full analysis.
            track = bench
        } else {
            if manifest.tracks[track.id] != nil { track.id = uniqueID(for: track.title, in: manifest) }
            track.userAdded = true
            manifest.tracks[track.id] = track
        }

        func existing(_ from: String, _ to: String) -> Transition? {
            manifest.transitions.first { $0.from == from && $0.to == to }
        }
        func uniqueTransitionID(_ base: String) -> String {
            var id = base, n = 2
            while manifest.transitions.contains(where: { $0.id == id }) { id = "\(base)-\(n)"; n += 1 }
            return id
        }

        // Into the new song.
        var incoming: Transition?
        if let previousID = spot.previous, let previous = manifest.tracks[previousID] {
            let choice = incomingChoice ?? AutoTransition.choose(from: previous, to: track, maxStretchPercent: manifest.rules.maxStretchPercent)
            guard let made = AutoTransition.make(id: uniqueTransitionID("tr-\(track.id)-in"), from: previous, to: track,
                                                 choice: choice, notBefore: notBefore, rules: manifest.rules) else {
                throw SongInsertionError.noRoom(previous.title)
            }
            manifest.transitions.removeAll { $0.from == previousID && $0.to == track.id }
            manifest.transitions.append(made)
            incoming = made
        }
        // Out of the new song, into whatever came next.
        var outgoing: Transition?
        if let nextID = spot.next, let next = manifest.tracks[nextID] {
            if let reuse = existing(track.id, nextID) {
                outgoing = reuse
            } else {
                let choice = outgoingChoice ?? AutoTransition.choose(from: track, to: next, maxStretchPercent: manifest.rules.maxStretchPercent)
                outgoing = AutoTransition.make(id: uniqueTransitionID("tr-\(track.id)-out"), from: track, to: next,
                                               choice: choice, rules: manifest.rules)
                if let outgoing { manifest.transitions.append(outgoing) }
            }
        }

        // The entry, and the block's transition list rebuilt for its new neighbours.
        var timeline = manifest.sets[spot.setIndex].timeline
        if spot.blockIndex < 0 {
            timeline.append(Block(id: uniqueBlockID("b-\(set.id)", manifest), name: set.name, plannedStart: 0,
                                  entries: [BlockEntry(trackID: track.id)]))
        } else {
            var block = timeline[spot.blockIndex]
            block.entries.insert(BlockEntry(trackID: track.id), at: spot.entryIndex)
            let ids = block.entries.map(\.trackID)
            var transitionIDs: [String] = zip(ids, ids.dropFirst()).compactMap { pair in
                (pair.0 == spot.previous && pair.1 == track.id ? incoming : nil)?.id
                    ?? (pair.0 == track.id && pair.1 == spot.next ? outgoing : nil)?.id
                    ?? existing(pair.0, pair.1)?.id
            }
            // The hand-off out of the block (into the next block, the loop, or the next set) goes last.
            if let last = ids.last, last == track.id, let outgoing {
                transitionIDs.append(outgoing.id)
            } else if let handOff = block.transitionIDs.last.flatMap({ id in manifest.transition(id: id) }),
                      handOff.from == ids.last, !ids.dropLast().contains(handOff.to) {
                transitionIDs.append(handOff.id)
            }
            block.transitionIDs = transitionIDs
            timeline[spot.blockIndex] = block
        }
        manifest.sets[spot.setIndex].timeline = timeline
        // A new last song takes over the loop back / the way into the next set.
        if let outgoing, spot.entryIndex >= 0, isLastSong(track.id, in: manifest.sets[spot.setIndex]) {
            if spot.nextIsLoop { manifest.sets[spot.setIndex].end.loopTransitionID = outgoing.id }
            if spot.nextIsExit { manifest.sets[spot.setIndex].end.exitTransitionID = outgoing.id }
        }
        let summary = describe(track: track, incoming: incoming, outgoing: outgoing, manifest: manifest)
        return Result(manifest: manifest, trackID: track.id, incoming: incoming, outgoing: outgoing, summary: summary)
    }

    static func isLastSong(_ id: String, in set: MixSet) -> Bool { set.lastTrackID == id }

    /// Songs in the file that no set plays (the bench of likely requests, analysed ahead of the party).
    public static func bench(in manifest: Manifest) -> [Track] {
        let played = Set(manifest.sets.flatMap(\.playOrder))
        let inMoments = Set(manifest.moments.flatMap { $0.audio.compactMap(\.trackID) })
        return manifest.tracks.values.filter { !played.contains($0.id) && !inMoments.contains($0.id) }
            .sorted { $0.title.localizedStandardCompare($1.title) == .orderedAscending }
    }

    /// How well `track` fits between `before` and `after` (lower is better): key clashes, tempo gaps beyond the
    /// stretch limit, energy jumps and genre changes on either side.
    public static func fitCost(_ track: Track, between before: Track, and after: Track?, maxStretchPercent: Double = 6) -> Double {
        func pair(_ a: Track, _ b: Track) -> Double {
            let keys = Camelot(a.camelot).flatMap { x in Camelot(b.camelot).map { x.isCompatible(with: $0) } } ?? false
            let gap = abs(b.bpm - a.bpm) / max(a.bpm, 1) * 100
            let half = min(abs(b.bpm * 2 - a.bpm), abs(b.bpm / 2 - a.bpm)) / max(a.bpm, 1) * 100
            let tempo = gap <= maxStretchPercent ? gap / maxStretchPercent * 0.5 : (half <= maxStretchPercent ? 1 : 1.5 + min(gap, 40) / 40)
            let energy = Double(abs(a.energy - b.energy)) / 3
            let genre = a.genre.caseInsensitiveCompare(b.genre) == .orderedSame || a.genre == "Unknown" || b.genre == "Unknown" ? 0 : 0.5
            return (keys ? 0 : 1) + tempo + energy + genre
        }
        return pair(before, track) + (after.map { pair(track, $0) } ?? 0)
    }

    static func uniqueBlockID(_ base: String, _ manifest: Manifest) -> String {
        let all = Set(manifest.timeline.map(\.id))
        var id = base, n = 2
        while all.contains(id) { id = "\(base)-\(n)"; n += 1 }
        return id
    }

    static func describe(track: Track, incoming: Transition?, outgoing: Transition?, manifest: Manifest) -> String {
        func name(_ id: String) -> String { manifest.tracks[id]?.title ?? id }
        var parts: [String] = []
        if let incoming {
            parts.append("\(incoming.technique.displayName) out of \(name(incoming.from)) at bar \(incoming.outBar) (\(incoming.lengthBars) bars)")
        }
        if let outgoing {
            parts.append("then \(outgoing.technique.displayName.lowercased()) into \(name(outgoing.to)) at bar \(outgoing.outBar)")
        }
        let tempo = "\(Int(track.bpm.rounded())) BPM, \(track.key.isEmpty ? track.camelot : "\(track.key) (\(track.camelot))")"
        return parts.isEmpty ? "\(track.title): \(tempo)." : "\(track.title): \(tempo). \(parts.joined(separator: ", "))."
    }
}

// MARK: - Package files

extension EncorePackage {
    /// Copies `source` into `tracks/<id>.<ext>` and writes `waveforms/<id>.json`; returns the track with its paths set.
    public func addAudio(from source: URL, analyzed: AnalyzedTrack, id: String) throws -> Track {
        let fm = FileManager.default
        let ext = source.pathExtension.isEmpty ? "m4a" : source.pathExtension.lowercased()
        let relative = "tracks/\(id).\(ext)"
        let destination = resolve(relative)
        try fm.createDirectory(at: destination.deletingLastPathComponent(), withIntermediateDirectories: true)
        if fm.fileExists(atPath: destination.path) { try fm.removeItem(at: destination) }
        let accessing = source.startAccessingSecurityScopedResource()
        defer { if accessing { source.stopAccessingSecurityScopedResource() } }
        try fm.copyItem(at: source, to: destination)
        var track = analyzed.track
        track.id = id
        track.file = relative
        if var waveform = analyzed.waveform {
            waveform.trackID = id
            let path = "waveforms/\(id).json"
            try fm.createDirectory(at: resolve("waveforms"), withIntermediateDirectories: true)
            try EncoreCoding.encoder().encode(waveform).write(to: resolve(path), options: .atomic)
            track.waveform = path
        }
        return track
    }
}

import Foundation

public struct ValidationIssue: Codable, Sendable, Equatable, CustomStringConvertible {
    public enum Severity: String, Codable, Sendable { case error, warning }

    public var severity: Severity
    /// Stable machine code, e.g. `E104_MISSING_FILE`.
    public var code: String
    /// JSON path, e.g. `transitions[3].out_bar`.
    public var path: String
    public var message: String

    public var description: String { "\(severity == .error ? "Error" : "Warning") \(code) at \(path): \(message)" }
}

public struct ValidationReport: Codable, Sendable {
    public var issues: [ValidationIssue]

    public init(issues: [ValidationIssue]) {
        self.issues = issues
    }

    public var errors: [ValidationIssue] { issues.filter { $0.severity == .error } }
    public var warnings: [ValidationIssue] { issues.filter { $0.severity == .warning } }
    public var isValid: Bool { errors.isEmpty }

    /// Numbered, plain-English text for the "Copy Errors" button and the CLI.
    public var readableText: String {
        guard !issues.isEmpty else { return "Valid. No problems found." }
        return issues.enumerated().map { index, issue in "\(index + 1). \(issue)" }.joined(separator: "\n")
    }
}

/// Integrity checks for a manifest, and optionally the files in its package.
public struct Validator: Sendable {
    public var packageURL: URL?
    /// Phrase-boundary tolerance for transitions, in bars.
    public var phraseToleranceBars = 0

    public init(packageURL: URL? = nil) {
        self.packageURL = packageURL
    }

    public static func validate(package url: URL) -> ValidationReport {
        do {
            let package = try EncorePackage.load(from: url)
            return Validator(packageURL: url).validate(package.manifest)
        } catch {
            let message = (error as? LocalizedError)?.errorDescription ?? "\(error)"
            return ValidationReport(issues: [ValidationIssue(severity: .error, code: "E001_UNREADABLE", path: "(file)", message: message)])
        }
    }

    // swiftlint:disable:next function_body_length cyclomatic_complexity
    public func validate(_ manifest: Manifest) -> ValidationReport {
        var issues: [ValidationIssue] = []
        func error(_ code: String, _ path: String, _ message: String) {
            issues.append(ValidationIssue(severity: .error, code: code, path: path, message: message))
        }
        func warn(_ code: String, _ path: String, _ message: String) {
            issues.append(ValidationIssue(severity: .warning, code: code, path: path, message: message))
        }

        if manifest.format != Manifest.formatName { error("E002_FORMAT", "format", "must be \"encore\"") }
        if manifest.version < 1 || manifest.version > Manifest.currentVersion {
            error("E003_VERSION", "version", "unsupported version \(manifest.version)")
        }
        if manifest.event.name.trimmingCharacters(in: .whitespaces).isEmpty {
            error("E010_EVENT_NAME", "event.name", "the party needs a name")
        }
        if TimeZone(identifier: manifest.event.timezone) == nil {
            warn("W011_TIMEZONE", "event.timezone", "“\(manifest.event.timezone)” isn’t a known IANA time zone")
        }

        // Tracks
        let referencedTracks = Set(manifest.playOrder)
            .union(manifest.moments.flatMap { $0.audio.compactMap(\.trackID) })
        for (key, track) in manifest.tracks.sorted(by: { $0.key < $1.key }) {
            let path = "tracks.\(key)"
            if track.id != key { error("E100_TRACK_ID", "\(path).id", "id “\(track.id)” must match its key “\(key)”") }
            if track.duration <= 0 { error("E101_DURATION", "\(path).duration", "must be greater than 0") }
            if !(40...220).contains(track.bpm) { error("E102_BPM", "\(path).bpm", "\(track.bpm) is outside 40–220") }
            if Camelot(track.camelot) == nil { error("E103_CAMELOT", "\(path).camelot", "“\(track.camelot)” isn’t a Camelot code like 8A") }
            if !(1...10).contains(track.energy) { error("E105_ENERGY", "\(path).energy", "must be 1–10") }
            checkFile(track.file, "\(path).file", required: true, &issues)
            for (name, file) in [("analysis", track.analysis), ("lyrics", track.lyrics), ("waveform", track.waveform), ("art", track.art)] {
                if let file { checkFile(file, "\(path).\(name)", required: true, &issues) }
            }
            for stem in track.stems?.allPaths ?? [] { checkFile(stem, "\(path).stems", required: true, &issues) }

            // Skip data (B5)
            let grid = track.beatgrid
            if grid.beats.isEmpty || grid.downbeats.isEmpty {
                error("E110_BEATGRID", "\(path).beatgrid", "beats and downbeats are required for Emergency Skip")
            } else {
                if !isAscending(grid.beats) { error("E111_BEATGRID_ORDER", "\(path).beatgrid.beats", "must be strictly ascending") }
                if !isAscending(grid.downbeats) { error("E111_BEATGRID_ORDER", "\(path).beatgrid.downbeats", "must be strictly ascending") }
                if let last = grid.beats.last, last > track.duration + 0.05 {
                    error("E112_BEATGRID_RANGE", "\(path).beatgrid.beats", "last beat \(last)s is after the track ends (\(track.duration)s)")
                }
                let period = 60 / track.bpm
                if grid.beats.count > 8 {
                    let measured = (grid.beats[grid.beats.count - 1] - grid.beats[0]) / Double(grid.beats.count - 1)
                    if abs(measured - period) / period > 0.08 {
                        warn("W113_BPM_GRID", "\(path).bpm", "bpm \(track.bpm) doesn’t match the beat grid (≈\(Int((60 / measured).rounded())) BPM); check half/double time")
                    }
                }
            }
            if track.phrases.isEmpty { error("E120_PHRASES", "\(path).phrases", "phrase starts are required for Emergency Skip") }
            for (index, phrase) in track.phrases.enumerated() where phrase.startBar < 1 || phrase.startBar > max(grid.downbeats.count, 1) {
                error("E121_PHRASE_RANGE", "\(path).phrases[\(index)].start_bar", "bar \(phrase.startBar) is outside the track (1–\(grid.downbeats.count))")
            }
            if !track.vocalActivity.isEmpty, abs(track.vocalActivity.count - grid.downbeats.count) > 1 {
                warn("W130_VOCAL_ACTIVITY", "\(path).vocal_activity", "has \(track.vocalActivity.count) values but the track has \(grid.downbeats.count) bars")
            }
            if track.vocalActivity.isEmpty { warn("W131_VOCAL_ACTIVITY", "\(path).vocal_activity", "missing; skips can’t avoid vocal clashes") }
            if referencedTracks.contains(key) {
                if !(3...5).contains(track.entryCues.count) {
                    error("E140_ENTRY_CUES", "\(path).entry_cues", "needs 3–5 ranked entry cues (has \(track.entryCues.count))")
                }
                if track.stems?.instrumental == nil {
                    warn("W141_INSTRUMENTAL", "\(path).stems.instrumental", "no instrumental stem; skips can’t drop vocals out instantly")
                }
            }
            let phraseStarts = Set(track.phrases.map(\.startBar))
            for (index, cue) in track.entryCues.enumerated() {
                if let expected = track.time(ofBar: cue.bar), abs(expected - cue.time) > 0.02 {
                    error("E142_ENTRY_CUE_GRID", "\(path).entry_cues[\(index)]", "time \(cue.time)s isn’t on bar \(cue.bar)’s downbeat (\(expected)s)")
                }
                if !phraseStarts.isEmpty, !phraseStarts.contains(cue.bar) {
                    warn("W143_ENTRY_CUE_PHRASE", "\(path).entry_cues[\(index)]", "bar \(cue.bar) isn’t a phrase start")
                }
            }
            if manifest.rules.additionsMustBeClean, !track.userAdded, track.cleanStatus != .clean, referencedTracks.contains(key) {
                error("E150_CLEAN_RULE", "\(path).clean_status", "“\(track.title)” was added by the AI DJ but is \(track.cleanStatus.rawValue); additions must be CLEAN")
            }
        }

        // Transitions
        var transitionIDs = Set<String>()
        for (index, transition) in manifest.transitions.enumerated() {
            let path = "transitions[\(index)]"
            if !transitionIDs.insert(transition.id).inserted { error("E200_DUPLICATE_ID", "\(path).id", "duplicate transition id “\(transition.id)”") }
            guard let from = manifest.tracks[transition.from] else {
                error("E201_UNKNOWN_TRACK", "\(path).from", "unknown track “\(transition.from)”"); continue
            }
            guard let to = manifest.tracks[transition.to] else {
                error("E201_UNKNOWN_TRACK", "\(path).to", "unknown track “\(transition.to)”"); continue
            }
            if transition.lengthBars < 0 { error("E202_LENGTH", "\(path).length_bars", "can’t be negative") }
            if transition.outBar < 1 || transition.outBar + transition.lengthBars > from.barCount + 1 {
                error("E203_OUT_BAR", "\(path).out_bar", "bars \(transition.outBar)–\(transition.outBar + transition.lengthBars) don’t fit in “\(from.title)” (\(from.barCount) bars)")
            }
            if transition.inBar < 1 || transition.inBar > to.barCount {
                error("E204_IN_BAR", "\(path).in_bar", "bar \(transition.inBar) is outside “\(to.title)” (\(to.barCount) bars)")
            }
            if !onPhrase(transition.outBar, from) {
                error("E205_PHRASE_BOUNDARY", "\(path).out_bar", "bar \(transition.outBar) isn’t a phrase start in “\(from.title)”")
            }
            if !onPhrase(transition.inBar, to) {
                error("E205_PHRASE_BOUNDARY", "\(path).in_bar", "bar \(transition.inBar) isn’t a phrase start in “\(to.title)”")
            }
            for (lane, points) in transition.automation {
                if AutomationLane(rawValue: lane) == nil { warn("W210_LANE", "\(path).automation.\(lane)", "unknown automation lane") }
                if !isAscending(points.map(\.t), allowEqual: true) {
                    error("E211_CURVE_ORDER", "\(path).automation.\(lane)", "points must be in time order")
                }
                if points.contains(where: { !(0...1).contains($0.t) || !(0...1).contains($0.v) }) {
                    error("E212_CURVE_RANGE", "\(path).automation.\(lane)", "t and v must be between 0 and 1")
                }
            }
            if let plan = transition.tempoPlan {
                let stretch = abs(plan.toBPM - to.bpm) / to.bpm * 100
                if stretch > manifest.rules.maxStretchPercent + 0.01 {
                    error("E220_STRETCH", "\(path).tempo_plan", String(format: "stretches “%@” by %.1f%% (max %.0f%%)", to.title, stretch, manifest.rules.maxStretchPercent))
                }
            }
            if let segment = transition.segmentID { checkSegment(segment, manifest, "\(path).segment_id", &issues) }
        }

        // Timeline (every set's blocks; paths are `sets[i].timeline[j]` when the manifest has sets)
        let setAware = manifest.version >= 2 || manifest.hasSets
        var blockIDs = Set<String>()
        for (setIndex, set) in manifest.sets.enumerated() {
            var previousArtist: String?
            var previousStart = -Double.infinity
            for (index, block) in set.timeline.enumerated() {
                let path = setAware ? "sets[\(setIndex)].timeline[\(index)]" : "timeline[\(index)]"
                if !blockIDs.insert(block.id).inserted { error("E300_DUPLICATE_ID", "\(path).id", "duplicate block id “\(block.id)”") }
                if block.plannedStart < previousStart { warn("W301_ORDER", "\(path).planned_start", "starts before the previous block") }
                previousStart = block.plannedStart
                if let momentID = block.momentID, manifest.moment(id: momentID) == nil {
                    error("E302_UNKNOWN_MOMENT", "\(path).moment_id", "unknown moment “\(momentID)”")
                }
                if block.kind == .moment {
                    if block.momentID == nil { error("E302_UNKNOWN_MOMENT", "\(path).moment_id", "moment blocks need a moment_id") }
                } else if block.entries.isEmpty {
                    error("E303_EMPTY_BLOCK", "\(path).entries", "a main block needs at least one track")
                }
                for (entryIndex, entry) in block.entries.enumerated() {
                    let entryPath = "\(path).entries[\(entryIndex)]"
                    guard let track = manifest.tracks[entry.trackID] else {
                        error("E304_UNKNOWN_TRACK", "\(entryPath).track_id", "unknown track “\(entry.trackID)”"); continue
                    }
                    if let from = entry.playFrom, let to = entry.playTo, from >= to {
                        error("E305_PLAY_RANGE", entryPath, "play_from must be before play_to")
                    }
                    if let to = entry.playTo, to > track.duration + 0.05 {
                        error("E305_PLAY_RANGE", "\(entryPath).play_to", "\(to)s is after the track ends (\(track.duration)s)")
                    }
                    for (cutIndex, cut) in (entry.cuts ?? []).enumerated() where cut.from >= cut.to || cut.from < 0 || cut.to > track.duration + 0.05 {
                        error("E310_CUT_RANGE", "\(entryPath).cuts[\(cutIndex)]", "a cut needs 0 ≤ from < to ≤ the track's length")
                    }
                    for (muteIndex, mute) in (entry.mutes ?? []).enumerated() where mute.from >= mute.to || mute.from < 0 || mute.to > track.duration + 0.05 {
                        error("E313_MUTE_RANGE", "\(entryPath).mutes[\(muteIndex)]", "a mute needs 0 ≤ from < to ≤ the track's length")
                    }
                    if let fade = entry.fadeOutSeconds, fade < 0 {
                        error("E311_FADE", "\(entryPath).fade_out_seconds", "a fade can't be negative")
                    }
                    if !set.isPlaylist, entry.cuts?.isEmpty == false || (entry.fadeOutSeconds ?? 0) > 0 {
                        warn("W312_PLAYLIST_ONLY", entryPath, "cuts and song fades only play in a playlist set")
                    }
                    if block.kind == .main, manifest.rules.noSameArtistBackToBack, let previousArtist, previousArtist == track.artist {
                        warn("W306_SAME_ARTIST", entryPath, "“\(track.artist)” plays back-to-back")
                    }
                    previousArtist = track.artist
                }
                for transitionID in block.transitionIDs {
                    guard let transition = manifest.transition(id: transitionID) else {
                        error("E307_UNKNOWN_TRANSITION", "\(path).transition_ids", "unknown transition “\(transitionID)”"); continue
                    }
                    let ids = block.entries.map(\.trackID)
                    if !ids.contains(transition.from) {
                        error("E308_TRANSITION_PLACEMENT", "\(path).transition_ids", "transition “\(transitionID)” starts from a track that isn’t in this block")
                    }
                }
                if block.kind == .main, block.entries.count > 1 {
                    let ids = block.entries.map(\.trackID)
                    for pair in zip(ids, ids.dropFirst()) where !manifest.transitions.contains(where: { $0.from == pair.0 && $0.to == pair.1 }) {
                        error("E309_MISSING_TRANSITION", path, "no transition from “\(pair.0)” to “\(pair.1)”")
                    }
                }
            }
        }

        // Moments
        var momentIDs = Set<String>()
        for (index, moment) in manifest.moments.enumerated() {
            let path = "moments[\(index)]"
            if !momentIDs.insert(moment.id).inserted { error("E400_DUPLICATE_ID", "\(path).id", "duplicate moment id “\(moment.id)”") }
            if !blockIDs.contains(moment.blockID) { error("E401_UNKNOWN_BLOCK", "\(path).block_id", "unknown block “\(moment.blockID)”") }
            if moment.audio.isEmpty { error("E402_NO_AUDIO", "\(path).audio", "a moment needs audio") }
            for (audioIndex, audio) in moment.audio.enumerated() {
                let audioPath = "\(path).audio[\(audioIndex)]"
                if audio.trackID == nil, audio.file == nil { error("E403_AUDIO_SOURCE", audioPath, "needs track_id or file") }
                if let trackID = audio.trackID, manifest.tracks[trackID] == nil {
                    error("E404_UNKNOWN_TRACK", "\(audioPath).track_id", "unknown track “\(trackID)”")
                }
                if let file = audio.file { checkFile(file, "\(audioPath).file", required: true, &issues) }
                if audio.inTime >= audio.outTime { error("E405_AUDIO_RANGE", audioPath, "in must be before out") }
            }
            if moment.kind == .performance, !moment.rules.noTransitionsInside {
                error("E406_PERFORMANCE_RULE", "\(path).rules.no_transitions_inside", "performances must play exactly as cut")
            }
        }

        // Hold points
        for (index, hold) in manifest.holdPoints.enumerated() {
            let path = "hold_points[\(index)]"
            guard let track = manifest.tracks[hold.afterTrackID] else {
                error("E500_UNKNOWN_TRACK", "\(path).after_track_id", "unknown track “\(hold.afterTrackID)”"); continue
            }
            if !manifest.playOrder.contains(hold.afterTrackID) {
                error("E501_NOT_IN_TIMELINE", "\(path).after_track_id", "“\(track.title)” isn’t in the timeline")
            }
            if let bar = hold.atBar, !(1...max(track.barCount, 1)).contains(bar) {
                error("E502_BAR", "\(path).at_bar", "bar \(bar) is outside “\(track.title)”")
            }
            if let momentID = hold.momentID, !momentIDs.contains(momentID) {
                error("E503_UNKNOWN_MOMENT", "\(path).moment_id", "unknown moment “\(momentID)”")
            }
            if hold.fadeOutSeconds <= 0 || hold.fadeOutSeconds > 10 { warn("W504_FADE", "\(path).fade_out_seconds", "use 0.5–10 s") }
        }

        // Sets (v2)
        if setAware { issues += setIssues(manifest) }

        // Render / segments
        var lastEnd: Double?
        for (index, segment) in manifest.render.segmentChain.enumerated() {
            let path = "render.segment_chain[\(index)]"
            checkFile(segment.file, "\(path).file", required: false, &issues)
            if let lastEnd, abs(segment.mixStart - lastEnd) > 0.002 {
                error("E600_SEGMENT_GAP", path, String(format: "starts at %.3fs but the previous segment ends at %.3fs", segment.mixStart, lastEnd))
            }
            lastEnd = segment.mixStart + segment.duration
        }

        return ValidationReport(issues: issues)
    }

    // MARK: Sets (v2)

    /// Checks for song sets: ids, references, loops, timed starts, levels and entries.
    // swiftlint:disable:next function_body_length cyclomatic_complexity
    private func setIssues(_ manifest: Manifest) -> [ValidationIssue] {
        var issues: [ValidationIssue] = []
        func error(_ code: String, _ path: String, _ message: String) {
            issues.append(ValidationIssue(severity: .error, code: code, path: path, message: message))
        }
        func warn(_ code: String, _ path: String, _ message: String) {
            issues.append(ValidationIssue(severity: .warning, code: code, path: path, message: message))
        }

        let order = manifest.orderedSets
        let setIDs = Set(manifest.sets.map(\.id))
        let holdIDs = Set(manifest.holdPoints.map(\.id))
        let startSetID = manifest.startSet?.id
        var seenIDs = Set<String>()
        var seenNames = Set<String>()

        for (index, set) in manifest.sets.enumerated() {
            let path = "sets[\(index)]"
            if !seenIDs.insert(set.id).inserted { error("E700_DUPLICATE_SET", "\(path).id", "duplicate set id “\(set.id)”") }
            let name = set.name.trimmingCharacters(in: .whitespaces).lowercased()
            if !seenNames.insert(name).inserted { warn("W712_DUPLICATE_SET_NAME", "\(path).name", "another set is also called “\(set.name)”") }
            if set.isEmpty { error("E701_EMPTY_SET", "\(path).timeline", "“\(set.name)” has no songs") }

            // References
            // A block's unknown moment or transition is already E302 / E307 at the same path.
            for (k, id) in (set.holdPoints ?? []).enumerated() where !holdIDs.contains(id) {
                error("E702_UNKNOWN_REFERENCE", "\(path).hold_points[\(k)]", "unknown hold point “\(id)”")
            }
            for (k, id) in (set.moments ?? []).enumerated() where manifest.moment(id: id) == nil {
                error("E702_UNKNOWN_REFERENCE", "\(path).moments[\(k)]", "unknown moment “\(id)”")
            }

            // Loop
            // A playlist set plays no transitions: it loops and hands over without one.
            if set.end.mode == .loop, !set.isPlaylist {
                if let id = set.end.loopTransitionID {
                    if let transition = manifest.transition(id: id) {
                        let firstTracks = set.timeline.first?.entries.map(\.trackID) ?? []
                        if transition.from != set.lastTrackID || !firstTracks.contains(transition.to) {
                            error("E703_LOOP", "\(path).end.loop_transition_id",
                                  "“\(id)” must go from the set’s last song to a song in its first block")
                        }
                    } else {
                        error("E702_UNKNOWN_REFERENCE", "\(path).end.loop_transition_id", "unknown transition “\(id)”")
                    }
                } else {
                    error("E703_LOOP", "\(path).end.loop_transition_id", "a looping set needs a loop_transition_id")
                }
            }

            // End: next set
            if set.end.mode == .nextSet, set.end.nextSetID == nil, order.last?.id == set.id {
                error("E704_NEXT_SET", "\(path).end", "“\(set.name)” is the last set, so next_set needs a next_set_id")
            }
            if let next = set.end.nextSetID, !setIDs.contains(next) {
                error("E709_UNKNOWN_SET", "\(path).end.next_set_id", "unknown set “\(next)”")
            }
            if let id = set.end.exitTransitionID, !set.isPlaylist {
                if let transition = manifest.transition(id: id) {
                    if let next = manifest.nextSet(after: set.id),
                       let last = set.timeline.last?.entries.last?.trackID, let first = next.timeline.first?.entries.first?.trackID,
                       transition.from != last || transition.to != first {
                        error("E710_EXIT_TRANSITION", "\(path).end.exit_transition_id",
                              "“\(id)” must go from “\(last)” to “\(first)” (the first song of “\(next.name)”)")
                    }
                } else {
                    error("E702_UNKNOWN_REFERENCE", "\(path).end.exit_transition_id", "unknown transition “\(id)”")
                }
            }

            // Start: timed sets
            if set.start.mode == .atTime {
                if let time = set.start.time, Self.isClock(time), let date = SetScheduler.date(of: time, event: manifest.event) {
                    // Times earlier than the start are after midnight (the next day); the event window is 12 hours.
                    if let startText = manifest.event.startTime, let start = SetScheduler.date(of: startText, event: manifest.event),
                       date.timeIntervalSince(start) > SetScheduler.eventWindow {
                        error("E705_AT_TIME", "\(path).start.time", "\(time) is more than 12 hours after the event starts (\(startText))")
                    }
                } else if let time = set.start.time {
                    error("E705_AT_TIME", "\(path).start.time", "“\(time)” isn’t a time like 20:15")
                } else {
                    error("E705_AT_TIME", "\(path).start.time", "an at_time set needs a time")
                }
            }

            // Level and entry
            if !MixSet.levelRange.contains(set.levelDB) {
                error("E706_LEVEL", "\(path).level_db", "\(set.levelDB) dB is outside \(Int(MixSet.levelRange.lowerBound))…\(Int(MixSet.levelRange.upperBound)) dB")
            }
            if !MixSet.Entry.allowedTechniques.contains(set.entry.technique) {
                error("E707_ENTRY_TECHNIQUE", "\(path).entry.technique", "“\(set.entry.technique.rawValue)” isn’t allowed for entering a set")
            }
            if set.entry.lengthBars < 0 { error("E707_ENTRY_TECHNIQUE", "\(path).entry.length_bars", "can’t be negative") }
            if set.entry.entryCueRank < 1 { error("E707_ENTRY_TECHNIQUE", "\(path).entry.entry_cue_rank", "must be 1 or more") }

            // Performances play exactly as cut
            if set.kind == .performance, !set.isPlaylist {
                for (blockIndex, block) in set.timeline.enumerated() where !block.transitionIDs.isEmpty || block.entries.count > 1 {
                    error("E708_PERFORMANCE_TRANSITIONS", "\(path).timeline[\(blockIndex)]", "a performance set can’t have transitions inside it")
                }
            }

            // A background set that ends before the next timed set starts
            if set.kind == .background, set.end.mode != .loop,
               let next = manifest.nextSet(after: set.id), next.start.mode == .atTime,
               let nextText = next.start.time, let nextDate = SetScheduler.date(of: nextText, event: manifest.event) {
                let ownText = set.start.mode == .atTime ? set.start.time : (set.id == startSetID ? manifest.event.startTime : nil)
                if let ownText, let ownDate = SetScheduler.date(of: ownText, event: manifest.event) {
                    let gap = nextDate.timeIntervalSince(ownDate)
                    let length = MixSchedule(manifest: manifest, setID: set.id, chain: false).totalDuration
                    if gap > 0, length < gap {
                        warn("W711_BACKGROUND_SHORT", "\(path).end",
                             "“\(set.name)” plays \(ManifestSummary.clock(length)) once but “\(next.name)” starts \(ManifestSummary.clock(gap)) after it; loop it")
                    }
                }
            }

            // A set nothing can start
            if set.id != startSetID, set.start.mode == .afterPrevious {
                let ledInto = manifest.sets.contains { other in
                    other.id != set.id && [.nextSet, .hold, .stop].contains(other.end.mode) && manifest.nextSet(after: other.id)?.id == set.id
                }
                if !ledInto { warn("W713_UNREACHABLE", "\(path).start", "no set leads into “\(set.name)”, which starts after the previous set") }
            }
        }

        for (k, id) in (manifest.defaultSetOrder ?? []).enumerated() where !setIDs.contains(id) {
            error("E709_UNKNOWN_SET", "default_set_order[\(k)]", "unknown set “\(id)”")
        }
        if let id = manifest.startSetID, !setIDs.contains(id) {
            error("E709_UNKNOWN_SET", "start_set_id", "unknown set “\(id)”")
        }
        return issues
    }

    /// `HH:mm`, two digits each.
    private static func isClock(_ text: String) -> Bool {
        let parts = text.split(separator: ":", omittingEmptySubsequences: false)
        return parts.count == 2 && parts.allSatisfy { $0.count == 2 && $0.allSatisfy(\.isASCII) && $0.allSatisfy(\.isNumber) }
    }

    // MARK: Helpers

    private func onPhrase(_ bar: Int, _ track: Track) -> Bool {
        guard !track.phrases.isEmpty else { return true }
        return track.phrases.contains { abs($0.startBar - bar) <= phraseToleranceBars }
    }

    private func isAscending(_ values: [Double], allowEqual: Bool = false) -> Bool {
        zip(values, values.dropFirst()).allSatisfy { allowEqual ? $0 <= $1 : $0 < $1 }
    }

    private func checkFile(_ relative: String, _ path: String, required: Bool, _ issues: inout [ValidationIssue]) {
        if relative.hasPrefix("/") || relative.contains("..") {
            issues.append(ValidationIssue(severity: .error, code: "E106_RELATIVE_PATH", path: path, message: "“\(relative)” must be a relative path inside the package"))
            return
        }
        guard let packageURL else { return }
        if !FileManager.default.fileExists(atPath: packageURL.appending(path: relative).path) {
            issues.append(ValidationIssue(severity: required ? .error : .warning, code: required ? "E104_MISSING_FILE" : "W104_MISSING_SEGMENT",
                                          path: path, message: "“\(relative)” is missing from the package"))
        }
    }

    private func checkSegment(_ id: String, _ manifest: Manifest, _ path: String, _ issues: inout [ValidationIssue]) {
        if !manifest.render.segmentChain.contains(where: { $0.id == id }) {
            issues.append(ValidationIssue(severity: .warning, code: "W601_UNKNOWN_SEGMENT", path: path, message: "segment “\(id)” isn’t in render.segment_chain"))
        }
    }
}

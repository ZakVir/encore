import Foundation

/// Planned timing of the mix, derived from blocks and transitions.
public struct MixSchedule: Sendable {
    public struct Item: Sendable, Equatable, Identifiable {
        /// Track id, or the moment id for a moment.
        public var trackID: String
        public var blockID: String
        /// Set when this item is a moment (played exactly as cut).
        public var momentID: String?
        /// Seconds from mix start when this item starts sounding.
        public var start: Double
        public var end: Double
        /// Position in the track (seconds) at `start`.
        public var trackFrom: Double
        /// Mix time where a hold point's fade ends and playback waits (if any).
        public var holdAt: Double?
        public var holdPointID: String?
        /// Set when a tempo plan time-stretches the start of this item (the transition overlap).
        public var stretch: Stretch?
        /// The set this item belongs to.
        public var setID: String = MixSet.legacyID
        /// Baked fade at the end of the item (a set that ends with `hold` or `stop`).
        public var endFadeSeconds: Double?
        /// A set-end hold: the set the host starts next ("Start <set>").
        public var holdNextSetID: String?
        /// The last item of a looping set's pass: the engine appends another pass.
        public var loopSetID: String?
        /// The set ends with `stop` here: playback stops at `end`.
        public var stopsAfter = false
        /// A playlist-set song: no planned transitions in or out.
        public var standalone = false
        /// Sections of the track skipped over (track seconds, sorted, inside the played range).
        public var cuts: [BlockEntry.Cut] = []
        /// Moments silenced in place (track seconds).
        public var mutes: [BlockEntry.Cut] = []

        /// The incoming track's tempo-matched overlap: `sourceLength` seconds of the track starting at `sourceFrom`
        /// play over `outputLength` mix seconds (rate = sourceLength / outputLength). After it the track plays at
        /// natural tempo (an instant return; `ramp_back_bars` is not applied yet).
        public struct Stretch: Sendable, Equatable {
            public var sourceFrom: Double
            public var sourceLength: Double
            public var outputLength: Double

            public init(sourceFrom: Double, sourceLength: Double, outputLength: Double) {
                self.sourceFrom = sourceFrom
                self.sourceLength = sourceLength
                self.outputLength = outputLength
            }

            public var rate: Double { sourceLength / max(outputLength, .leastNonzeroMagnitude) }
        }

        public init(trackID: String, blockID: String, momentID: String? = nil, start: Double, end: Double, trackFrom: Double,
                    holdAt: Double? = nil, holdPointID: String? = nil, stretch: Stretch? = nil, setID: String = MixSet.legacyID) {
            self.trackID = trackID
            self.blockID = blockID
            self.momentID = momentID
            self.start = start
            self.end = end
            self.trackFrom = trackFrom
            self.holdAt = holdAt
            self.holdPointID = holdPointID
            self.stretch = stretch
            self.setID = setID
        }

        public var id: String { "\(blockID)/\(trackID)/\(Int(start * 1000))" }
        public var duration: Double { end - start }
        /// Seconds of playing between two spots in the song: sections cut out of it don't count.
        public func playedSeconds(from a: Double, to b: Double) -> Double {
            guard b > a else { return 0 }
            return max(0, (b - a) - cuts.reduce(0) { $0 + max(0, min(b, $1.to) - max(a, $1.from)) })
        }
        /// Which entry of the night this is, whatever its time: the set and the song or moment.
        public var queueID: String { "\(setID)/\(momentID ?? trackID)" }
        /// Track position at a mix time inside this item.
        /// Exact after a stretched overlap (`start + stretch.outputLength`); inside it the track plays at the stretch rate.
        /// With cuts, the position jumps over each removed section.
        public func trackPosition(atMixTime time: Double) -> Double {
            var position = trackFrom + (time - start)
            for cut in cuts where position >= cut.from { position += cut.length }
            return position
        }

        /// Mix time of a track position inside this item (nil if it falls in a cut).
        public func mixTime(ofTrackPosition position: Double) -> Double? {
            var removed = 0.0
            for cut in cuts {
                if position >= cut.to { removed += cut.length } else if position > cut.from { return nil }
            }
            return start + (position - trackFrom - removed)
        }

        /// Track seconds this item covers (its played length plus the sections cut out).
        public var trackSpan: Double { duration + cuts.reduce(0) { $0 + $1.length } }

        /// Shifted by `delta` seconds on the mix clock.
        public func shifted(by delta: Double) -> Item {
            var moved = self
            moved.start += delta
            moved.end += delta
            moved.holdAt = moved.holdAt.map { $0 + delta }
            return moved
        }
    }

    public var items: [Item]
    public var totalDuration: Double

    /// The night from its start set, following each set's end into the next.
    public init(manifest: Manifest) {
        self.init(manifest: manifest, setID: manifest.startSet?.id)
    }

    /// Lays a set out from mix time `startAt`, then follows its end mode: `next_set` appends the next set (the exit
    /// transition overlaps them), `hold` fades and waits before it, `stop` fades and ends (unless the next set starts
    /// `after_previous`), and `loop` ends after one pass (the engine extends loops live).
    /// `chain: false` lays out just this one set.
    public init(manifest: Manifest, setID: String?, startAt: Double = 0, chain: Bool = true) {
        var builder = Builder(manifest: manifest, cursor: startAt)
        var visited = Set<String>()
        var current = setID.flatMap(manifest.set(id:)) ?? manifest.startSet
        while let set = current, !visited.contains(set.id) {
            visited.insert(set.id)
            let next = manifest.nextSet(after: set.id)
            builder.layout(set)
            guard let last = builder.items.indices.last, builder.items[last].setID == set.id else {
                current = chain ? next : nil
                continue
            }
            switch set.end.mode {
            case .loop:
                builder.items[last].loopSetID = set.id
                current = nil
            case .nextSet:
                current = chain ? next : nil
                if current == nil { builder.endWithFade(set, stop: true) }
            case .hold:
                builder.endWithFade(set, stop: next == nil)
                if let next { builder.items[builder.items.count - 1].holdNextSetID = next.id }
                current = chain ? next : nil
            case .stop:
                guard manifest.hasSets else {
                    // One set (every v1 file): the night simply ends with its last song, exactly as before.
                    current = nil
                    break
                }
                let continues = chain && next?.start.mode == .afterPrevious
                builder.endWithFade(set, stop: !continues)
                current = continues ? next : nil
            }
        }
        self.items = builder.items
        self.totalDuration = builder.items.map(\.end).max() ?? 0
    }

    /// Where `trackID` is planned to come in, in its set (the transition's in_bar, or play_from for a set's first
    /// song), as an entry cue. Nil if the song isn't in a set.
    public static func plannedEntry(_ manifest: Manifest, for trackID: String, preferring setID: String?) -> EntryCue? {
        guard let track = manifest.tracks[trackID], let set = manifest.setID(forTrack: trackID, preferring: setID) else { return nil }
        let base = MixSchedule(manifest: manifest, setID: set, chain: false).items
        guard let item = base.first(where: { $0.trackID == trackID && $0.momentID == nil }) else { return nil }
        return EntryCue(rank: 0, bar: track.beatgrid.bar(at: item.trackFrom + 0.001), time: item.trackFrom, label: "Planned start", vocalFree: false)
    }

    /// Every song and moment of the night once, in planned order: each set in turn (its own layout, not its clock).
    public static func nightOrder(_ manifest: Manifest) -> [Item] {
        var seen = Set<String>()
        let sets = manifest.orderedSets
        let all = sets.isEmpty ? MixSchedule(manifest: manifest).items
            : sets.flatMap { MixSchedule(manifest: manifest, setID: $0.id, chain: false).items }
        // A song planned in two sets is two entries, one in each.
        return all.filter { seen.insert($0.queueID).inserted }
    }

    /// Another pass of a looping set after its current last item: the loop transition (from the last song back
    /// to the set's first song) overlaps them. Returns the last item (its end moves to the overlap) and the pass,
    /// whose own last item is flagged to loop again. Empty if the set has nothing to play.
    public static func loopPass(manifest: Manifest, setID: String, after last: Item, overlap: Bool = true) -> (last: Item, pass: [Item]) {
        guard let set = manifest.set(id: setID) else { return (last, []) }
        var builder = Builder(manifest: manifest, cursor: last.end)
        var tail = last
        tail.loopSetID = nil
        builder.previous = overlap && last.momentID == nil ? (last.trackID, last.start, last.trackFrom) : nil
        builder.items = [tail]
        builder.layout(set)
        guard builder.items.count > 1 else { return (last, []) }
        builder.items[builder.items.count - 1].loopSetID = set.id
        return (builder.items[0], Array(builder.items.dropFirst()))
    }

    /// Where `trackID` enters after `previous` through their planned transition (nil if there is none): its mix start,
    /// the track position it plays from, the tempo-matched stretch, and the overlap (the previous item ends `overlap`
    /// after `start`).
    static func entry(manifest: Manifest, after previous: (id: String, mixStart: Double, trackFrom: Double), trackID: String,
                      trackTo: Double, previousCuts: [BlockEntry.Cut] = []) -> (start: Double, trackFrom: Double, stretch: Item.Stretch?, overlap: Double)? {
        guard let track = manifest.tracks[trackID],
              let transition = manifest.transitions.first(where: { $0.from == previous.id && $0.to == trackID }),
              let prevTrack = manifest.tracks[previous.id],
              let outTime = prevTrack.time(ofBar: transition.outBar),
              let inTime = track.time(ofBar: transition.inBar) else { return nil }
        // The incoming track enters at the transition start, from its in_bar.
        // Sections cut out of the previous song before its mix-out point bring the mix in earlier.
        let removed = previousCuts.reduce(0) { $0 + max(0, min(outTime, $1.to) - max($1.from, previous.trackFrom)) }
        let start = previous.mixStart + (outTime - previous.trackFrom) - removed
        var trackFrom = inTime
        var stretch: Item.Stretch?
        let overlap = Double(transition.lengthBars) * 60 / prevTrack.bpm * Double(prevTrack.beatgrid.beatsPerBar)
        // A tempo plan plays the incoming track at toBPM / its own BPM for the overlap, so it consumes
        // overlap * r seconds of source; after that it returns to natural tempo. Keep the linear mapping
        // trackPosition(t) = trackFrom + (t - start) right for t >= start + overlap.
        if let plan = transition.tempoPlan, track.bpm > 0, plan.toBPM > 0, overlap > 0 {
            let rate = plan.toBPM / track.bpm
            let shifted = inTime + overlap * rate - overlap
            if abs(rate - 1) >= 0.001, shifted < trackTo {
                stretch = Item.Stretch(sourceFrom: inTime, sourceLength: overlap * rate, outputLength: overlap)
                trackFrom = shifted
            }
        }
        return (start, trackFrom, stretch, overlap)
    }

    struct Builder {
        let manifest: Manifest
        var cursor: Double
        var items: [Item] = []
        /// The previous track: its mix start and the track position it started from.
        var previous: (id: String, mixStart: Double, trackFrom: Double)?
        var previousCuts: [BlockEntry.Cut] = []

        init(manifest: Manifest, cursor: Double) {
            self.manifest = manifest
            self.cursor = cursor
        }

        /// Ends the set's last track with a fade (a set-end `hold` or `stop`).
        mutating func endWithFade(_ set: MixSet, stop: Bool) {
            guard let last = items.indices.last, items[last].momentID == nil, items[last].holdAt == nil else {
                if let last = items.indices.last { items[last].stopsAfter = stop }
                previous = nil
                return
            }
            let fade = set.end.fadeSeconds
            var item = items[last]
            if set.end.mode == .hold {
                item.holdAt = item.end
            }
            item.endFadeSeconds = min(max(fade, item.endFadeSeconds ?? 0), item.duration)
            item.stopsAfter = stop && set.end.mode != .hold
            items[last] = item
            cursor = item.end
            previous = nil
        }

        mutating func layout(_ set: MixSet) {
            let allowedHolds = set.holdPoints.map(Set.init)
            for block in set.timeline {
                if block.kind == .moment, let moment = block.momentID.flatMap(manifest.moment(id:)), block.entries.isEmpty {
                    let length = moment.duration + moment.rules.preRollSeconds
                    items.append(Item(trackID: moment.audio.first?.trackID ?? moment.id, blockID: block.id, momentID: moment.id,
                                      start: cursor, end: cursor + length, trackFrom: moment.audio.first?.inTime ?? 0, setID: set.id))
                    cursor += length
                    previous = nil
                    continue
                }
                for entry in block.entries {
                    guard let track = manifest.tracks[entry.trackID] else { continue }
                    if set.isPlaylist {
                        layoutStandalone(entry, track: track, block: block, set: set, allowedHolds: allowedHolds)
                        continue
                    }
                    var trackFrom = entry.playFrom ?? 0
                    var trackTo = entry.playTo ?? track.duration
                    var start = cursor
                    var stretch: Item.Stretch?
                    if let previous, let entered = MixSchedule.entry(manifest: manifest, after: previous, trackID: entry.trackID, trackTo: trackTo,
                                                                     previousCuts: previousCuts) {
                        start = entered.start
                        trackFrom = entered.trackFrom
                        stretch = entered.stretch
                        if let last = items.indices.last { items[last].end = start + entered.overlap }
                    }
                    var holdAt: Double?
                    var holdID: String?
                    if let hold = manifest.holdPoints.first(where: { $0.afterTrackID == entry.trackID && (allowedHolds?.contains($0.id) ?? true) }) {
                        let holdStart = hold.atBar.flatMap { track.time(ofBar: $0) } ?? trackTo - hold.fadeOutSeconds
                        trackTo = min(trackTo, holdStart + hold.fadeOutSeconds)
                        holdAt = start + (trackTo - trackFrom)
                        holdID = hold.id
                    }
                    // Cuts after the tempo-matched entry (a cut inside the overlap would break the blend).
                    let cutFloor = stretch.map { $0.sourceFrom + $0.sourceLength } ?? trackFrom
                    let cuts = entry.keptCuts(from: max(trackFrom, cutFloor), to: trackTo)
                    let cutTotal = cuts.reduce(0) { $0 + $1.length }
                    if holdAt != nil { holdAt = holdAt! - cutTotal }
                    let end = start + (trackTo - trackFrom) - cutTotal
                    items.append(Item(trackID: entry.trackID, blockID: block.id, momentID: nil, start: start, end: end,
                                      trackFrom: trackFrom, holdAt: holdAt, holdPointID: holdID, stretch: stretch, setID: set.id))
                    items[items.count - 1].mutes = entry.mutes ?? []
                    items[items.count - 1].cuts = cuts
                    if let fade = entry.fadeOutSeconds, fade > 0, holdAt == nil {
                        items[items.count - 1].endFadeSeconds = min(fade, end - start)
                    }
                    previousCuts = cuts
                    cursor = end
                    let fades = (entry.fadeOutSeconds ?? 0) > 0
                    previous = holdAt == nil && !fades ? (entry.trackID, start, trackFrom) : nil
                }
            }
        }

        /// A playlist song: its own trims, cuts and fade, no transitions, then the set's gap.
        mutating func layoutStandalone(_ entry: BlockEntry, track: Track, block: Block, set: MixSet, allowedHolds: Set<String>?) {
            let trackFrom = max(0, min(entry.playFrom ?? 0, track.duration))
            var trackTo = min(entry.playTo ?? track.duration, track.duration)
            guard trackTo > trackFrom else { return }
            if let last = items.indices.last, items[last].setID == set.id, items[last].momentID == nil {
                cursor = items[last].end + max(0, set.gapSeconds ?? 0)
            }
            var holdID: String?
            if let hold = manifest.holdPoints.first(where: { $0.afterTrackID == entry.trackID && (allowedHolds?.contains($0.id) ?? true) }) {
                holdID = hold.id
                if let bar = hold.atBar, let at = track.time(ofBar: bar) { trackTo = min(trackTo, at + hold.fadeOutSeconds) }
            }
            let cuts = entry.keptCuts(from: trackFrom, to: trackTo)
            let length = (trackTo - trackFrom) - cuts.reduce(0) { $0 + $1.length }
            guard length > 0.05 else { return }
            var item = Item(trackID: entry.trackID, blockID: block.id, start: cursor, end: cursor + length, trackFrom: trackFrom,
                            holdAt: holdID == nil ? nil : cursor + length, holdPointID: holdID, setID: set.id)
            item.standalone = true
            item.cuts = cuts
            item.mutes = entry.mutes ?? []
            if let fade = entry.fadeOutSeconds, fade > 0 { item.endFadeSeconds = min(fade, length) }
            items.append(item)
            cursor = item.end
            previous = nil
            previousCuts = []
        }
    }
}

public struct ManifestSummary: Sendable {
    public var manifest: Manifest

    public init(_ manifest: Manifest) {
        self.manifest = manifest
    }

    public var trackCount: Int { Set(manifest.playOrder).count }
    /// Run time: the whole night for one set; with sets, every set's one pass added up (loops count once).
    public var totalDuration: Double {
        guard manifest.hasSets else { return MixSchedule(manifest: manifest).totalDuration }
        return manifest.sets.reduce(0) { $0 + MixSchedule(manifest: manifest, setID: $1.id, chain: false).totalDuration }
    }

    /// Short line for the import toast, e.g. "Cousin's Party — 186 songs, 4:02 — ready".
    public var toastLine: String {
        "\(manifest.event.name) — \(trackCount) songs, \(Self.hoursMinutes(totalDuration)) — ready"
    }

    public var text: String {
        let schedule = MixSchedule(manifest: manifest)
        var lines: [String] = []
        lines.append("\(manifest.event.name) · \(manifest.event.date)\(manifest.event.venue.map { " · \($0)" } ?? "")")
        lines.append("Format encore v\(manifest.version), made by \(manifest.createdBy.tool)\(manifest.createdBy.model.map { " (\($0))" } ?? "")")
        lines.append("\(manifest.tracks.count) tracks (\(trackCount) in the mix), \(manifest.transitions.count) transitions, \(manifest.moments.count) moments, \(manifest.holdPoints.count) hold points")
        lines.append("Run time \(Self.clock(totalDuration))")
        lines.append("")
        lines.append("The Night")
        for block in manifest.timeline {
            let start = schedule.items.first { $0.blockID == block.id }?.start ?? block.plannedStart
            let kind = block.kind == .moment ? " (moment)" : ""
            lines.append("  \(Self.clock(start))  \(block.name)\(kind) · \(block.entries.count) tracks")
        }
        if !manifest.moments.isEmpty {
            lines.append("")
            lines.append("Moments")
            for moment in manifest.moments {
                let hold = moment.holdBefore ? " · hold before" : ""
                lines.append("  \(moment.name) · \(moment.kind.rawValue) · \(Self.clock(moment.duration))\(hold)")
            }
        }
        let missing = manifest.recommendations.filter { $0.status == .missing }.count
        if !manifest.recommendations.isEmpty {
            lines.append("")
            lines.append("Shopping list: \(manifest.recommendations.count) songs, \(missing) missing")
        }
        return lines.joined(separator: "\n")
    }

    public static func clock(_ seconds: Double) -> String {
        let total = Int(seconds.rounded())
        let hours = total / 3600, minutes = (total % 3600) / 60, secs = total % 60
        return hours > 0 ? String(format: "%d:%02d:%02d", hours, minutes, secs) : String(format: "%d:%02d", minutes, secs)
    }

    public static func hoursMinutes(_ seconds: Double) -> String {
        let total = Int(seconds.rounded()) / 60
        return String(format: "%d:%02d", total / 60, total % 60)
    }
}

/// What changed between two manifests (for "what changed" and undo).
public struct ManifestDiff: Sendable, Equatable {
    public var addedTracks: [String] = []
    public var removedTracks: [String] = []
    public var changedTracks: [String] = []
    public var addedTransitions: [String] = []
    public var removedTransitions: [String] = []
    public var changedTransitions: [String] = []
    public var orderChanged = false
    public var changedMoments: [String] = []

    public init(old: Manifest, new: Manifest) {
        let oldTracks = Set(old.tracks.keys), newTracks = Set(new.tracks.keys)
        addedTracks = newTracks.subtracting(oldTracks).sorted()
        removedTracks = oldTracks.subtracting(newTracks).sorted()
        changedTracks = oldTracks.intersection(newTracks).filter { old.tracks[$0] != new.tracks[$0] }.sorted()
        let oldT = Dictionary(old.transitions.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        let newT = Dictionary(new.transitions.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        addedTransitions = Set(newT.keys).subtracting(oldT.keys).sorted()
        removedTransitions = Set(oldT.keys).subtracting(newT.keys).sorted()
        changedTransitions = Set(oldT.keys).intersection(newT.keys).filter { oldT[$0] != newT[$0] }.sorted()
        orderChanged = old.playOrder != new.playOrder
        let oldM = Dictionary(old.moments.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        changedMoments = new.moments.filter { oldM[$0.id] != $0 }.map(\.id)
    }

    public var isEmpty: Bool {
        addedTracks.isEmpty && removedTracks.isEmpty && changedTracks.isEmpty && addedTransitions.isEmpty
            && removedTransitions.isEmpty && changedTransitions.isEmpty && !orderChanged && changedMoments.isEmpty
    }

    /// Transitions that must be re-rendered.
    public var dirtyTransitions: [String] { (addedTransitions + changedTransitions).sorted() }
}

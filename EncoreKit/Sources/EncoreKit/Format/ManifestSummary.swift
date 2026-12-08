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

        public var id: String { "\(blockID)/\(trackID)/\(Int(start * 1000))" }
        public var duration: Double { end - start }
        /// Track position at a mix time inside this item.
        /// Exact after a stretched overlap (`start + stretch.outputLength`); inside it the track plays at the stretch rate.
        public func trackPosition(atMixTime time: Double) -> Double { trackFrom + (time - start) }
    }

    public var items: [Item]
    public var totalDuration: Double

    /// Lays tracks end to end, overlapping each pair by its transition length.
    /// A track before a hold point ends where the hold fade ends; the next item starts right there.
    public init(manifest: Manifest) {
        var items: [Item] = []
        var cursor = 0.0
        // The previous track: its mix start and the track position it started from.
        var previous: (id: String, mixStart: Double, trackFrom: Double)?
        for block in manifest.timeline {
            if block.kind == .moment, let moment = block.momentID.flatMap(manifest.moment(id:)), block.entries.isEmpty {
                let length = moment.duration + moment.rules.preRollSeconds
                items.append(Item(trackID: moment.audio.first?.trackID ?? moment.id, blockID: block.id, momentID: moment.id,
                                  start: cursor, end: cursor + length, trackFrom: moment.audio.first?.inTime ?? 0))
                cursor += length
                previous = nil
                continue
            }
            for entry in block.entries {
                guard let track = manifest.tracks[entry.trackID] else { continue }
                var trackFrom = entry.playFrom ?? 0
                var trackTo = entry.playTo ?? track.duration
                var start = cursor
                var stretch: Item.Stretch?
                if let previous,
                   let transition = manifest.transitions.first(where: { $0.from == previous.id && $0.to == entry.trackID }),
                   let prevTrack = manifest.tracks[previous.id],
                   let outTime = prevTrack.time(ofBar: transition.outBar),
                   let inTime = track.time(ofBar: transition.inBar) {
                    // The incoming track enters at the transition start, from its in_bar.
                    start = previous.mixStart + (outTime - previous.trackFrom)
                    trackFrom = inTime
                    let overlap = Double(transition.lengthBars) * 60 / prevTrack.bpm * Double(prevTrack.beatgrid.beatsPerBar)
                    if let last = items.indices.last { items[last].end = start + overlap }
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
                }
                var holdAt: Double?
                var holdID: String?
                if let hold = manifest.holdPoints.first(where: { $0.afterTrackID == entry.trackID }) {
                    let holdStart = hold.atBar.flatMap { track.time(ofBar: $0) } ?? trackTo - hold.fadeOutSeconds
                    trackTo = min(trackTo, holdStart + hold.fadeOutSeconds)
                    holdAt = start + (trackTo - trackFrom)
                    holdID = hold.id
                }
                let end = start + (trackTo - trackFrom)
                items.append(Item(trackID: entry.trackID, blockID: block.id, momentID: nil, start: start, end: end,
                                  trackFrom: trackFrom, holdAt: holdAt, holdPointID: holdID, stretch: stretch))
                cursor = end
                previous = holdAt == nil ? (entry.trackID, start, trackFrom) : nil
            }
        }
        self.items = items
        self.totalDuration = items.map(\.end).max() ?? 0
    }
}

public struct ManifestSummary: Sendable {
    public var manifest: Manifest

    public init(_ manifest: Manifest) {
        self.manifest = manifest
    }

    public var trackCount: Int { Set(manifest.playOrder).count }
    public var totalDuration: Double { MixSchedule(manifest: manifest).totalDuration }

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
        lines.append("Run time \(Self.clock(schedule.totalDuration))")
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

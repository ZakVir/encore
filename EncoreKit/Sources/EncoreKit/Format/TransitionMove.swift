import Foundation

/// Moving a transition by hand: its start in the outgoing song (`out_bar`) or the point the incoming song
/// enters from (`in_bar`), snapped to a phrase start, shortening the blend if it no longer fits.
public enum TransitionMove {
    public enum Edge: Sendable { case start, entry }

    /// The transition moved to the phrase start nearest `trackTime` (seconds into the outgoing song for `.start`,
    /// into the incoming song for `.entry`), and that phrase's time. `notBefore` keeps a live start ahead of the
    /// playhead. Nil if no phrase fits.
    public static func moved(_ transition: Transition, _ edge: Edge, toTrackTime trackTime: Double,
                             outgoing: Track, incoming: Track, notBefore: Double? = nil) -> (transition: Transition, time: Double)? {
        let track = edge == .start ? outgoing : incoming
        let other = edge == .start ? incoming : outgoing
        let otherBar = edge == .start ? transition.inBar : transition.outBar
        let lengths = [transition.lengthBars] + [16, 8, 4, 2, 1].filter { $0 < transition.lengthBars }
        var best: (bar: Int, length: Int, time: Double)?
        for bar in Set(track.phrases.map(\.startBar)).sorted() {
            guard let time = track.time(ofBar: bar) else { continue }
            if let notBefore, time < notBefore { continue }
            guard let length = lengths.first(where: { bar + $0 <= track.barCount + 1 && otherBar + $0 <= other.barCount + 1 })
                    ?? (transition.technique == .cut ? 1 : nil) else { continue }
            if best == nil || abs(time - trackTime) < abs(best!.time - trackTime) { best = (bar, length, time) }
        }
        guard let best else { return nil }
        var moved = transition
        if edge == .start { moved.outBar = best.bar } else { moved.inBar = best.bar }
        moved.lengthBars = best.length
        if moved != transition { moved.dirty = true }
        return (moved, best.time)
    }

    /// A reason to confirm before moving this edge: effects already baked into that song's audio would be left
    /// behind, or (entry of a tease) the incoming song's vocals are already in the outgoing audio.
    public static func warning(_ transition: Transition, _ edge: Edge, outgoingTitle: String, incomingTitle: String) -> String? {
        switch edge {
        case .start where transition.bakedIntoOutgoing:
            return "This mix's effects are baked into the audio of \(outgoingTitle). Moving the start leaves them where they were."
        case .entry where transition.bakedIntoIncoming:
            return "This mix's effects are baked into the audio of \(incomingTitle). Moving where it comes in leaves them where they were."
        case .entry where transition.technique == .acapellaTease:
            return "This is an a cappella tease: the vocals of \(incomingTitle) are already part of the blend. Moving where it comes in can make them repeat or not line up."
        default:
            return nil
        }
    }
}

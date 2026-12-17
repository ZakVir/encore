import Foundation
import Testing
@testable import EncoreKit

struct WatchProtocolTests {
    private func bigState() -> WatchState {
        let art = Data(repeating: 0xAB, count: 28_000) // a full-size thumbnail
        let song = { (i: Int) in WatchState.Song(id: "song-\(i)", title: "A Fairly Long Song Title \(i)", artist: "Some Artist \(i)") }
        return WatchState(partyName: "Atiya's Party", now: .init(id: "now", title: "Saffron Skies", artist: "Arjun Mehra", art: art),
                          elapsed: 138, duration: 223, isPlaying: true, volume: 0.7,
                          transition: .init(technique: "Echo Out", startsAt: .now.addingTimeInterval(42), lengthBars: 8, length: 15,
                                            next: .init(id: "n", title: "Golden Hour Bhangra", artist: "Kiran Dhillon", art: art)),
                          currentSetID: "dance", currentSetName: "Dance Floor",
                          sets: (0..<6).map { .init(id: "s\($0)", name: "Set \($0)", kind: "dance", rule: "After Dance Floor", status: .later) },
                          queue: (0..<10).map { .init(song: song($0), transitionLabel: "Blend · 16 bars", setID: "dance", setName: "Dance Floor") },
                          route: "iPhone · Mac")
    }

    @Test func messagesStaySmall() throws {
        let full = try bigState().encoded()
        #expect(full.count < 64_000)              // WatchConnectivity message limit
        var heavy = bigState(); heavy.holdArt = Data(repeating: 1, count: 30_000)
        #expect(heavy.encodedForWire().count <= WatchState.maxMessageBytes) // a third picture gets dropped
        let instant = try bigState().withoutArt.encoded()
        #expect(instant.count < 8_000)            // the frequent updates
        print("WATCH sizes full", full.count, "instant", instant.count)
    }

    @Test func roundTripsThroughAMessage() throws {
        let state = bigState()
        let back = try #require(WatchState(message: state.message))
        #expect(back.now?.title == "Saffron Skies")
        #expect(back.queue.count == 10)
        for command in [WatchCommand.play, .pause, .setVolume(0.4), .mic(on: true), .startHold, .skip(to: "x", timing: .phraseEnd),
                        .cancelSkip, .goToSet(id: "cake", timing: .now), .cancelSetChange, .refresh] {
            #expect(WatchCommand(message: command.message) == command)
        }
        #expect(WatchReply(message: WatchReply(ok: false, error: "Mac not connected").message)?.error == "Mac not connected")
    }

    @Test func progressRunsFromTimestamps() {
        let sent = Date(timeIntervalSince1970: 1_000)
        var s = WatchState(sentAt: sent, elapsed: 100, duration: 200, isPlaying: true,
                           transition: .init(technique: "Blend", startsAt: sent.addingTimeInterval(30), lengthBars: 8, length: 16, next: nil))
        #expect(s.elapsed(at: sent.addingTimeInterval(10)) == 110)
        #expect(s.progress(at: sent.addingTimeInterval(50)) == 0.75)
        #expect(s.elapsed(at: sent.addingTimeInterval(500)) == 200)              // stops at the end
        #expect(s.secondsUntilTransition(at: sent.addingTimeInterval(12)) == 18)
        #expect(s.secondsUntilTransition(at: sent.addingTimeInterval(31)) == nil)
        #expect(s.transitionProgress(at: sent.addingTimeInterval(34)) == 0.25)
        #expect(s.transitionProgress(at: sent.addingTimeInterval(50)) == nil)
        s.isPlaying = false
        #expect(s.elapsed(at: sent.addingTimeInterval(10)) == 100)                // paused: frozen
        s.isPlaying = true; s.micOn = true
        #expect(s.elapsed(at: sent.addingTimeInterval(10)) == 100)                // mic on: music paused
    }

    @Test func coversStayWhenAnInstantUpdateComesWithoutThem() {
        let a = Data([1]), b = Data([2]), c = Data([3])
        var old = WatchState(now: .init(id: "1", title: "One", artist: "", art: a))
        old.queue = [.init(song: .init(id: "2", title: "Two", artist: "", art: b), transitionLabel: nil, setID: nil, setName: nil)]
        old.sets = [.init(id: "s", name: "Set", kind: "dance", rule: "", status: .playing, art: c)]
        let same = old.withoutArt
        #expect(same.queue[0].song.art == nil && same.sets[0].art == nil)
        #expect(same.keepingArt(from: old) == old)
        // The next song becomes the playing one: it keeps its cover. A new song has none yet.
        var moved = same
        moved.now = .init(id: "2", title: "Two", artist: "")
        moved.queue = [.init(song: .init(id: "9", title: "Nine", artist: ""), transitionLabel: nil, setID: nil, setName: nil)]
        let kept = moved.keepingArt(from: old)
        #expect(kept.now?.art == b)
        #expect(kept.queue[0].song.art == nil)
    }

    @Test func tooManyCoversNeverPassTheSizeLimitAndTheLastQueueOnesGoFirst() throws {
        var s = WatchState(now: .init(id: "n", title: "Now", artist: "", art: Data(count: 10_000)))
        s.queue = (0..<10).map { .init(song: .init(id: "q\($0)", title: "Q", artist: "", art: Data(repeating: UInt8($0 + 1), count: 6_000)), transitionLabel: nil, setID: nil, setName: nil) }
        let wire = s.encodedForWire()
        #expect(wire.count <= WatchState.maxMessageBytes)
        let sent = try WatchState.decode(wire)
        #expect(sent.now?.art != nil && sent.queue[0].song.art != nil && sent.queue[9].song.art == nil)
    }
}

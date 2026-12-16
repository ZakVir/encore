import Foundation
import Testing
@testable import EncoreKit

@Suite struct PlaylistSetTests {
    /// The dance set ("c" then "d", with a planned blend between them) as a playlist with trims, a cut and a fade.
    func playlistManifest(gap: Double = 2) -> Manifest {
        var manifest = makeSetsManifest()
        let index = manifest.sets.firstIndex { $0.id == "dance" }!
        manifest.sets[index].style = .playlist
        manifest.sets[index].gapSeconds = gap
        manifest.sets[index].end = MixSet.End(mode: .stop, fadeOutSeconds: 0)
        manifest.sets[index].timeline[0].entries = [
            BlockEntry(trackID: "c", playFrom: 5, playTo: 50, cuts: [BlockEntry.Cut(from: 20, to: 30)], fadeOutSeconds: 4),
            BlockEntry(trackID: "d"),
        ]
        return manifest
    }

    @Test func playlistSongsPlayWholeWithTrimsCutsGapAndFade() {
        let manifest = playlistManifest()
        let items = MixSchedule(manifest: manifest, setID: "dance", chain: false).items
        #expect(items.map(\.trackID) == ["c", "d"])
        let c = items[0], d = items[1]
        #expect(c.standalone && d.standalone)
        #expect(c.trackFrom == 5)
        #expect(abs(c.duration - 35) < 0.001)               // 45 s trimmed range minus the 10 s cut
        #expect(c.endFadeSeconds == 4)
        #expect(abs(c.trackPosition(atMixTime: c.start + 14) - 19) < 0.001)
        #expect(abs(c.trackPosition(atMixTime: c.start + 16) - 31) < 0.001)   // jumped over 20…30
        #expect(abs(d.start - (c.end + 2)) < 0.001)         // the gap, no overlap
        #expect(d.trackFrom == 0 && d.stretch == nil)
        #expect(abs(d.duration - manifest.tracks["d"]!.duration) < 0.001)
    }

    @Test func spliceKeepsLengthAndJumpsOverTheCut() {
        let rate = 1000.0
        // Source sample value = its track time in seconds, so we can see which part played.
        let source = [(0..<60_000).map { Float($0) / Float(rate) }]
        var item = MixSchedule.Item(trackID: "c", blockID: "b", start: 0, end: 35, trackFrom: 5)
        item.cuts = [BlockEntry.Cut(from: 20, to: 30)]
        let out = MixRenderer.splice(source, item: item, sampleRate: rate)
        #expect(out[0].count == 35_000)
        #expect(abs(out[0][1_000] - 6) < 0.01)
        #expect(abs(out[0][20_000] - 35) < 0.01)            // 15 s in → 20 s, then +10 s jump
        #expect(abs(out[0].last! - 50) < 0.01)
    }

    @Test func mixSetCutsBringTheNextSongInEarlier() {
        var manifest = makeSetsManifest()
        let index = manifest.sets.firstIndex { $0.id == "dance" }!
        let before = MixSchedule(manifest: manifest, setID: "dance", chain: false).items
        manifest.sets[index].timeline[0].entries[0].cuts = [BlockEntry.Cut(from: 10, to: 20)]
        let after = MixSchedule(manifest: manifest, setID: "dance", chain: false).items
        #expect(after[0].cuts.count == 1)
        #expect(abs((before[1].start - after[1].start) - 10) < 0.001)   // the blend into "d" starts 10 s earlier
        #expect(abs(after[0].end - after[1].start - (before[0].end - before[1].start)) < 0.001)   // same overlap
        #expect(!Validator().validate(manifest).issues.contains { $0.code.hasPrefix("E") })
    }

    @Test func playlistFieldsRoundTrip() throws {
        let manifest = playlistManifest()
        let data = try EncoreCoding.encoder().encode(manifest)
        let back = try EncoreCoding.decoder().decode(Manifest.self, from: data)
        #expect(back == manifest)
        #expect(back.set(id: "dance")?.isPlaylist == true)
        #expect(back.set(id: "dinner")?.style == .mix)
    }

    @Test func mutesSilenceInPlaceAndKeepLength() {
        let rate = 1000.0
        var item = MixSchedule.Item(trackID: "c", blockID: "b", start: 100, end: 135, trackFrom: 5)
        item.cuts = [BlockEntry.Cut(from: 20, to: 30)]
        item.mutes = [BlockEntry.Cut(from: 40, to: 41)]     // after the cut: edit time 25…26
        var region = [[Float](repeating: 1, count: 35_000)]
        MixRenderer.applyMutes(&region, item: item, sampleRate: rate)
        #expect(region[0].count == 35_000)
        #expect(region[0][25_500] == 0)
        #expect(region[0][24_000] == 1 && region[0][27_000] == 1)
        #expect(item.mixTime(ofTrackPosition: 25) == nil)   // inside the cut
        // Mix sets carry mutes too.
        var manifest = makeSetsManifest()
        let index = manifest.sets.firstIndex { $0.id == "dance" }!
        manifest.sets[index].timeline[0].entries[0].mutes = [BlockEntry.Cut(from: 30, to: 30.5)]
        let items = MixSchedule(manifest: manifest, setID: "dance", chain: false).items
        #expect(items[0].mutes.count == 1)
        #expect(!Validator().validate(manifest).issues.contains { $0.code.hasPrefix("E") || $0.code == "W312_PLAYLIST_ONLY" })
    }
}


struct PlaylistValidationTests {
    /// Songs side by side in one block: a playlist set needs no transitions, a mix set still does.
    @Test @MainActor func onlyMixSetsNeedTransitions() throws {
        let package = try SetEngineTests().makePackage()
        func missing(_ style: MixSet.Style) throws -> Int {
            var manifest = package.manifest
            let i = try #require(manifest.sets.firstIndex { $0.id == "dance" })
            manifest.transitions.removeAll { $0.from == "c" && $0.to == "d" }
            manifest.sets[i].style = style
            return Validator(packageURL: package.url).validate(manifest).issues.filter { $0.code == "E309_MISSING_TRANSITION" }.count
        }
        #expect(try missing(.playlist) == 0)
        #expect(try missing(.mix) == 1)
    }
}

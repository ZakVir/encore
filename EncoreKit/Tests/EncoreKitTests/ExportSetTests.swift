import Foundation
import Testing
@testable import EncoreKit

@MainActor struct ExportSetTests {
    @Test func rendersEachSetFromZeroAndWritesM4A() throws {
        let package = try SetEngineTests().makePackage()
        #expect(!package.manifest.sets.isEmpty)
        for set in package.manifest.sets {
            let schedule = MixSchedule(manifest: package.manifest, setID: set.id, chain: false)
            guard !schedule.items.isEmpty else { continue }
            let origin = schedule.items.map(\.start).min()!
            let out = try MixRenderer().renderSet(package: package, setID: set.id)
            #expect(abs(out.duration - (schedule.totalDuration - origin)) < 1.0)
            let url = FileManager.default.temporaryDirectory.appendingPathComponent("export-\(set.id).m4a")
            try? FileManager.default.removeItem(at: url)
            try AudioIO.writeAAC(out.channels, sampleRate: out.sampleRate, to: url)
            #expect(((try? FileManager.default.attributesOfItem(atPath: url.path)[.size] as? Int) ?? 0) > 1000)
        }
    }

    /// Real audio: the demo party on this Mac, if present.
    @Test func demoSetHasSound() throws {
        let url = FileManager.default.homeDirectoryForCurrentUser.appending(path: "Music/Encore/Mixes/Demo.encore")
        guard FileManager.default.fileExists(atPath: url.path) else { return }
        let package = try EncorePackage.load(from: url)
        let set = try #require(package.manifest.sets.first)
        let out = try MixRenderer().renderSet(package: package, setID: set.id)
        let dest = FileManager.default.temporaryDirectory.appendingPathComponent("demo-export.m4a")
        try? FileManager.default.removeItem(at: dest)
        try AudioIO.writeAAC(out.channels, sampleRate: out.sampleRate, to: dest)
        print("DEMO EXPORT", set.name, out.duration, out.peak, dest.path)
        #expect(out.peak > 0.05)
        #expect(out.duration > 30)
    }
}

import Foundation
import Network
import Testing
@testable import EncoreKit

@Suite("M9 Robustness — Corrupt Files & Network Drop")
struct RobustnessTests {
    private func makeTempDir(_ label: String) throws -> URL {
        let dir = FileManager.default.temporaryDirectory.appending(path: "encore-robust-\(label)-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    private func makeBaseManifest() -> Manifest {
        Manifest(
            createdBy: CreatedBy(tool: "robustness-test", toolVersion: "1.0"),
            event: Event(name: "Test Party", date: "2026-12-20", timezone: "America/Chicago")
        )
    }

    // MARK: - Corrupt Manifest & Package Tests

    @Test("Truncated, empty, and non-JSON manifests fail cleanly with EncoreError.invalidManifest")
    func corruptManifestJSON() throws {
        let dir = try makeTempDir("json")
        defer { try? FileManager.default.removeItem(at: dir) }

        let cases: [(String, Data)] = [
            ("truncated", Data("{\"format\":\"encore\",\"version\":1,\"event\":".utf8)),
            ("empty", Data()),
            ("not-json", Data("this is not json at all".utf8)),
        ]

        for (name, bytes) in cases {
            let pkg = dir.appending(path: "\(name).encore")
            try EncorePackage.create(at: pkg, manifest: makeBaseManifest())
            try bytes.write(to: pkg.appending(path: "manifest.json"), options: .atomic)

            var threwInvalid = false
            do {
                _ = try EncorePackage.load(from: pkg)
            } catch EncoreError.invalidManifest(let msg) {
                threwInvalid = !msg.isEmpty
            }
            #expect(threwInvalid, "Expected EncoreError.invalidManifest for \(name)")

            let report = Validator.validate(package: pkg)
            #expect(!report.isValid)
            #expect(report.errors.contains { $0.code == "E001_UNREADABLE" })
        }
    }

    @Test("Unsupported format 'other' and version 99 produce clear errors")
    func unsupportedFormatAndVersion() throws {
        let dir = try makeTempDir("format-version")
        defer { try? FileManager.default.removeItem(at: dir) }

        // format: "other"
        let badFormatPkg = dir.appending(path: "bad-format.encore")
        var badFormatManifest = makeBaseManifest()
        badFormatManifest.format = "other"
        try EncorePackage.create(at: badFormatPkg, manifest: badFormatManifest)

        var caughtFormat = false
        do {
            _ = try EncorePackage.load(from: badFormatPkg)
        } catch EncoreError.unsupportedFormat(let fmt) {
            caughtFormat = (fmt == "other")
        }
        #expect(caughtFormat)
        #expect(!Validator.validate(package: badFormatPkg).isValid)
        #expect(Validator().validate(badFormatManifest).errors.contains { $0.code == "E002_FORMAT" })

        // version: 99
        let badVersionPkg = dir.appending(path: "bad-version.encore")
        var badVersionManifest = makeBaseManifest()
        badVersionManifest.version = 99
        try EncorePackage.create(at: badVersionPkg, manifest: badVersionManifest)

        var caughtVersion = false
        do {
            _ = try EncorePackage.load(from: badVersionPkg)
        } catch EncoreError.unsupportedVersion(let ver) {
            caughtVersion = (ver == 99)
        }
        #expect(caughtVersion)
        #expect(!Validator.validate(package: badVersionPkg).isValid)
        #expect(Validator().validate(badVersionManifest).errors.contains { $0.code == "E003_VERSION" })
    }

    @Test("Missing track file and unsorted beatgrid are caught by Validator")
    func missingTrackAndUnsortedBeats() throws {
        let dir = try makeTempDir("validator")
        defer { try? FileManager.default.removeItem(at: dir) }

        // Missing track file
        let missingTrack = Track(
            id: "t1",
            title: "Ghost Track",
            artist: "Nobody",
            duration: 180,
            bpm: 124,
            key: "A minor",
            camelot: "8A",
            energy: 7,
            genre: "Bollywood",
            file: "tracks/does-not-exist.flac",
            beatgrid: .steady(bpm: 124, duration: 180)
        )
        var missingManifest = makeBaseManifest()
        missingManifest.tracks["t1"] = missingTrack
        let missingPkg = dir.appending(path: "missing-track.encore")
        try EncorePackage.create(at: missingPkg, manifest: missingManifest)

        let missingReport = Validator.validate(package: missingPkg)
        #expect(!missingReport.isValid)
        #expect(missingReport.errors.contains { $0.path.contains("tracks.t1.file") })

        // Unsorted beats
        let unsortedTrack = Track(
            id: "t2",
            title: "Broken Grid",
            artist: "Glitch",
            duration: 120,
            bpm: 120,
            key: "A minor",
            camelot: "8A",
            energy: 6,
            genre: "House",
            file: "tracks/t2.flac",
            beatgrid: Beatgrid(beats: [0.0, 1.0, 0.5, 1.5], downbeats: [0.0])
        )
        var unsortedManifest = makeBaseManifest()
        unsortedManifest.tracks["t2"] = unsortedTrack
        let unsortedPkg = dir.appending(path: "unsorted-beats.encore")
        try EncorePackage.create(at: unsortedPkg, manifest: unsortedManifest)
        try Data("fake-audio".utf8).write(to: unsortedPkg.appending(path: "tracks/t2.flac"))

        let unsortedReport = Validator.validate(package: unsortedPkg)
        #expect(!unsortedReport.isValid)
        #expect(unsortedReport.errors.contains { $0.path.contains("beatgrid") || $0.message.lowercased().contains("beat") })
    }

    @Test("Corrupted .encorez (flipped byte CRC mismatch and truncated archive) throws EncoreError.archive")
    func corruptEncorezArchive() throws {
        let dir = try makeTempDir("encorez")
        defer { try? FileManager.default.removeItem(at: dir) }

        let srcPkg = dir.appending(path: "Sample.encore")
        try EncorePackage.create(at: srcPkg, manifest: makeBaseManifest())
        try Data("some audio payload bytes for crc testing".utf8).write(to: srcPkg.appending(path: "tracks/a.bin"))

        let validArchive = dir.appending(path: "Sample.encorez")
        try ZipArchive.pack(package: srcPkg, to: validArchive)
        let originalBytes = try Data(contentsOf: validArchive)
        #expect(originalBytes.count > 64)

        // 1. Flipped byte in file payload -> CRC mismatch
        var flipped = originalBytes
        let flipIndex = originalBytes.count / 2
        flipped[flipIndex] ^= 0xFF
        let flippedURL = dir.appending(path: "flipped.encorez")
        try flipped.write(to: flippedURL)

        var caughtCRC = false
        do {
            try ZipArchive.unpack(flippedURL, into: dir.appending(path: "out-flipped"))
        } catch EncoreError.archive(let msg) {
            caughtCRC = !msg.isEmpty
        }
        #expect(caughtCRC)

        // 2. Truncated archive
        let truncatedURL = dir.appending(path: "truncated.encorez")
        try originalBytes.prefix(originalBytes.count / 2).write(to: truncatedURL)

        var caughtTruncated = false
        do {
            try ZipArchive.unpack(truncatedURL, into: dir.appending(path: "out-truncated"))
        } catch EncoreError.archive(let msg) {
            caughtTruncated = !msg.isEmpty
        }
        #expect(caughtTruncated)
    }

    // MARK: - Network Drop & Reconnect Test

    @Test("RemoteClient queues .mic(on: true) during server drop and delivers it when server returns on same port")
    func networkDropQueuesAndDeliversMicCommand() async throws {
        let pairingCode = "482910"

        let server1 = RemoteServer(serviceName: "Drop Test Mac", pairingCode: pairingCode, port: .any)
        try server1.start(advertiseBonjour: false)
        let port = try await server1.waitUntilReady()
        #expect(port > 0)

        let client = RemoteClient()
        defer { client.disconnect() }
        client.connect(host: "127.0.0.1", port: port, deviceName: "Drop Test iPhone", pairingCode: pairingCode)

        // Wait for initial connection
        for _ in 0..<60 {
            if client.connectionState == .connected { break }
            try await Task.sleep(for: .milliseconds(50))
        }
        #expect(client.connectionState == .connected)

        // Drop the server
        server1.stop()

        // Wait until client notices disconnect / enters reconnecting or failed state
        for _ in 0..<60 {
            if client.connectionState != .connected { break }
            try await Task.sleep(for: .milliseconds(50))
        }

        // Send mic(on: true) while disconnected — must be queued
        client.send(.mic(on: true))

        // Start a NEW server on the same port
        guard let nwPort = NWEndpoint.Port(rawValue: port) else {
            Issue.record("Invalid port \(port)")
            return
        }
        let server2 = RemoteServer(serviceName: "Drop Test Mac", pairingCode: pairingCode, port: nwPort)
        defer { server2.stop() }
        try server2.start(advertiseBonjour: false)
        _ = try await server2.waitUntilReady()

        // Wait up to 10 seconds for the reconnected client to flush the queued .mic(on: true)
        let receivedTask = Task<Bool, Never> {
            for await incoming in server2.incomingCommands {
                if incoming.command == .mic(on: true) {
                    return true
                }
            }
            return false
        }

        let deadline = Date().addingTimeInterval(10)
        var delivered = false
        while Date() < deadline {
            if client.connectionState == .connected {
                // Give a brief moment for flushed command to arrive
                try await Task.sleep(for: .milliseconds(150))
                if !receivedTask.isCancelled {
                    // Check if task already completed
                    let winner = await withTaskGroup(of: Bool.self) { group in
                        group.addTask { await receivedTask.value }
                        group.addTask {
                            try? await Task.sleep(for: .milliseconds(200))
                            return false
                        }
                        let first = await group.next() ?? false
                        group.cancelAll()
                        return first
                    }
                    if winner {
                        delivered = true
                        break
                    }
                }
            }
            try await Task.sleep(for: .milliseconds(100))
        }
        receivedTask.cancel()
        #expect(delivered)
    }
}

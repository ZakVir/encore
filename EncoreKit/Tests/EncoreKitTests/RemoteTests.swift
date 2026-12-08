import Foundation
import Network
import os
import Testing
@testable import EncoreKit

@Suite("Remote Protocol & Loopback")
struct RemoteTests {
    @Test("ServerMessage and ClientCommand JSON round-trip")
    func messageRoundTrip() throws {
        let now = Date(timeIntervalSince1970: 1_765_000_000)
        let serverMessages: [ServerMessage] = [
            .state(
                nowTrackID: "t1",
                nextTrackID: "t2",
                position: 67.5,
                bpm: 124,
                bar: 35,
                isPlaying: true,
                volume: 0.85,
                sentAt: now
            ),
            .transitionUpcoming(transitionID: "tr1", bar: 1, totalBars: 8),
            .transitionStarted(transitionID: "tr1", bar: 1, totalBars: 8),
            .transitionBar(transitionID: "tr1", bar: 4, totalBars: 8),
            .transitionFinished(transitionID: "tr1", bar: 8, totalBars: 8),
            .momentUpcoming(momentID: "m1", name: "Couple Dance", startsIn: 760),
            .momentStarted(momentID: "m1", name: "Couple Dance"),
            .momentFinished(momentID: "m1", name: "Couple Dance"),
            .mic(MicState(isOn: true, since: now, reason: .button, momentName: nil)),
            .skipStarted(targetTrackID: "t4"),
            .skipFinished(targetTrackID: "t4"),
            .manifestChanged(partyName: "Cousin's Party"),
            .pong(t0: 100.0, t1: 100.01, t2: 100.012),
            .pairingResult(accepted: true, reason: nil),
        ]

        for msg in serverMessages {
            let envelope = RemoteEnvelope(payload: msg)
            let frame = try RemoteFraming.encode(envelope)
            var decoder = RemoteFraming.FrameDecoder()
            let payloads = try decoder.append(frame)
            #expect(payloads.count == 1)
            let decoded = try RemoteFraming.decode(RemoteEnvelope<ServerMessage>.self, from: payloads[0])
            #expect(decoded == envelope)
        }

        let clientCommands: [ClientCommand] = [
            .hello(deviceName: "AJ's iPhone", pairingCode: "123456"),
            .play,
            .pause,
            .mic(on: true),
            .skip(to: "t4", timing: .nextBar),
            .cancelSkip,
            .setVolume(0.75),
            .ping(t0: 1234.567),
        ]

        for cmd in clientCommands {
            let envelope = RemoteEnvelope(payload: cmd)
            let frame = try RemoteFraming.encode(envelope)
            var decoder = RemoteFraming.FrameDecoder()
            let payloads = try decoder.append(frame)
            #expect(payloads.count == 1)
            let decoded = try RemoteFraming.decode(RemoteEnvelope<ClientCommand>.self, from: payloads[0])
            #expect(decoded == envelope)
        }
    }

    @Test("Length-prefixed framing handles split chunks and coalesced frames")
    func framingChunkedDecode() throws {
        let f1 = try RemoteFraming.encode(RemoteEnvelope(payload: ClientCommand.mic(on: true)))
        let f2 = try RemoteFraming.encode(RemoteEnvelope(payload: ClientCommand.setVolume(0.5)))

        var combined = Data()
        combined.append(f1)
        combined.append(f2)

        var decoder = RemoteFraming.FrameDecoder()
        var extracted: [Data] = []
        // Feed 3 bytes at a time to exercise header and payload splitting
        var offset = 0
        while offset < combined.count {
            let end = min(offset + 3, combined.count)
            extracted.append(contentsOf: try decoder.append(combined[offset..<end]))
            offset = end
        }

        #expect(extracted.count == 2)
        let d1 = try RemoteFraming.decode(RemoteEnvelope<ClientCommand>.self, from: extracted[0])
        let d2 = try RemoteFraming.decode(RemoteEnvelope<ClientCommand>.self, from: extracted[1])
        #expect(d1.payload == .mic(on: true))
        #expect(d2.payload == .setVolume(0.5))
    }

    @Test("Loopback: client connects by IP and server receives mic(on: true)")
    func loopbackMicCommand() async throws {
        let server = RemoteServer(serviceName: "Test Mac", pairingCode: "482910", port: .any)
        defer { server.stop() }
        try server.start(advertiseBonjour: false)

        let port = try await server.waitUntilReady()
        #expect(port > 0)

        let client = RemoteClient()
        defer { client.disconnect() }

        // Queue mic(on: true) before connection is ready to also verify offline command queuing
        client.send(.mic(on: true))
        client.connect(host: "127.0.0.1", port: port, deviceName: "Test iPhone", pairingCode: "482910")

        var receivedMicOn = false
        for await incoming in server.incomingCommands {
            if incoming.command == .mic(on: true) {
                receivedMicOn = true
                break
            }
        }

        #expect(receivedMicOn)
    }

    @Test("Loopback file sync transfers 3 files including 1.5 MB and skips .DS_Store/.backups")
    func loopbackFileSync() async throws {
        let fm = FileManager.default
        let tempRoot = fm.temporaryDirectory.appending(path: "encore-sync-test-\(UUID().uuidString)")
        defer { try? fm.removeItem(at: tempRoot) }

        let srcPkg = tempRoot.appending(path: "Cousin's Party.encore")
        try fm.createDirectory(at: srcPkg.appending(path: "tracks"), withIntermediateDirectories: true)
        try fm.createDirectory(at: srcPkg.appending(path: ".backups"), withIntermediateDirectories: true)

        let manifestData = Data("{\"event\":\"Cousin's Party\"}".utf8)
        let lyricsData = Data("{\"lines\":[\"Saffron skies\"]}".utf8)
        let largeData = Data((0..<(1_536 * 1024)).map { UInt8($0 & 0xFF) })

        try manifestData.write(to: srcPkg.appending(path: "manifest.json"))
        try lyricsData.write(to: srcPkg.appending(path: "lyrics.json"))
        try largeData.write(to: srcPkg.appending(path: "tracks/saffron.bin"))
        try Data("ignore".utf8).write(to: srcPkg.appending(path: ".DS_Store"))
        try Data("ignore".utf8).write(to: srcPkg.appending(path: ".backups/old.json"))

        let server = RemoteServer(serviceName: "Sync Mac", pairingCode: "112233", port: .any)
        defer { server.stop() }
        server.setSyncSource(packageURL: srcPkg)
        try server.start(advertiseBonjour: false)
        let port = try await server.waitUntilReady()

        let client = RemoteClient()
        defer { client.disconnect() }
        client.connect(host: "127.0.0.1", port: port, deviceName: "Test iPhone", pairingCode: "112233")

        let destDir = tempRoot.appending(path: "dest")
        let lastProgress = OSAllocatedUnfairLock(initialState: 0.0)
        let syncedURL = try await client.syncParty(into: destDir) { p in
            lastProgress.withLock { $0 = p }
        }

        #expect(syncedURL.lastPathComponent == "Cousin's Party.encore")
        #expect(lastProgress.withLock { $0 } == 1.0)
        #expect(try Data(contentsOf: syncedURL.appending(path: "manifest.json")) == manifestData)
        #expect(try Data(contentsOf: syncedURL.appending(path: "lyrics.json")) == lyricsData)
        #expect(try Data(contentsOf: syncedURL.appending(path: "tracks/saffron.bin")) == largeData)
        #expect(!fm.fileExists(atPath: syncedURL.appending(path: ".DS_Store").path))
        #expect(!fm.fileExists(atPath: syncedURL.appending(path: ".backups").path))
    }

    @Test("Loopback file sync resumes after disconnect mid-transfer")
    func loopbackFileSyncResume() async throws {
        let fm = FileManager.default
        let tempRoot = fm.temporaryDirectory.appending(path: "encore-resume-test-\(UUID().uuidString)")
        defer { try? fm.removeItem(at: tempRoot) }

        let srcPkg = tempRoot.appending(path: "Resume Party.encore")
        try fm.createDirectory(at: srcPkg.appending(path: "tracks"), withIntermediateDirectories: true)

        let smallData = Data("{\"hello\":\"world\"}".utf8)
        let largeData = Data((0..<(1_600 * 1024)).map { UInt8(($0 * 7) & 0xFF) })
        try smallData.write(to: srcPkg.appending(path: "manifest.json"))
        try largeData.write(to: srcPkg.appending(path: "tracks/big.bin"))

        let server = RemoteServer(serviceName: "Resume Mac", pairingCode: nil, port: .any)
        defer { server.stop() }
        server.setSyncSource(packageURL: srcPkg)
        try server.start(advertiseBonjour: false)
        let port = try await server.waitUntilReady()

        let destDir = tempRoot.appending(path: "dest")

        // First attempt: disconnect mid-transfer once > 30% received
        let client1 = RemoteClient()
        client1.connect(host: "127.0.0.1", port: port, deviceName: "Test iPhone")
        let didDrop = OSAllocatedUnfairLock(initialState: false)
        var firstFailed = false
        do {
            _ = try await client1.syncParty(into: destDir) { p in
                if p >= 0.3 {
                    let shouldDrop = didDrop.withLock { dropped -> Bool in
                        if dropped { return false }
                        dropped = true
                        return true
                    }
                    if shouldDrop {
                        client1.disconnect()
                    }
                }
            }
        } catch {
            firstFailed = true
        }
        #expect(firstFailed)

        let partialDir = destDir.appending(path: "Resume Party.encore.partial")
        #expect(fm.fileExists(atPath: partialDir.path))

        // Second attempt: reconnect and resume from partial files
        let client2 = RemoteClient()
        defer { client2.disconnect() }
        client2.connect(host: "127.0.0.1", port: port, deviceName: "Test iPhone")

        let syncedURL = try await client2.syncParty(into: destDir) { _ in }
        #expect(syncedURL.lastPathComponent == "Resume Party.encore")
        #expect(!fm.fileExists(atPath: partialDir.path))
        #expect(try Data(contentsOf: syncedURL.appending(path: "manifest.json")) == smallData)
        #expect(try Data(contentsOf: syncedURL.appending(path: "tracks/big.bin")) == largeData)
    }

    @Test("TLS-PSK: wrong pairing code fails handshake")
    func tlsWrongPairingCodeFails() async throws {
        let server = RemoteServer(serviceName: "TLS Mac", pairingCode: "654321", port: .any)
        defer { server.stop() }
        try server.start(advertiseBonjour: false)
        let port = try await server.waitUntilReady()

        let client = RemoteClient()
        defer { client.disconnect() }
        client.connect(host: "127.0.0.1", port: port, deviceName: "Wrong Code iPhone", pairingCode: "000000")

        // Wait briefly for the TLS handshake to fail (should never reach .connected)
        var sawFailure = false
        for _ in 0..<30 {
            if case .failed = client.connectionState {
                sawFailure = true
                break
            }
            if case .reconnecting = client.connectionState {
                sawFailure = true
                break
            }
            #expect(client.connectionState != .connected)
            try await Task.sleep(for: .milliseconds(50))
        }
        #expect(sawFailure)
    }
}

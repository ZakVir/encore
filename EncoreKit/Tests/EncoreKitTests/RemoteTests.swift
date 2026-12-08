import Foundation
import Network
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
}

import Foundation
import Testing
@testable import EncoreKit

@Suite("Remote Protocol: sets")
struct RemoteSetsTests {
    private func roundTrip<T: Codable & Sendable & Equatable>(_ payload: T) throws -> T {
        let envelope = RemoteEnvelope(payload: payload)
        let frame = try RemoteFraming.encode(envelope)
        var decoder = RemoteFraming.FrameDecoder()
        let payloads = try decoder.append(frame)
        #expect(payloads.count == 1)
        let decoded = try RemoteFraming.decode(RemoteEnvelope<T>.self, from: payloads[0])
        #expect(decoded == envelope)
        return decoded.payload
    }

    @Test("setState and setPlan messages round-trip")
    func serverMessages() throws {
        let plan = [
            SetSummary(id: "dinner", name: "Dinner", kind: "background", startDescription: "When you tap", levelDB: -8),
            SetSummary(id: "dance", name: "Dance Party", kind: "dance", startDescription: "At 8:15 PM", levelDB: 0),
            SetSummary(id: "cake", name: "Cake Cutting", kind: "ceremony", startDescription: "After Dance Party", levelDB: -3),
        ]
        let states = [
            SetState(),
            SetState(currentSetID: "dinner"),
            SetState(currentSetID: "dance", pendingSetID: "cake", pendingStartsIn: 12),
            SetState(currentSetID: "cake", holdingForSetID: "dance"),
            SetState(currentSetID: "dinner", scheduledSetID: "dance", scheduledIn: 45),
        ]
        _ = try roundTrip(ServerMessage.setPlan(plan))
        _ = try roundTrip(ServerMessage.setPlan([]))
        for state in states { _ = try roundTrip(ServerMessage.setState(state)) }
    }

    @Test("goToSet and cancelSetChange commands round-trip, every timing")
    func clientCommands() throws {
        for timing in SkipTiming.allCases {
            let decoded = try roundTrip(ClientCommand.goToSet(id: "dance", timing: timing))
            #expect(decoded == .goToSet(id: "dance", timing: timing))
        }
        _ = try roundTrip(ClientCommand.cancelSetChange)
    }

    @Test("Existing messages keep their encoding")
    func oldCasesUnchanged() throws {
        let play = try RemoteFraming.makeEncoder().encode(ClientCommand.play)
        #expect(String(decoding: play, as: UTF8.self) == #"{"play":{}}"#)
        let cancel = try RemoteFraming.makeEncoder().encode(ClientCommand.cancelSkip)
        #expect(String(decoding: cancel, as: UTF8.self) == #"{"cancelSkip":{}}"#)
        let mic = try RemoteFraming.makeEncoder().encode(ClientCommand.mic(on: true))
        #expect(String(decoding: mic, as: UTF8.self) == #"{"mic":{"on":true}}"#)
    }

    @Test("SetSummary plan follows the manifest's running order")
    func planFromManifest() {
        let manifest = makeSetsManifest()
        let plan = SetSummary.plan(for: manifest)
        #expect(plan.map(\.id) == ["dinner", "dance", "cake"])
        #expect(plan[0].kind == "background")
        #expect(plan[0].kindName == "Background")
        #expect(plan[0].levelDB == -8)
        #expect(plan[0].startDescription == "When you tap")
        #expect(plan[2].startDescription == "After Dance")
    }
}

@Suite("Remote sets loopback")
struct RemoteSetsLoopbackTests {
    @Test("Loopback: the Mac receives goToSet and cancelSetChange from the iPhone")
    func loopbackSetCommands() async throws {
        let server = RemoteServer(serviceName: "Test Mac", pairingCode: "482910", port: .any)
        defer { server.stop() }
        try server.start(advertiseBonjour: false)
        let port = try await server.waitUntilReady()

        let client = RemoteClient()
        defer { client.disconnect() }
        client.send(.goToSet(id: "dance", timing: .phraseEnd))
        client.send(.cancelSetChange)
        client.connect(host: "127.0.0.1", port: port, deviceName: "Test iPhone", pairingCode: "482910")

        var received: [ClientCommand] = []
        for await incoming in server.incomingCommands {
            if incoming.command == .goToSet(id: "dance", timing: .phraseEnd) || incoming.command == .cancelSetChange {
                received.append(incoming.command)
            }
            if received.count == 2 { break }
        }
        #expect(received == [.goToSet(id: "dance", timing: .phraseEnd), .cancelSetChange])
    }
}

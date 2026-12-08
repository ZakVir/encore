import Foundation
import Network

/// Mac-side remote control server advertising `_encore._tcp` over Bonjour and accepting framed JSON commands.
public final class RemoteServer: @unchecked Sendable {
    public struct IncomingCommand: Sendable, Equatable {
        public let clientID: UUID
        public let command: ClientCommand

        public init(clientID: UUID, command: ClientCommand) {
            self.clientID = clientID
            self.command = command
        }
    }

    private final class ClientSession: @unchecked Sendable {
        let id = UUID()
        let connection: NWConnection
        var decoder = RemoteFraming.FrameDecoder()
        var isAuthenticated: Bool

        init(connection: NWConnection, requiresPairing: Bool) {
            self.connection = connection
            self.isAuthenticated = !requiresPairing
        }
    }

    private let queue = DispatchQueue(label: "app.encore.remote.server")
    private let serviceName: String
    private let pairingCode: String?
    private let requestedPort: NWEndpoint.Port

    private var listener: NWListener?
    private var sessions: [UUID: ClientSession] = [:]
    private var readyPort: UInt16?
    private var readyContinuations: [CheckedContinuation<UInt16, Error>] = []

    private let commandContinuation: AsyncStream<IncomingCommand>.Continuation
    public let incomingCommands: AsyncStream<IncomingCommand>

    public init(serviceName: String, pairingCode: String? = nil, port: NWEndpoint.Port = .any) {
        self.serviceName = serviceName
        self.pairingCode = pairingCode
        self.requestedPort = port

        var cont: AsyncStream<IncomingCommand>.Continuation!
        self.incomingCommands = AsyncStream { cont = $0 }
        self.commandContinuation = cont
    }

    deinit {
        stop()
    }

    public var port: UInt16? {
        queue.sync { readyPort }
    }

    public func start(advertiseBonjour: Bool = true) throws {
        let params = NWParameters.tcp
        params.includePeerToPeer = true
        let newListener = try NWListener(using: params, on: requestedPort)

        if advertiseBonjour {
            let txt = NWTXTRecord(["name": serviceName])
            newListener.service = NWListener.Service(
                name: serviceName,
                type: RemoteProtocolConstants.serviceType,
                txtRecord: txt
            )
        }

        newListener.stateUpdateHandler = { [weak self] state in
            guard let self else { return }
            switch state {
            case .ready:
                let boundPort = newListener.port?.rawValue ?? 0
                self.readyPort = boundPort
                let waiters = self.readyContinuations
                self.readyContinuations.removeAll()
                for waiter in waiters {
                    waiter.resume(returning: boundPort)
                }
            case .failed(let error):
                let waiters = self.readyContinuations
                self.readyContinuations.removeAll()
                for waiter in waiters {
                    waiter.resume(throwing: error)
                }
            default:
                break
            }
        }

        newListener.newConnectionHandler = { [weak self] connection in
            self?.accept(connection)
        }

        queue.sync {
            self.listener = newListener
        }
        newListener.start(queue: queue)
    }

    public func waitUntilReady() async throws -> UInt16 {
        try await withCheckedThrowingContinuation { continuation in
            queue.async { [weak self] in
                guard let self else {
                    continuation.resume(throwing: CancellationError())
                    return
                }
                if let port = self.readyPort {
                    continuation.resume(returning: port)
                } else {
                    self.readyContinuations.append(continuation)
                }
            }
        }
    }

    public func broadcast(_ message: ServerMessage) {
        let envelope = RemoteEnvelope(payload: message)
        guard let data = try? RemoteFraming.encode(envelope) else { return }
        queue.async { [weak self] in
            guard let self else { return }
            for session in self.sessions.values where session.isAuthenticated {
                session.connection.send(content: data, completion: .idempotent)
            }
        }
    }

    public func stop() {
        queue.async { [weak self] in
            guard let self else { return }
            self.listener?.cancel()
            self.listener = nil
            for session in self.sessions.values {
                session.connection.cancel()
            }
            self.sessions.removeAll()
            self.readyPort = nil
            let waiters = self.readyContinuations
            self.readyContinuations.removeAll()
            for waiter in waiters {
                waiter.resume(throwing: CancellationError())
            }
            self.commandContinuation.finish()
        }
    }

    // MARK: - Private (called on `queue`)

    private func accept(_ connection: NWConnection) {
        let session = ClientSession(connection: connection, requiresPairing: pairingCode != nil)
        sessions[session.id] = session

        connection.stateUpdateHandler = { [weak self] state in
            guard let self else { return }
            switch state {
            case .failed, .cancelled:
                self.sessions.removeValue(forKey: session.id)
            default:
                break
            }
        }

        connection.start(queue: queue)
        receiveLoop(for: session)
    }

    private func receiveLoop(for session: ClientSession) {
        session.connection.receive(minimumIncompleteLength: 1, maximumLength: 65_536) { [weak self] data, _, isComplete, error in
            guard let self else { return }
            if let data, !data.isEmpty {
                do {
                    let frames = try session.decoder.append(data)
                    for frame in frames {
                        let envelope = try RemoteFraming.decode(RemoteEnvelope<ClientCommand>.self, from: frame)
                        self.handle(envelope.payload, from: session)
                    }
                } catch {
                    session.connection.cancel()
                    self.sessions.removeValue(forKey: session.id)
                    return
                }
            }

            if isComplete || error != nil {
                session.connection.cancel()
                self.sessions.removeValue(forKey: session.id)
                return
            }

            self.receiveLoop(for: session)
        }
    }

    private func handle(_ command: ClientCommand, from session: ClientSession) {
        switch command {
        case .hello(_, let code):
            if let expected = pairingCode {
                if code == expected {
                    session.isAuthenticated = true
                    send(.pairingResult(accepted: true, reason: nil), to: session)
                } else {
                    session.isAuthenticated = false
                    send(.pairingResult(accepted: false, reason: "Invalid pairing code."), to: session)
                    return
                }
            } else {
                session.isAuthenticated = true
                send(.pairingResult(accepted: true, reason: nil), to: session)
            }
            commandContinuation.yield(IncomingCommand(clientID: session.id, command: command))

        case .ping(let t0):
            let t1 = Date().timeIntervalSince1970
            let t2 = Date().timeIntervalSince1970
            send(.pong(t0: t0, t1: t1, t2: t2), to: session)

        default:
            guard session.isAuthenticated else {
                send(.pairingResult(accepted: false, reason: "Pairing required."), to: session)
                return
            }
            commandContinuation.yield(IncomingCommand(clientID: session.id, command: command))
        }
    }

    private func send(_ message: ServerMessage, to session: ClientSession) {
        let envelope = RemoteEnvelope(payload: message)
        guard let data = try? RemoteFraming.encode(envelope) else { return }
        session.connection.send(content: data, completion: .idempotent)
    }
}

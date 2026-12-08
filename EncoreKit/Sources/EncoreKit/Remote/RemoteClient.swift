import Foundation
import Network

public struct DiscoveredMac: Identifiable, Hashable, Sendable {
    public let id: String
    public let name: String
    public let endpoint: NWEndpoint

    public init(id: String, name: String, endpoint: NWEndpoint) {
        self.id = id
        self.name = name
        self.endpoint = endpoint
    }
}

public enum RemoteConnectionState: Sendable, Equatable {
    case disconnected
    case connecting
    case connected
    case reconnecting(attempt: Int)
    case failed(String)
}

/// iPhone-side remote client: browses `_encore._tcp`, connects by Bonjour endpoint or IP,
/// auto-reconnects with exponential backoff, queues commands while offline, and estimates clock offset.
public final class RemoteClient: @unchecked Sendable {
    private let queue = DispatchQueue(label: "app.encore.remote.client")

    private var browser: NWBrowser?
    private var connection: NWConnection?
    private var decoder = RemoteFraming.FrameDecoder()

    private var currentTarget: NWEndpoint?
    private var deviceName: String = "iPhone"
    private var pairingCode: String?
    private var shouldReconnect = false
    private var reconnectAttempt = 0
    private var reconnectWorkItem: DispatchWorkItem?

    private var stateValue: RemoteConnectionState = .disconnected
    private var queuedCommands: [ClientCommand] = []
    private var clockOffsetValue: Double = 0

    private let discoveredContinuation: AsyncStream<[DiscoveredMac]>.Continuation
    public let discoveredMacs: AsyncStream<[DiscoveredMac]>

    private let messageContinuation: AsyncStream<ServerMessage>.Continuation
    public let serverMessages: AsyncStream<ServerMessage>

    public init() {
        var discCont: AsyncStream<[DiscoveredMac]>.Continuation!
        self.discoveredMacs = AsyncStream { discCont = $0 }
        self.discoveredContinuation = discCont

        var msgCont: AsyncStream<ServerMessage>.Continuation!
        self.serverMessages = AsyncStream { msgCont = $0 }
        self.messageContinuation = msgCont
    }

    deinit {
        disconnect()
        stopBrowsing()
        discoveredContinuation.finish()
        messageContinuation.finish()
    }

    public var connectionState: RemoteConnectionState {
        queue.sync { stateValue }
    }

    /// Estimated clock offset (serverTime - clientTime) in seconds, updated on each `.pong`.
    public var clockOffsetSeconds: Double {
        queue.sync { clockOffsetValue }
    }

    // MARK: - Bonjour Browsing

    public func startBrowsing() {
        queue.async { [weak self] in
            guard let self else { return }
            self.browser?.cancel()
            let params = NWParameters()
            params.includePeerToPeer = true
            let newBrowser = NWBrowser(
                for: .bonjour(type: RemoteProtocolConstants.serviceType, domain: nil),
                using: params
            )
            newBrowser.browseResultsChangedHandler = { [weak self] results, _ in
                guard let self else { return }
                let macs = results.compactMap { result -> DiscoveredMac? in
                    guard case let .service(name, type, domain, _) = result.endpoint else { return nil }
                    return DiscoveredMac(
                        id: "\(name).\(type).\(domain)",
                        name: name,
                        endpoint: result.endpoint
                    )
                }.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
                self.discoveredContinuation.yield(macs)
            }
            self.browser = newBrowser
            newBrowser.start(queue: self.queue)
        }
    }

    public func stopBrowsing() {
        queue.async { [weak self] in
            self?.browser?.cancel()
            self?.browser = nil
        }
    }

    // MARK: - Connection

    public func connect(to endpoint: NWEndpoint, deviceName: String = "iPhone", pairingCode: String? = nil) {
        queue.async { [weak self] in
            guard let self else { return }
            self.currentTarget = endpoint
            self.deviceName = deviceName
            self.pairingCode = pairingCode
            self.shouldReconnect = true
            self.reconnectAttempt = 0
            self.openConnection(to: endpoint)
        }
    }

    public func connect(host: String, port: UInt16, deviceName: String = "iPhone", pairingCode: String? = nil) {
        guard let nwPort = NWEndpoint.Port(rawValue: port) else {
            queue.async { [weak self] in
                self?.stateValue = .failed("Invalid port \(port).")
            }
            return
        }
        let endpoint = NWEndpoint.hostPort(host: NWEndpoint.Host(host), port: nwPort)
        connect(to: endpoint, deviceName: deviceName, pairingCode: pairingCode)
    }

    public func disconnect() {
        queue.async { [weak self] in
            guard let self else { return }
            self.shouldReconnect = false
            self.reconnectWorkItem?.cancel()
            self.reconnectWorkItem = nil
            self.connection?.cancel()
            self.connection = nil
            self.currentTarget = nil
            self.stateValue = .disconnected
        }
    }

    // MARK: - Commands & Clock Sync

    public func send(_ command: ClientCommand) {
        queue.async { [weak self] in
            guard let self else { return }
            if self.stateValue == .connected, let conn = self.connection {
                self.transmit(command, over: conn)
            } else {
                self.queuedCommands.append(command)
            }
        }
    }

    public func sendPing() {
        send(.ping(t0: Date().timeIntervalSince1970))
    }

    // MARK: - Private (called on `queue`)

    private func openConnection(to endpoint: NWEndpoint) {
        reconnectWorkItem?.cancel()
        reconnectWorkItem = nil
        connection?.cancel()
        decoder = RemoteFraming.FrameDecoder()
        stateValue = reconnectAttempt == 0 ? .connecting : .reconnecting(attempt: reconnectAttempt)

        let params = NWParameters.tcp
        params.includePeerToPeer = true
        let conn = NWConnection(to: endpoint, using: params)
        connection = conn

        conn.stateUpdateHandler = { [weak self] state in
            guard let self, self.connection === conn else { return }
            switch state {
            case .ready:
                self.reconnectAttempt = 0
                self.stateValue = .connected
                self.transmit(.hello(deviceName: self.deviceName, pairingCode: self.pairingCode), over: conn)
                self.flushQueuedCommands(over: conn)
                self.receiveLoop(for: conn)
            case .failed(let error):
                self.stateValue = .failed(error.localizedDescription)
                self.scheduleReconnectIfNeeded()
            case .cancelled:
                if self.shouldReconnect {
                    self.scheduleReconnectIfNeeded()
                } else {
                    self.stateValue = .disconnected
                }
            default:
                break
            }
        }

        conn.start(queue: queue)
    }

    private func transmit(_ command: ClientCommand, over conn: NWConnection) {
        let envelope = RemoteEnvelope(payload: command)
        guard let data = try? RemoteFraming.encode(envelope) else { return }
        conn.send(content: data, completion: .idempotent)
    }

    private func flushQueuedCommands(over conn: NWConnection) {
        guard !queuedCommands.isEmpty else { return }
        let pending = queuedCommands
        queuedCommands.removeAll()
        for command in pending {
            transmit(command, over: conn)
        }
    }

    private func receiveLoop(for conn: NWConnection) {
        conn.receive(minimumIncompleteLength: 1, maximumLength: 65_536) { [weak self] data, _, isComplete, error in
            guard let self, self.connection === conn else { return }
            if let data, !data.isEmpty {
                do {
                    let frames = try self.decoder.append(data)
                    for frame in frames {
                        let envelope = try RemoteFraming.decode(RemoteEnvelope<ServerMessage>.self, from: frame)
                        self.handle(envelope.payload)
                    }
                } catch {
                    conn.cancel()
                    return
                }
            }

            if isComplete || error != nil {
                conn.cancel()
                return
            }

            self.receiveLoop(for: conn)
        }
    }

    private func handle(_ message: ServerMessage) {
        if case let .pong(t0, t1, t2) = message {
            let t3 = Date().timeIntervalSince1970
            // NTP offset estimate: ((t1 - t0) + (t2 - t3)) / 2
            clockOffsetValue = ((t1 - t0) + (t2 - t3)) / 2.0
        }
        messageContinuation.yield(message)
    }

    private func scheduleReconnectIfNeeded() {
        guard shouldReconnect, let target = currentTarget else { return }
        reconnectAttempt += 1
        let delay = min(8.0, 0.5 * pow(2.0, Double(reconnectAttempt - 1)))
        stateValue = .reconnecting(attempt: reconnectAttempt)

        let item = DispatchWorkItem { [weak self] in
            guard let self, self.shouldReconnect else { return }
            self.openConnection(to: target)
        }
        reconnectWorkItem = item
        queue.asyncAfter(deadline: .now() + delay, execute: item)
    }
}

import CryptoKit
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
    /// The Mac answered on the current connection / at least once since `connect` (so the code is right).
    private var heardOnThisConnection = false
    private var letInOnThisConnection = false
    private var heardFromTarget = false
    private var refusals = 0
    private var rejectedValue = false
    private var unansweredValue = 0

    /// Attempts since `connect` where the Mac never answered (a wrong code over two links at once stalls like this
    /// instead of being reported as refused).
    public var unansweredAttempts: Int { queue.sync { unansweredValue } }

    /// The Mac is there but refuses the connection: the pairing code is missing or wrong. Stops retrying.
    public var pairingRejected: Bool { queue.sync { rejectedValue } }

    private var stateValue: RemoteConnectionState = .disconnected
    private var queuedCommands: [ClientCommand] = []
    private var clockOffsetValue: Double = 0
    private var syncWaiter: CheckedContinuation<ServerMessage, Error>?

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
            self.heardFromTarget = false
            self.refusals = 0
            self.rejectedValue = false
            self.unansweredValue = 0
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
            if let waiter = self.syncWaiter {
                self.syncWaiter = nil
                waiter.resume(throwing: RemoteSyncError.disconnected)
            }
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

    // MARK: - Resumable File Sync

    /// Syncs the Mac's current `.encore` package into `directory`, resuming any partial download.
    /// Writes into `<PartyName>.encore.partial` and atomically renames to `<PartyName>.encore` on completion.
    public func syncParty(into directory: URL, progress: @Sendable (Double) -> Void) async throws -> URL {
        let manifestMsg = try await requestSyncMessage(.requestSync(partyName: nil, haveFiles: [:]))
        guard case let .syncManifest(partyName, files) = manifestMsg else {
            throw RemoteSyncError.unexpectedResponse
        }
        guard !partyName.isEmpty else {
            throw RemoteSyncError.noSyncSource
        }

        let fm = FileManager.default
        try fm.createDirectory(at: directory, withIntermediateDirectories: true)
        let partialURL = directory.appending(path: "\(partyName).encore.partial")
        let finalURL = directory.appending(path: "\(partyName).encore")
        try fm.createDirectory(at: partialURL, withIntermediateDirectories: true)

        let totalBytes = files.reduce(Int64(0)) { $0 + $1.size }
        var completedBytes: Int64 = 0

        for file in files {
            let destURL = partialURL.appending(path: file.path)
            try fm.createDirectory(at: destURL.deletingLastPathComponent(), withIntermediateDirectories: true)

            var offset: Int64 = 0
            if fm.fileExists(atPath: destURL.path) {
                let attrs = try fm.attributesOfItem(atPath: destURL.path)
                let existingSize = (attrs[.size] as? NSNumber)?.int64Value ?? 0
                if existingSize == file.size, RemoteServer.sha256Hex(of: destURL) == file.sha256 {
                    completedBytes += file.size
                    progress(totalBytes > 0 ? min(1.0, Double(completedBytes) / Double(totalBytes)) : 1.0)
                    continue
                } else if existingSize > 0 && existingSize < file.size {
                    offset = existingSize
                    completedBytes += existingSize
                    progress(totalBytes > 0 ? min(1.0, Double(completedBytes) / Double(totalBytes)) : 1.0)
                } else {
                    try fm.removeItem(at: destURL)
                }
            }

            if file.size == 0 {
                fm.createFile(atPath: destURL.path, contents: Data())
            } else {
                if !fm.fileExists(atPath: destURL.path) {
                    fm.createFile(atPath: destURL.path, contents: nil)
                }
                let handle = try FileHandle(forWritingTo: destURL)
                defer { try? handle.close() }
                try handle.seek(toOffset: UInt64(offset))

                while offset < file.size {
                    let msg = try await requestSyncMessage(
                        .requestChunk(path: file.path, offset: offset, length: RemoteProtocolConstants.syncChunkSize)
                    )
                    guard case let .fileChunk(chunkPath, _, data, isLast) = msg, chunkPath == file.path else {
                        throw RemoteSyncError.unexpectedResponse
                    }
                    if !data.isEmpty {
                        try handle.write(contentsOf: data)
                        offset += Int64(data.count)
                        completedBytes += Int64(data.count)
                        progress(totalBytes > 0 ? min(1.0, Double(completedBytes) / Double(totalBytes)) : 1.0)
                    }
                    if isLast { break }
                }
            }

            guard RemoteServer.sha256Hex(of: destURL) == file.sha256 else {
                try? fm.removeItem(at: destURL)
                throw RemoteSyncError.checksumMismatch(path: file.path)
            }
        }

        if fm.fileExists(atPath: finalURL.path) {
            try fm.removeItem(at: finalURL)
        }
        try fm.moveItem(at: partialURL, to: finalURL)
        progress(1.0)
        return finalURL
    }

    /// One small file of the Mac's open party (art, lyrics), read in chunks over the same connection.
    public func fetchFile(_ path: String, maxBytes: Int64 = 8_000_000) async throws -> Data {
        var data = Data()
        while Int64(data.count) < maxBytes {
            let msg = try await requestSyncMessage(.requestChunk(path: path, offset: Int64(data.count),
                                                                 length: RemoteProtocolConstants.syncChunkSize))
            guard case let .fileChunk(chunkPath, _, chunk, isLast) = msg, chunkPath == path else {
                throw RemoteSyncError.unexpectedResponse
            }
            data.append(chunk)
            if isLast || chunk.isEmpty { break }
        }
        return data
    }

    private func requestSyncMessage(_ command: ClientCommand) async throws -> ServerMessage {
        try await withCheckedThrowingContinuation { continuation in
            queue.async { [weak self] in
                guard let self else {
                    continuation.resume(throwing: RemoteSyncError.disconnected)
                    return
                }
                if self.stateValue == .disconnected && !self.shouldReconnect {
                    continuation.resume(throwing: RemoteSyncError.disconnected)
                    return
                }
                self.syncWaiter = continuation
                if self.stateValue == .connected, let conn = self.connection {
                    self.transmit(command, over: conn)
                } else {
                    self.queuedCommands.append(command)
                }
            }
        }
    }

    // MARK: - Private (called on `queue`)

    private func openConnection(to endpoint: NWEndpoint) {
        reconnectWorkItem?.cancel()
        reconnectWorkItem = nil
        connection?.cancel()
        decoder = RemoteFraming.FrameDecoder()
        stateValue = reconnectAttempt == 0 ? .connecting : .reconnecting(attempt: reconnectAttempt)

        heardOnThisConnection = false
        let params = RemoteTLS.makeParameters(pairingCode: pairingCode)
        let conn = NWConnection(to: endpoint, using: params)
        connection = conn

        letInOnThisConnection = false
        conn.stateUpdateHandler = { [weak self] state in
            guard let self, self.connection === conn else { return }
            Self.log("\(state) via \(conn.currentPath?.availableInterfaces.map(\.name).joined(separator: ",") ?? "-")")
            switch state {
            case .ready:
                self.letInOnThisConnection = true
                // Not "connected" until the Mac answers: without the right code it hangs up right after this.
                self.transmit(.hello(deviceName: self.deviceName, pairingCode: self.pairingCode), over: conn)
                self.receiveLoop(for: conn)
            case .waiting(let error):
                if case .tls = error, !self.heardFromTarget { self.rejectPairing(); return }
                self.stateValue = .failed(error.localizedDescription)
                if let waiter = self.syncWaiter {
                    self.syncWaiter = nil
                    waiter.resume(throwing: RemoteSyncError.disconnected)
                }
            case .failed(let error):
                if case .tls = error, !self.heardFromTarget { self.rejectPairing(); return }
                // Let in, then hung up on without a word, twice: the code, not the network.
                if self.letInOnThisConnection, !self.heardFromTarget {
                    self.refusals += 1
                    if self.refusals >= 2 { self.rejectPairing(); return }
                }
                self.stateValue = .failed(error.localizedDescription)
                if let waiter = self.syncWaiter {
                    self.syncWaiter = nil
                    waiter.resume(throwing: RemoteSyncError.disconnected)
                }
                self.scheduleReconnectIfNeeded()
            case .cancelled:
                if let waiter = self.syncWaiter {
                    self.syncWaiter = nil
                    waiter.resume(throwing: RemoteSyncError.disconnected)
                }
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
        // A Mac that moved or a stale Bonjour record can leave an attempt hanging: give up after 4 s and try afresh.
        queue.asyncAfter(deadline: .now() + 4) { [weak self, weak conn] in
            guard let self, let conn, self.connection === conn, !self.heardOnThisConnection else { return }
            self.unansweredValue += 1
            conn.cancel()
        }
    }

    /// Back in the app, or the network changed: try now instead of waiting out the backoff.
    public func retryNow() {
        queue.async { [weak self] in
            guard let self, self.shouldReconnect, let target = self.currentTarget, self.stateValue != .connected else { return }
            self.reconnectAttempt = 0
            self.openConnection(to: target)
        }
    }

    private func heardFromMac(over conn: NWConnection) {
        guard !heardOnThisConnection else { return }
        heardOnThisConnection = true
        heardFromTarget = true
        refusals = 0
        reconnectAttempt = 0
        stateValue = .connected
        flushQueuedCommands(over: conn)
    }

    /// Set ENCORE_NETLOG=1 (devicectl --environment-variables) to see each connection step. Never logs codes.
    static func log(_ text: String) {
        if ProcessInfo.processInfo.environment["ENCORE_NETLOG"] != nil { FileHandle.standardError.write(Data("[net] \(text)\n".utf8)) }
    }

    private func rejectPairing() {
        rejectedValue = true
        shouldReconnect = false
        reconnectWorkItem?.cancel()
        reconnectWorkItem = nil
        queuedCommands.removeAll()
        let old = connection
        connection = nil
        old?.cancel()
        stateValue = .failed("Needs the Mac's pairing code")
        if let waiter = syncWaiter { syncWaiter = nil; waiter.resume(throwing: RemoteSyncError.disconnected) }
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
                        self.heardFromMac(over: conn)
                        let envelope = try RemoteFraming.decode(RemoteEnvelope<ServerMessage>.self, from: frame)
                        self.handle(envelope.payload)
                    }
                } catch {
                    conn.cancel()
                    return
                }
            }

            if isComplete || error != nil {
                // Hung up without a word, twice: it's the pairing code, not the network.
                if !self.heardOnThisConnection, !self.heardFromTarget {
                    self.refusals += 1
                    if self.refusals >= 2 { self.rejectPairing(); return }
                }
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
        switch message {
        case .syncManifest, .fileChunk:
            if let waiter = syncWaiter {
                syncWaiter = nil
                waiter.resume(returning: message)
            }
        default:
            break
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

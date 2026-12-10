import CryptoKit
import Foundation
import Network
import Security

public enum RemoteTLS {
    private static let salt = Data("encore-remote-v1".utf8)
    private static let identity = Data("encore-remote".utf8)

    /// Builds `NWParameters` for the Mac <-> iPhone channel.
    /// When `pairingCode` is set, enables TLS-PSK with an HKDF-SHA256 key derived from the code.
    public static func makeParameters(pairingCode: String?) -> NWParameters {
        guard let pairingCode, !pairingCode.isEmpty else {
            let params = NWParameters.tcp
            params.includePeerToPeer = true
            return params
        }

        let inputKey = SymmetricKey(data: Data(pairingCode.utf8))
        let derivedKey = HKDF<SHA256>.deriveKey(
            inputKeyMaterial: inputKey,
            salt: salt,
            info: identity,
            outputByteCount: 32
        )
        let keyBytes = derivedKey.withUnsafeBytes { Data($0) }

        let tlsOptions = NWProtocolTLS.Options()
        let secOptions = tlsOptions.securityProtocolOptions
        let pskData = keyBytes.withUnsafeBytes { DispatchData(bytes: $0) }
        let idData = identity.withUnsafeBytes { DispatchData(bytes: $0) }

        sec_protocol_options_add_pre_shared_key(
            secOptions,
            pskData as __DispatchData,
            idData as __DispatchData
        )
        sec_protocol_options_append_tls_ciphersuite(
            secOptions,
            tls_ciphersuite_t(rawValue: UInt16(TLS_PSK_WITH_AES_128_GCM_SHA256))!
        )

        let params = NWParameters(tls: tlsOptions, tcp: NWProtocolTCP.Options())
        params.includePeerToPeer = true
        return params
    }
}

public enum RemoteProtocolConstants {
    public static let protocolVersion = 1
    public static let serviceType = "_encore._tcp"
    public static let maxFrameSize = 4 * 1024 * 1024
    public static let syncChunkSize = 512 * 1024
}

/// Metadata for one file in a `.encore` package during Mac -> iPhone file sync.
public struct SyncFile: Codable, Sendable, Equatable {
    public var path: String
    public var size: Int64
    public var sha256: String

    public init(path: String, size: Int64, sha256: String) {
        self.path = path
        self.size = size
        self.sha256 = sha256
    }
}

public enum RemoteSyncError: Error, LocalizedError, Sendable {
    case noSyncSource
    case disconnected
    case checksumMismatch(path: String)
    case invalidPath(String)
    case unexpectedResponse

    public var errorDescription: String? {
        switch self {
        case .noSyncSource: "The Mac has no party selected to sync."
        case .disconnected: "Connection lost during file sync."
        case .checksumMismatch(let path): "Checksum mismatch for synced file \(path)."
        case .invalidPath(let path): "Invalid sync file path: \(path)."
        case .unexpectedResponse: "Unexpected response from Mac during file sync."
        }
    }
}

/// Versioned envelope for every JSON message sent over the Mac <-> iPhone channel.
public struct RemoteEnvelope<Payload: Codable & Sendable & Equatable>: Codable, Sendable, Equatable {
    public var version: Int
    public var payload: Payload

    public init(version: Int = RemoteProtocolConstants.protocolVersion, payload: Payload) {
        self.version = version
        self.payload = payload
    }
}

/// Messages sent from the Mac (source of truth) to connected iPhone remotes.
public enum ServerMessage: Codable, Sendable, Equatable {
    case state(
        nowTrackID: String?,
        nextTrackID: String?,
        position: Double,
        bpm: Double,
        bar: Int,
        isPlaying: Bool,
        volume: Double,
        sentAt: Date
    )
    case transitionUpcoming(transitionID: String, bar: Int, totalBars: Int)
    case transitionStarted(transitionID: String, bar: Int, totalBars: Int)
    case transitionBar(transitionID: String, bar: Int, totalBars: Int)
    case transitionFinished(transitionID: String, bar: Int, totalBars: Int)
    case momentUpcoming(momentID: String, name: String, startsIn: Double)
    case momentStarted(momentID: String, name: String)
    case momentFinished(momentID: String, name: String)
    case mic(MicState)
    case skipPlan(SkipPlan)
    case skipStarted(targetTrackID: String)
    case skipFinished(targetTrackID: String)
    case manifestChanged(partyName: String)
    /// The open party's manifest (JSON, no audio), so a remote can show songs, queue and sets without a copy.
    case partyManifest(partyName: String, json: Data)
    case pong(t0: Double, t1: Double, t2: Double)
    case pairingResult(accepted: Bool, reason: String?)
    case syncManifest(partyName: String, files: [SyncFile])
    case fileChunk(path: String, offset: Int64, data: Data, isLast: Bool)
    /// Which set is playing and what is about to change (sets, format v2). Sent whenever it changes.
    case setState(SetState)
    /// The event's sets in running order. Sent when a phone connects and when the manifest changes.
    case setPlan([SetSummary])
}

/// Commands sent from an iPhone remote to the Mac.
public enum ClientCommand: Codable, Sendable, Equatable {
    case hello(deviceName: String, pairingCode: String?)
    case play
    case pause
    case mic(on: Bool)
    case skip(to: String, timing: SkipTiming)
    case cancelSkip
    case setVolume(Double)
    /// Jump within the playing song to a position in its audio file (seconds).
    case seek(Double)
    /// Back to the start of the song, or to the previous song in its first seconds.
    case previous
    /// Change the style of the transition into the next song (before it starts).
    case changeTransition(Technique)
    case ping(t0: Double)
    case requestSync(partyName: String?, haveFiles: [String: Int64])
    case requestChunk(path: String, offset: Int64, length: Int)
    /// Move the night to another set (a host action, like the Mic button). While a set-end hold waits,
    /// going to the held set starts it.
    case goToSet(id: String, timing: SkipTiming)
    /// Cancels a pending or scheduled set change.
    case cancelSetChange
}

/// Where the night is among the event's sets (Mac -> iPhone). Countdowns are whole seconds so the state
/// only changes about once a second.
public struct SetState: Codable, Sendable, Equatable {
    public var currentSetID: String?
    /// A set change is queued (the transition hasn't started yet).
    public var pendingSetID: String?
    public var pendingStartsIn: Double?
    /// A set-end hold is waiting for the host to start this set.
    public var holdingForSetID: String?
    /// A timed (`at_time`) set is about to start by itself.
    public var scheduledSetID: String?
    public var scheduledIn: Double?

    public init(currentSetID: String? = nil, pendingSetID: String? = nil, pendingStartsIn: Double? = nil,
                holdingForSetID: String? = nil, scheduledSetID: String? = nil, scheduledIn: Double? = nil) {
        self.currentSetID = currentSetID
        self.pendingSetID = pendingSetID
        self.pendingStartsIn = pendingStartsIn
        self.holdingForSetID = holdingForSetID
        self.scheduledSetID = scheduledSetID
        self.scheduledIn = scheduledIn
    }

    /// The engine's set state, rounded up to whole seconds. Used by the Mac to broadcast it and by the
    /// iPhone when it plays the mix itself.
    @MainActor
    public init(engine: PlaybackEngine) {
        let pending = engine.pendingSetID
        let scheduled = engine.scheduledSetChange
        self.init(currentSetID: engine.currentSetID,
                  pendingSetID: pending,
                  pendingStartsIn: pending == nil ? nil : engine.secondsUntilSkip.map { $0.rounded(.up) },
                  holdingForSetID: engine.holdingForSetID,
                  scheduledSetID: scheduled?.setID,
                  scheduledIn: scheduled.map { max(0, $0.fireDate.timeIntervalSinceNow.rounded(.up)) })
    }
}

/// One set in the event's plan, as the iPhone shows it (Mac -> iPhone).
public struct SetSummary: Codable, Sendable, Equatable, Identifiable {
    public var id: String
    public var name: String
    /// `MixSet.Kind` raw value ("background", "dance", "group_dance"…).
    public var kind: String
    /// "When you tap", "At 8:15 PM", "After Dinner".
    public var startDescription: String
    public var levelDB: Double

    public init(id: String, name: String, kind: String, startDescription: String, levelDB: Double) {
        self.id = id
        self.name = name
        self.kind = kind
        self.startDescription = startDescription
        self.levelDB = levelDB
    }

    public init(set: MixSet, previous: MixSet?) {
        self.init(id: set.id, name: set.name, kind: set.kind.rawValue,
                  startDescription: set.startDescription(previous: previous), levelDB: set.levelDB)
    }

    /// "Background", "Group Dance"…
    public var kindName: String { MixSet.Kind(rawValue: kind)?.displayName ?? kind.capitalized }

    /// The manifest's sets in running order.
    public static func plan(for manifest: Manifest) -> [SetSummary] {
        manifest.orderedSets.map { SetSummary(set: $0, previous: manifest.previousSet(before: $0.id)) }
    }
}

public enum RemoteFramingError: Error, LocalizedError, Sendable {
    case frameTooLarge(Int)
    case invalidFrameLength

    public var errorDescription: String? {
        switch self {
        case .frameTooLarge(let size):
            "Remote frame size \(size) exceeds maximum allowed (\(RemoteProtocolConstants.maxFrameSize) bytes)."
        case .invalidFrameLength:
            "Remote frame header has an invalid length."
        }
    }
}

/// Length-prefixed JSON framing (4-byte big-endian UInt32 length + UTF-8 JSON payload).
public enum RemoteFraming {
    public static func makeEncoder() -> JSONEncoder {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        return encoder
    }

    public static func makeDecoder() -> JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }

    public static func encode<T: Encodable>(_ value: T) throws -> Data {
        let payload = try makeEncoder().encode(value)
        guard payload.count <= RemoteProtocolConstants.maxFrameSize else {
            throw RemoteFramingError.frameTooLarge(payload.count)
        }
        var length = UInt32(payload.count).bigEndian
        var frame = Data(capacity: 4 + payload.count)
        withUnsafeBytes(of: &length) { frame.append(contentsOf: $0) }
        frame.append(payload)
        return frame
    }

    public static func decode<T: Decodable>(_ type: T.Type, from payload: Data) throws -> T {
        try makeDecoder().decode(type, from: payload)
    }

    /// Incremental streaming decoder for 4-byte big-endian length-prefixed frames.
    public struct FrameDecoder: Sendable {
        private var buffer = Data()

        public init() {}

        public mutating func append(_ chunk: Data) throws -> [Data] {
            buffer.append(chunk)
            var frames: [Data] = []

            while buffer.count >= 4 {
                let b0 = UInt32(buffer[buffer.startIndex])
                let b1 = UInt32(buffer[buffer.startIndex + 1])
                let b2 = UInt32(buffer[buffer.startIndex + 2])
                let b3 = UInt32(buffer[buffer.startIndex + 3])
                let length = Int((b0 << 24) | (b1 << 16) | (b2 << 8) | b3)

                guard length > 0 else {
                    throw RemoteFramingError.invalidFrameLength
                }
                guard length <= RemoteProtocolConstants.maxFrameSize else {
                    throw RemoteFramingError.frameTooLarge(length)
                }
                guard buffer.count >= 4 + length else {
                    break
                }

                let payloadStart = buffer.startIndex + 4
                let payloadEnd = payloadStart + length
                frames.append(Data(buffer[payloadStart..<payloadEnd]))
                buffer.removeSubrange(buffer.startIndex..<payloadEnd)
            }

            return frames
        }
    }
}

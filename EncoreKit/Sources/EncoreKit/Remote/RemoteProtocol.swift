import Foundation

public enum RemoteProtocolConstants {
    public static let protocolVersion = 1
    public static let serviceType = "_encore._tcp"
    public static let maxFrameSize = 4 * 1024 * 1024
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
    case pong(t0: Double, t1: Double, t2: Double)
    case pairingResult(accepted: Bool, reason: String?)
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
    case ping(t0: Double)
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

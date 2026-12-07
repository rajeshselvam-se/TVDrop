import Foundation

/// Packet types defined in AOSP `adb/pairing_connection/pairing.proto` (`PairingPacket::Type`).
public enum ADBPairingPacketType: UInt8, Sendable, Equatable {
    case spake2Msg = 0
    case peerInfo = 1
}

/// PeerInfo types defined in AOSP `pairing_connection.h`.
public enum ADBPeerInfoType: UInt8, Sendable, Equatable {
    case rsaPubKey = 0
    case deviceGUID = 1
}

/// 6-byte packed header for ADB wireless pairing (`PairingPacketHeader` in AOSP `pairing_connection.cpp`).
/// Layout: `version (1B)` + `type (1B)` + `payloadSize (4B big-endian)`.
public struct ADBPairingPacketHeader: Equatable, Sendable {
    public static let size = 6
    public static let currentVersion: UInt8 = 1
    public static let maxPeerInfoSize = 8192
    public static let maxPayloadSize = maxPeerInfoSize * 2

    public let version: UInt8
    public let type: ADBPairingPacketType
    public let payloadSize: UInt32

    public init(version: UInt8 = Self.currentVersion, type: ADBPairingPacketType, payloadSize: UInt32) {
        self.version = version
        self.type = type
        self.payloadSize = payloadSize
    }

    public func encode() throws -> Data {
        guard payloadSize <= UInt32(Self.maxPayloadSize) else {
            throw ADBError.malformedPacket("Pairing payload size \(payloadSize) exceeds kMaxPayloadSize.")
        }
        var data = Data(capacity: Self.size)
        data.append(version)
        data.append(type.rawValue)
        var beSize = payloadSize.bigEndian
        withUnsafeBytes(of: &beSize) { data.append(contentsOf: $0) }
        return data
    }

    public static func decode(from data: Data) throws -> ADBPairingPacketHeader {
        guard data.count == Self.size else {
            throw ADBError.malformedPacket("Expected \(Self.size)-byte pairing header, got \(data.count).")
        }
        let version = data[data.startIndex]
        guard version == Self.currentVersion else {
            throw ADBError.malformedPacket("Unsupported pairing packet version: \(version).")
        }
        guard let type = ADBPairingPacketType(rawValue: data[data.startIndex + 1]) else {
            throw ADBError.malformedPacket("Unknown pairing packet type: \(data[data.startIndex + 1]).")
        }
        let rawSize = data[data.startIndex + 2 ..< data.startIndex + 6]
            .withUnsafeBytes { $0.loadUnaligned(as: UInt32.self) }
            .bigEndian

        guard rawSize <= UInt32(Self.maxPayloadSize) else {
            throw ADBError.malformedPacket("Pairing payload size \(rawSize) exceeds kMaxPayloadSize.")
        }

        return ADBPairingPacketHeader(version: version, type: type, payloadSize: rawSize)
    }
}

/// Fixed 8192-byte `PeerInfo` structure exchanged after SPAKE2 key agreement.
public struct ADBPeerInfo: Equatable, Sendable {
    public static let totalSize = ADBPairingPacketHeader.maxPeerInfoSize // 8192 bytes
    public static let maxDataSize = totalSize - 1 // 8191 bytes

    public let type: ADBPeerInfoType
    public let payload: Data

    public init(type: ADBPeerInfoType, payload: Data) throws {
        guard payload.count <= Self.maxDataSize else {
            throw ADBError.malformedPacket("PeerInfo payload exceeds \(Self.maxDataSize) bytes.")
        }
        self.type = type
        self.payload = payload
    }

    /// Encodes `PeerInfo` into exactly 8192 zero-padded bytes.
    public func encode() -> Data {
        var buffer = Data(count: Self.totalSize)
        buffer[0] = type.rawValue
        buffer.replaceSubrange(1 ..< (1 + payload.count), with: payload)
        return buffer
    }

    /// Decodes an 8192-byte `PeerInfo` buffer.
    public static func decode(from data: Data) throws -> ADBPeerInfo {
        guard data.count == Self.totalSize else {
            throw ADBError.malformedPacket("Expected \(Self.totalSize)-byte PeerInfo, got \(data.count).")
        }
        guard let type = ADBPeerInfoType(rawValue: data[data.startIndex]) else {
            throw ADBError.malformedPacket("Unknown PeerInfo type: \(data[data.startIndex]).")
        }
        let body = Data(data.dropFirst())
        return try ADBPeerInfo(type: type, payload: body)
    }
}

import Foundation

/// ADB binary protocol command identifiers (little-endian ASCII 4-byte codes per AOSP `adb.h`).
public enum ADBCommand: UInt32, Sendable, Equatable {
    case cnxn = 0x4E584E43 // "CNXN"
    case auth = 0x48545541 // "AUTH"
    case open = 0x4E45504F // "OPEN"
    case okay = 0x59414B4F // "OKAY"
    case clse = 0x45534C43 // "CLSE"
    case wrte = 0x45545257 // "WRTE"

    public var magic: UInt32 {
        rawValue ^ 0xFFFF_FFFF
    }

    public var displayName: String {
        switch self {
        case .cnxn: return "CNXN"
        case .auth: return "AUTH"
        case .open: return "OPEN"
        case .okay: return "OKAY"
        case .clse: return "CLSE"
        case .wrte: return "WRTE"
        }
    }
}

/// Constants defined by AOSP `adb.h` for modern ADB protocol negotiation.
public enum ADBProtocolConstants {
    public static let headerSize = 24
    public static let version: UInt32 = 0x0100_0001
    public static let maxPayload: UInt32 = 1024 * 1024 // 1 MiB
    public static let defaultHostBanner = "host::\0"
}

/// Represents a single ADB wire message (`amessage` 24-byte header + optional payload).
public struct ADBMessage: Equatable, Sendable {
    public let command: ADBCommand
    public let arg0: UInt32
    public let arg1: UInt32
    public let data: Data

    public init(command: ADBCommand, arg0: UInt32, arg1: UInt32, data: Data = Data()) {
        self.command = command
        self.arg0 = arg0
        self.arg1 = arg1
        self.data = data
    }

    /// Computes the ADB payload checksum (unsigned 32-bit sum of payload bytes per AOSP).
    public static func checksum(for data: Data) -> UInt32 {
        data.reduce(0) { $0 &+ UInt32($1) }
    }

    /// Encodes the message into a 24-byte little-endian header followed by `data`.
    public func encode() throws -> Data {
        guard data.count <= Int(ADBProtocolConstants.maxPayload) else {
            throw ADBError.malformedPacket("Payload exceeds maxPayload (\(data.count) bytes).")
        }

        var buffer = Data(capacity: ADBProtocolConstants.headerSize + data.count)
        buffer.appendLittleEndian(command.rawValue)
        buffer.appendLittleEndian(arg0)
        buffer.appendLittleEndian(arg1)
        buffer.appendLittleEndian(UInt32(data.count))
        buffer.appendLittleEndian(Self.checksum(for: data))
        buffer.appendLittleEndian(command.magic)
        buffer.append(data)
        return buffer
    }

    /// Decodes a 24-byte ADB header and returns the header fields + expected payload length.
    public static func decodeHeader(from headerData: Data) throws -> (command: ADBCommand, arg0: UInt32, arg1: UInt32, dataLength: Int, dataCRC: UInt32) {
        guard headerData.count == ADBProtocolConstants.headerSize else {
            throw ADBError.malformedPacket("Expected \(ADBProtocolConstants.headerSize)-byte header, got \(headerData.count).")
        }

        let rawCommand = headerData.readLittleEndianUInt32(at: 0)
        let arg0 = headerData.readLittleEndianUInt32(at: 4)
        let arg1 = headerData.readLittleEndianUInt32(at: 8)
        let dataLength = headerData.readLittleEndianUInt32(at: 12)
        let dataCRC = headerData.readLittleEndianUInt32(at: 16)
        let magic = headerData.readLittleEndianUInt32(at: 20)

        guard let command = ADBCommand(rawValue: rawCommand) else {
            throw ADBError.malformedPacket(String(format: "Unknown ADB command 0x%08X.", rawCommand))
        }
        guard magic == command.magic else {
            throw ADBError.malformedPacket("Header magic mismatch for \(command.displayName).")
        }
        guard dataLength <= ADBProtocolConstants.maxPayload else {
            throw ADBError.malformedPacket("Declared payload length \(dataLength) exceeds maxPayload.")
        }

        return (command, arg0, arg1, Int(dataLength), dataCRC)
    }

    // MARK: - Convenience Builders

    public static func connect(banner: String = ADBProtocolConstants.defaultHostBanner) -> ADBMessage {
        let payload = Data(banner.utf8)
        return ADBMessage(
            command: .cnxn,
            arg0: ADBProtocolConstants.version,
            arg1: ADBProtocolConstants.maxPayload,
            data: payload
        )
    }

    public static func open(localID: UInt32, service: String) -> ADBMessage {
        var payload = Data(service.utf8)
        if payload.last != 0 {
            payload.append(0)
        }
        return ADBMessage(command: .open, arg0: localID, arg1: 0, data: payload)
    }

    public static func okay(localID: UInt32, remoteID: UInt32) -> ADBMessage {
        ADBMessage(command: .okay, arg0: localID, arg1: remoteID)
    }

    public static func close(localID: UInt32, remoteID: UInt32) -> ADBMessage {
        ADBMessage(command: .clse, arg0: localID, arg1: remoteID)
    }
}

private extension Data {
    mutating func appendLittleEndian(_ value: UInt32) {
        var le = value.littleEndian
        Swift.withUnsafeBytes(of: &le) { append(contentsOf: $0) }
    }

    func readLittleEndianUInt32(at offset: Int) -> UInt32 {
        let slice = self[startIndex + offset ..< startIndex + offset + 4]
        return slice.withUnsafeBytes { $0.loadUnaligned(as: UInt32.self) }.littleEndian
    }
}

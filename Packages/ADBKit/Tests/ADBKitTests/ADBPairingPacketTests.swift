import XCTest
@testable import ADBKit

final class ADBPairingPacketTests: XCTestCase {
    func testPairingPacketHeaderRoundTrip() throws {
        let header = ADBPairingPacketHeader(type: .spake2Msg, payloadSize: 33)
        let encoded = try header.encode()

        XCTAssertEqual(encoded.count, 6)
        XCTAssertEqual(encoded[0], 1) // kCurrentKeyHeaderVersion
        XCTAssertEqual(encoded[1], 0) // SPAKE2_MSG
        // Big-endian UInt32(33) -> 00 00 00 21
        XCTAssertEqual([UInt8](encoded[2..<6]), [0x00, 0x00, 0x00, 0x21])

        let decoded = try ADBPairingPacketHeader.decode(from: encoded)
        XCTAssertEqual(decoded, header)
    }

    func testPairingPacketHeaderRejectsOversizedPayload() {
        let oversized = ADBPairingPacketHeader(
            type: .peerInfo,
            payloadSize: UInt32(ADBPairingPacketHeader.maxPayloadSize + 1)
        )
        XCTAssertThrowsError(try oversized.encode())
    }

    func testPeerInfoFixed8192ByteLayout() throws {
        let pubKey = Data("QAAA... test@tvdrop\0".utf8)
        let peerInfo = try ADBPeerInfo(type: .rsaPubKey, payload: pubKey)
        let encoded = peerInfo.encode()

        XCTAssertEqual(encoded.count, 8192)
        XCTAssertEqual(encoded[0], ADBPeerInfoType.rsaPubKey.rawValue)

        let decoded = try ADBPeerInfo.decode(from: encoded)
        XCTAssertEqual(decoded.type, .rsaPubKey)
        XCTAssertTrue(decoded.payload.starts(with: pubKey))
    }

    func testPairingInputValidation() throws {
        XCTAssertEqual(try ADBPairingClient.validateInputs(ipAddress: "192.168.1.50", port: 37123, pairingCode: "123456"), 37123)
        XCTAssertEqual(try ADBPairingClient.validateInputs(ipAddress: "fe80::1", port: 37123, pairingCode: "000000"), 37123)

        XCTAssertThrowsError(try ADBPairingClient.validateInputs(ipAddress: "not-an-ip", port: 37123, pairingCode: "123456"))
        XCTAssertThrowsError(try ADBPairingClient.validateInputs(ipAddress: "192.168.1.50", port: 70000, pairingCode: "123456"))
        XCTAssertThrowsError(try ADBPairingClient.validateInputs(ipAddress: "192.168.1.50", port: 37123, pairingCode: "12ab56"))
    }
}

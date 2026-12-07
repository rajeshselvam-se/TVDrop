import XCTest
@testable import ADBKit

final class ADBMessageTests: XCTestCase {
    func testConnectMessageEncodingAndHeaderDecoding() throws {
        let message = ADBMessage.connect(banner: "host::\0")
        let encoded = try message.encode()

        XCTAssertEqual(encoded.count, 24 + 7)
        let header = try ADBMessage.decodeHeader(from: Data(encoded.prefix(24)))
        XCTAssertEqual(header.command, .cnxn)
        XCTAssertEqual(header.arg0, ADBProtocolConstants.version)
        XCTAssertEqual(header.arg1, ADBProtocolConstants.maxPayload)
        XCTAssertEqual(header.dataLength, 7)
        XCTAssertEqual(header.dataCRC, ADBMessage.checksum(for: Data("host::\0".utf8)))
    }

    func testOpenAndOkayMessages() throws {
        let open = ADBMessage.open(localID: 42, service: "shell:getprop ro.build.version.release")
        let encoded = try open.encode()
        let header = try ADBMessage.decodeHeader(from: Data(encoded.prefix(24)))

        XCTAssertEqual(header.command, .open)
        XCTAssertEqual(header.arg0, 42)
        XCTAssertEqual(header.arg1, 0)
        XCTAssertEqual(encoded.last, 0) // Null-terminated service string
    }

    func testDecodeRejectsCorruptMagic() throws {
        var encoded = try ADBMessage.okay(localID: 1, remoteID: 2).encode()
        encoded[20] ^= 0xFF // Corrupt magic byte

        XCTAssertThrowsError(try ADBMessage.decodeHeader(from: encoded)) { error in
            XCTAssertTrue(error is ADBError)
        }
    }

    func testDecodeRejectsTruncatedHeader() {
        XCTAssertThrowsError(try ADBMessage.decodeHeader(from: Data([0x01, 0x02, 0x03])))
    }
}

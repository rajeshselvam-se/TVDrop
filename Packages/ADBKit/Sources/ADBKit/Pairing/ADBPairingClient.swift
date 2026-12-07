import Foundation
import Network

/// Abstracted TLS 1.3 pairing transport capable of exporting RFC 5705 keying material (`"adb-label\0"`).
///
/// Note: Apple's `NWProtocolTLS` does not expose `SSL_export_keying_material`, which AOSP
/// `pairing_connection.cpp` requires to bind SPAKE2 to the TLS session. In production, this
/// transport is backed by BoringSSL `SSL*` running over `NWConnection` TCP.
public protocol ADBPairingTransport: Sendable {
    func connect(host: String, port: UInt16, timeout: TimeInterval) async throws
    func exportKeyingMaterial(label: String, length: Int) throws -> Data
    func send(_ data: Data) async throws
    func receive(exactLength: Int) async throws -> Data
    func disconnect() async
}

/// Implements the AOSP Wireless Debugging pairing state machine (`_adb-tls-pairing._tcp`).
public actor ADBPairingClient {
    private let cryptoProvider: ADBCryptoProvider
    private let transport: ADBPairingTransport?

    public init(
        cryptoProvider: ADBCryptoProvider = UnconfiguredADBCryptoProvider(),
        transport: ADBPairingTransport? = nil
    ) {
        self.cryptoProvider = cryptoProvider
        self.transport = transport
    }

    /// Validates user-entered pairing parameters without logging sensitive codes.
    public static func validateInputs(ipAddress: String, port: Int, pairingCode: String) throws -> UInt16 {
        let trimmedIP = ipAddress.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedIP.isEmpty, IPv4Address(trimmedIP) != nil || IPv6Address(trimmedIP) != nil else {
            throw ADBError.invalidIPAddress(ipAddress)
        }
        guard (1...65535).contains(port) else {
            throw ADBError.invalidPort(port)
        }
        let digitsOnly = pairingCode.trimmingCharacters(in: .whitespacesAndNewlines)
        guard digitsOnly.count == 6, digitsOnly.allSatisfy(\.isNumber) else {
            throw ADBError.invalidPairingCode
        }
        return UInt16(port)
    }

    /// Executes the full AOSP SPAKE2 + PeerInfo pairing exchange with the Android TV.
    public func pair(
        ipAddress: String,
        port: Int,
        pairingCode: String,
        timeout: TimeInterval = 15
    ) async throws -> ADBHostIdentity {
        let validPort = try Self.validateInputs(ipAddress: ipAddress, port: port, pairingCode: pairingCode)
        let hostIdentity = try cryptoProvider.loadOrCreateHostIdentity(label: "TVDrop")

        guard let transport else {
            throw ADBError.cryptoProviderNotConfigured(
                "No BoringSSL-backed ADBPairingTransport configured for TLS keying material export."
            )
        }

        try await transport.connect(host: ipAddress.trimmingCharacters(in: .whitespacesAndNewlines), port: validPort, timeout: timeout)
        defer {
            Task { await transport.disconnect() }
        }

        // AOSP `pairing_connection.cpp`: export 64 bytes with label "adb-label\0".
        let keyingMaterial = try transport.exportKeyingMaterial(label: "adb-label\0", length: 64)
        let spake2 = try cryptoProvider.makeSPAKE2Session(
            pairingCode: pairingCode,
            exportedTLSKeyingMaterial: keyingMaterial
        )

        // Step 1: Exchange SPAKE2_MSG frames.
        let ourSpakeMsg = try spake2.generateMessage()
        let outSpakeHeader = try ADBPairingPacketHeader(type: .spake2Msg, payloadSize: UInt32(ourSpakeMsg.count)).encode()
        try await transport.send(outSpakeHeader + ourSpakeMsg)

        let peerSpakeHeaderData = try await transport.receive(exactLength: ADBPairingPacketHeader.size)
        let peerSpakeHeader = try ADBPairingPacketHeader.decode(from: peerSpakeHeaderData)
        guard peerSpakeHeader.type == .spake2Msg else {
            throw ADBError.pairingRejected("Expected SPAKE2_MSG packet from TV.")
        }
        let peerSpakePayload = try await transport.receive(exactLength: Int(peerSpakeHeader.payloadSize))
        try spake2.processPeerMessage(peerSpakePayload)

        // Step 2: Exchange encrypted PEER_INFO frames carrying our Android RSAPublicKey.
        let ourPeerInfo = try ADBPeerInfo(type: .rsaPubKey, payload: hostIdentity.adbPublicKey).encode()
        let encryptedPeerInfo = try spake2.encrypt(ourPeerInfo)
        let outPeerHeader = try ADBPairingPacketHeader(type: .peerInfo, payloadSize: UInt32(encryptedPeerInfo.count)).encode()
        try await transport.send(outPeerHeader + encryptedPeerInfo)

        let peerInfoHeaderData = try await transport.receive(exactLength: ADBPairingPacketHeader.size)
        let peerInfoHeader = try ADBPairingPacketHeader.decode(from: peerInfoHeaderData)
        guard peerInfoHeader.type == .peerInfo else {
            throw ADBError.pairingRejected("Expected PEER_INFO packet from TV.")
        }
        let encryptedTVPeerInfo = try await transport.receive(exactLength: Int(peerInfoHeader.payloadSize))
        let decryptedTVPeerInfo = try spake2.decrypt(encryptedTVPeerInfo)
        _ = try ADBPeerInfo.decode(from: decryptedTVPeerInfo)

        return hostIdentity
    }
}

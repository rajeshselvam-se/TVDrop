import Foundation
import Security

/// Represents the host's persisted ADB identity (X.509 certificate + Keychain private key + Android RSAPublicKey payload).
public struct ADBHostIdentity: @unchecked Sendable {
    public let secIdentity: SecIdentity
    public let adbPublicKey: Data

    public init(secIdentity: SecIdentity, adbPublicKey: Data) {
        self.secIdentity = secIdentity
        self.adbPublicKey = adbPublicKey
    }
}

/// Session state for AOSP SPAKE2 + AES-128-GCM pairing handshake.
public protocol ADBSPAKE2Session: Sendable {
    /// Generates the local `SPAKE2_MSG` payload to send to the TV.
    func generateMessage() throws -> Data
    /// Processes the TV's `SPAKE2_MSG` payload and derives the AES-128-GCM session key.
    func processPeerMessage(_ peerMessage: Data) throws
    /// Encrypts `PeerInfo` using the derived AES-128-GCM key (nonce + ciphertext + tag).
    func encrypt(_ plaintext: Data) throws -> Data
    /// Decrypts the TV's encrypted `PeerInfo` payload.
    func decrypt(_ ciphertext: Data) throws -> Data
}

/// Cryptographic backend abstraction for ADBKit.
///
/// Apple's `CryptoKit` does not natively expose SPAKE2 over NIST P-256 or programmatic
/// X.509 self-signed certificate creation from RSA-2048 keys. Link a BoringSSL XCFramework
/// in Xcode to provide the production `ADBCryptoProvider` implementation.
public protocol ADBCryptoProvider: Sendable {
    /// Loads the existing host identity from Keychain or generates a new RSA-2048 key + self-signed X.509 certificate.
    func loadOrCreateHostIdentity(label: String) throws -> ADBHostIdentity

    /// Creates a SPAKE2-P256 context initialized with `pairingCode` + 64-byte TLS keying material
    /// exported via `SSL_export_keying_material("adb-label\0", 64)`.
    func makeSPAKE2Session(pairingCode: String, exportedTLSKeyingMaterial: Data) throws -> ADBSPAKE2Session
}

/// Default fail-closed crypto provider used until BoringSSL is linked in the Xcode macOS build.
public struct UnconfiguredADBCryptoProvider: ADBCryptoProvider {
    public init() {}

    public func loadOrCreateHostIdentity(label: String) throws -> ADBHostIdentity {
        throw ADBError.cryptoProviderNotConfigured(
            "Link BoringSSL XCFramework and provide BoringSSLCryptoProvider to generate RSA-2048/X.509 host identities."
        )
    }

    public func makeSPAKE2Session(pairingCode: String, exportedTLSKeyingMaterial: Data) throws -> ADBSPAKE2Session {
        throw ADBError.cryptoProviderNotConfigured(
            "Link BoringSSL XCFramework and provide BoringSSLCryptoProvider for SPAKE2-P256 pairing."
        )
    }
}

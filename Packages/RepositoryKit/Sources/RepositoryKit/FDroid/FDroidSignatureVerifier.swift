import Foundation
import CryptoKit

/// Verifies `entry.jar` PKCS#7/JAR v1 signatures against a pinned repository certificate SHA-256 fingerprint,
/// and extracts `entry.json` from the verified archive.
///
/// Apple's `Security` framework does not provide a built-in Java JAR / CMS PKCS#7 JAR verifier.
/// Link OpenSSL/BoringSSL PKCS7 + `ZIPFoundation` on macOS to provide the production verifier.
public protocol FDroidEntryJarVerifier: Sendable {
    func verifyAndExtractEntryJSON(jarData: Data, pinnedCertificateSHA256: String) throws -> Data
}

/// Fail-closed default verifier until JAR PKCS#7 verification is linked in the macOS Xcode build.
public struct UnconfiguredFDroidJarVerifier: FDroidEntryJarVerifier {
    public init() {}

    public func verifyAndExtractEntryJSON(jarData: Data, pinnedCertificateSHA256: String) throws -> Data {
        throw RepositoryError.signatureVerifierNotConfigured(
            "Link ZIPFoundation + OpenSSL/BoringSSL PKCS7 verifier to validate entry.jar signatures."
        )
    }
}

/// Performs cryptographic SHA-256 and size verification for `index-v2.json` against a verified `FDroidEntry`.
public enum FDroidSignatureVerifier {
    /// Official F-Droid repository signing certificate SHA-256 fingerprint (uppercase hex, no colons).
    /// Source: https://f-droid.org/docs/Release_Channels_and_Signing_Keys/
    public static let officialFDroidCertSHA256 = "43238D512C1E5EB2D6569F4A3AFBF5523418B82E0A3ED1552770ABB9A9C9CCAB"

    /// Verifies that `indexData` matches the expected byte size and SHA-256 digest declared in `entry.json`.
    public static func verifyIndex(data: Data, against entry: FDroidEntry) throws {
        let actualSize = Int64(data.count)
        guard actualSize == entry.index.size else {
            throw RepositoryError.fileSizeMismatch(expected: entry.index.size, actual: actualSize)
        }

        let digest = SHA256.hash(data: data)
        let actualHex = digest.map { String(format: "%02x", $0) }.joined()
        let expectedHex = entry.index.sha256.lowercased()

        guard actualHex == expectedHex else {
            throw RepositoryError.checksumMismatch(expected: expectedHex, actual: actualHex)
        }
    }
}

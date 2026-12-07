import Foundation
import Security

/// Manages ADB host private keys and certificates securely in the iOS Keychain.
/// Private keys are never stored in plain text or UserDefaults.
public struct ADBKeychainIdentityStore: Sendable {
    public let serviceTag: String

    public init(serviceTag: String = "com.tvdrop.adb.hostidentity") {
        self.serviceTag = serviceTag
    }

    /// Retrieves an existing `SecIdentity` stored under `serviceTag`, if present.
    public func loadIdentity() throws -> SecIdentity? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassIdentity,
            kSecAttrLabel as String: serviceTag,
            kSecReturnRef as String: true
        ]

        var item: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &item)
        if status == errSecItemNotFound {
            return nil
        }
        guard status == errSecSuccess, let identity = item else {
            throw ADBError.connectionFailed("Keychain identity lookup failed (OSStatus \(status)).")
        }
        // CoreFoundation toll-free bridging to SecIdentity after errSecSuccess.
        return (identity as! SecIdentity)
    }

    /// Removes the stored ADB host identity and associated key/certificate items from the Keychain.
    public func deleteIdentity() throws {
        let query: [String: Any] = [
            kSecClass as String: kSecClassIdentity,
            kSecAttrLabel as String: serviceTag
        ]
        let status = SecItemDelete(query as CFDictionary)
        guard status == errSecSuccess || status == errSecItemNotFound else {
            throw ADBError.connectionFailed("Keychain identity deletion failed (OSStatus \(status)).")
        }
    }
}

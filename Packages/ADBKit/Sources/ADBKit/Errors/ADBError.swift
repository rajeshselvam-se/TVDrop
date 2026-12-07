import Foundation

/// Structured errors for ADBKit protocol, pairing, authentication, and transport layers.
public enum ADBError: Error, LocalizedError, Equatable, Sendable {
    case invalidIPAddress(String)
    case invalidPort(Int)
    case invalidPairingCode
    case connectionFailed(String)
    case connectionTimedOut
    case tlsHandshakeFailed(String)
    case tlsKeyingMaterialUnavailable
    case cryptoProviderNotConfigured(String)
    case pairingRejected(String)
    case malformedPacket(String)
    case unexpectedCommand(expected: String, actual: String)
    case authenticationRejected
    case streamClosed
    case notConnected
    case cancelled

    public var errorDescription: String? {
        switch self {
        case .invalidIPAddress(let ip):
            return "Invalid IP address: \(ip)"
        case .invalidPort(let port):
            return "Invalid port number: \(port). Expected 1–65535."
        case .invalidPairingCode:
            return "Pairing code must be a 6-digit numeric code."
        case .connectionFailed(let reason):
            return "Connection failed: \(reason)"
        case .connectionTimedOut:
            return "The connection to the Android TV timed out."
        case .tlsHandshakeFailed(let reason):
            return "TLS handshake failed: \(reason)"
        case .tlsKeyingMaterialUnavailable:
            return "Could not export TLS keying material for SPAKE2."
        case .cryptoProviderNotConfigured(let detail):
            return "Crypto provider required: \(detail)"
        case .pairingRejected(let reason):
            return "Pairing failed: \(reason)"
        case .malformedPacket(let reason):
            return "Received malformed ADB packet: \(reason)"
        case .unexpectedCommand(let expected, let actual):
            return "Unexpected ADB command: expected \(expected), got \(actual)."
        case .authenticationRejected:
            return "The TV rejected this device's ADB credentials. Re-pair and try again."
        case .streamClosed:
            return "The ADB stream was closed by the TV."
        case .notConnected:
            return "Not connected to an Android TV."
        case .cancelled:
            return "Operation was cancelled."
        }
    }
}

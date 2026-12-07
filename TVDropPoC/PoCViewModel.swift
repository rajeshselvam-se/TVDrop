import Foundation
import Observation
import ADBKit

@MainActor
@Observable
final class PoCViewModel {
    var ipAddress: String = ""
    var pairingPortText: String = ""
    var pairingCode: String = ""
    var connectionPortText: String = ""

    var statusMessage: String = "Ready. Enter your Android TV's Wireless Debugging details."
    var serviceOutput: String = ""
    var isBusy: Bool = false
    var isConnected: Bool = false

    private let pairingClient: ADBPairingClient
    private let connectionClient = ADBConnectionClient()
    private let identityStore = ADBKeychainIdentityStore()

    init(
        cryptoProvider: ADBCryptoProvider = UnconfiguredADBCryptoProvider(),
        pairingTransport: ADBPairingTransport? = nil
    ) {
        self.pairingClient = ADBPairingClient(
            cryptoProvider: cryptoProvider,
            transport: pairingTransport
        )
    }

    func pair() async {
        guard !isBusy else { return }
        guard let port = Int(pairingPortText.trimmingCharacters(in: .whitespaces)) else {
            statusMessage = "Enter a valid numeric pairing port."
            return
        }

        isBusy = true
        statusMessage = "Pairing with \(ipAddress):\(port)..."
        defer {
            isBusy = false
            // Never retain the temporary pairing code in memory after pairing attempt.
            pairingCode = ""
        }

        do {
            _ = try await pairingClient.pair(ipAddress: ipAddress, port: port, pairingCode: pairingCode)
            statusMessage = "Paired successfully. Now enter the separate ADB connection port."
        } catch {
            statusMessage = error.localizedDescription
        }
    }

    func connectAndQueryAndroidVersion() async {
        guard !isBusy else { return }
        guard let port = Int(connectionPortText.trimmingCharacters(in: .whitespaces)) else {
            statusMessage = "Enter a valid numeric connection port."
            return
        }

        isBusy = true
        statusMessage = "Connecting to \(ipAddress):\(port)..."
        serviceOutput = ""
        defer { isBusy = false }

        do {
            guard let identity = try identityStore.loadIdentity() else {
                statusMessage = "No saved ADB identity found in Keychain. Pair with the TV first."
                return
            }

            try await connectionClient.connect(ipAddress: ipAddress, port: port, identity: identity)
            isConnected = true
            let banner = await connectionClient.deviceBanner ?? "Android TV"
            statusMessage = "Connected (\(banner)). Querying Android version..."

            let version = try await connectionClient.runServiceRequest("shell:getprop ro.build.version.release")
            serviceOutput = "Android version: \(version.trimmingCharacters(in: .whitespacesAndNewlines))"
            statusMessage = "ADB service request succeeded."
        } catch {
            isConnected = false
            statusMessage = error.localizedDescription
        }
    }

    func disconnect() async {
        await connectionClient.disconnect()
        isConnected = false
        statusMessage = "Disconnected."
    }
}

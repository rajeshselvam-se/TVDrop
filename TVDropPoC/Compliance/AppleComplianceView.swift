import SwiftUI

/// Displays Apple compliance disclosures, user responsibility notices, privacy summary,
/// and open-source license attributions (BoringSSL, ZIPFoundation).
struct AppleComplianceView: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                Section("User Responsibility & Security Notice") {
                    Text("TVDrop transfers and installs Android application packages (APKs) that you explicitly select onto your own Android TV over your local Wi-Fi network.")
                    Text("TVDrop does not host, mirror, or endorse third-party APKs, and cannot guarantee that an APK from an external source is safe. Only install applications from sources you trust and are authorized to use.")
                }

                Section("Privacy") {
                    Text("TVDrop does not require an account, does not collect personal data, does not include third-party tracking SDKs, and never uploads your files or TV credentials to external servers.")
                    Text("ADB host keys are stored locally in the iOS Keychain. Temporary pairing codes are never saved or logged.")
                }

                Section("Open-Source Attributions") {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("BoringSSL")
                            .font(.headline)
                        Text("Used for SPAKE2-P256 wireless pairing, TLS keying material export, and X.509 certificate handling. Licensed under OpenSSL, SSLeay, and ISC licenses.")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                    .padding(.vertical, 4)

                    VStack(alignment: .leading, spacing: 6) {
                        Text("ZIPFoundation")
                            .font(.headline)
                        Text("Used for streaming APK archive inspection without loading entire packages into memory. Licensed under the MIT License.")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                    .padding(.vertical, 4)
                }
            }
            .navigationTitle("About & Legal")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }
}

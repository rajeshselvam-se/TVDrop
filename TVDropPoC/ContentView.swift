import SwiftUI

struct ContentView: View {
    @State private var viewModel = PoCViewModel()
    @State private var showingLegal = false

    var body: some View {
        NavigationStack {
            Form {
                Section("Android TV Address") {
                    TextField("TV IP Address (e.g. 192.168.1.50)", text: $viewModel.ipAddress)
                        .keyboardType(.decimalPad)
                        .autocorrectionDisabled()
                }

                Section("Step 1: Wireless Pairing") {
                    TextField("Pairing Port", text: $viewModel.pairingPortText)
                        .keyboardType(.numberPad)
                    SecureField("6-Digit Pairing Code", text: $viewModel.pairingCode)
                        .keyboardType(.numberPad)

                    Button("Pair with TV") {
                        Task { await viewModel.pair() }
                    }
                    .disabled(viewModel.isBusy)
                }

                Section("Step 2: Authenticated Connection") {
                    TextField("Connection Port (separate from pairing port)", text: $viewModel.connectionPortText)
                        .keyboardType(.numberPad)

                    Button("Connect & Query Android Version") {
                        Task { await viewModel.connectAndQueryAndroidVersion() }
                    }
                    .disabled(viewModel.isBusy)

                    if viewModel.isConnected {
                        Button("Disconnect", role: .destructive) {
                            Task { await viewModel.disconnect() }
                        }
                    }
                }

                Section("Status & Output") {
                    Text(viewModel.statusMessage)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)

                    if !viewModel.serviceOutput.isEmpty {
                        Text(viewModel.serviceOutput)
                            .font(.system(.body, design: .monospaced))
                    }
                }
            }
            .navigationTitle("TVDrop ADB PoC")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        showingLegal = true
                    } label: {
                        Image(systemName: "info.circle")
                    }
                    .accessibilityLabel("About and Legal Information")
                }
            }
            .sheet(isPresented: $showingLegal) {
                AppleComplianceView()
            }
        }
    }
}

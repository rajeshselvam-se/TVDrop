# Phase 1 — macOS / Xcode Setup & Hardware Verification Guide

This scaffold was created on Windows, where Swift/Xcode cannot compile or run iOS targets. Follow these steps on your **Mac** to compile, run unit tests, and execute the Phase 1 real-hardware ADB proof of concept.

---

## 1. Run `ADBKit` Protocol Unit Tests on macOS

```bash
cd Packages/ADBKit
swift test
```

Expected: All tests in `ADBMessageTests` and `ADBPairingPacketTests` compile and pass on macOS 14+ with Xcode 15+.

---

## 2. Create the `TVDropPoC` Xcode Project

1. Open **Xcode** → **File → New → Project…** → **iOS App** (`TVDropPoC`, SwiftUI, Swift, iOS 17.0+).
2. Add the local Swift Package `Packages/ADBKit` to the `TVDropPoC` target (**Project Settings → Package Dependencies → Add Local…**).
3. Replace the generated app files with the scaffolded files in `TVDropPoC/`:
   - `TVDropPoCApp.swift`
   - `ContentView.swift`
   - `PoCViewModel.swift`
   - `Info.plist` (ensures `NSLocalNetworkUsageDescription` and `NSBonjourServices` are configured).

---

## 3. Link `BoringSSL` for SPAKE2 Pairing & Key Generation

`ADBKit` defines clean protocol boundaries (`ADBCryptoProvider`, `ADBPairingTransport`) and intentionally fails closed (`UnconfiguredADBCryptoProvider`) rather than faking cryptography.

To complete live pairing on a real Android TV 13+ device:
1. Add a BoringSSL XCFramework (or SwiftPM BoringSSL wrapper) to your Xcode project.
2. Implement `BoringSSLCryptoProvider: ADBCryptoProvider`:
   - `loadOrCreateHostIdentity`: Generate RSA-2048 key pair + self-signed X.509 certificate, persist in Keychain (`ADBKeychainIdentityStore`), and encode the Android `RSAPublicKey` struct + base64 string for `PeerInfo`.
   - `makeSPAKE2Session`: Initialize BoringSSL `SPAKE2_CTX` (`spake2_role_alice`, `adb pair client` / `adb pair server`) using `Data(pairingCode.utf8) + exportedTLSKeyingMaterial`, then derive the `AES-128-GCM` key via HKDF (`"adb pairing_auth aes-128-gcm key"`).
3. Implement `BoringSSLPairingTransport: ADBPairingTransport` using BoringSSL `SSL*` over `NWConnection` TCP so `exportKeyingMaterial(label: "adb-label\0", length: 64)` (`SSL_export_keying_material`) succeeds.
4. Pass those implementations into `PoCViewModel(cryptoProvider:pairingTransport:)` in `ContentView.swift`.

---

## 4. Real Hardware Test Checklist (Android TV 13+)

1. Connect iPhone and Android TV to the same Wi-Fi network.
2. On Android TV: **Settings → System → About → Build** (tap 7 times) → **Developer options → Wireless debugging → On**.
3. Select **Pair device with pairing code** on the TV.
4. In `TVDropPoC` on your iPhone:
   - Enter TV IP, **Pairing Port**, and **6-digit Pairing Code** → tap **Pair with TV**.
   - Enter the separate **Connection Port** shown on the TV's Wireless Debugging screen → tap **Connect & Query Android Version**.
   - Verify `Android version: 13` (or 14+) appears, then tap **Disconnect**.
5. Record the TV manufacturer, model, Android version, and any OEM quirks before proceeding to **Phase 2**.

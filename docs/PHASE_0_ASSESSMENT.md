# TVDrop — Phase 0: Project Assessment & Architecture Proposal

**Date:** 2026-12-07  
**Status:** Phase 0 Complete — **Blocked on macOS/Xcode Environment for Phase 1+**

---

## 1. Development Environment & Toolchain Audit

| Check | Observed Result | Impact |
| :--- | :--- | :--- |
| **Workspace** | `C:\Dev\TVDrop` (empty) | Clean greenfield repository |
| **Operating System** | Windows 11 (`Microsoft Windows NT 10.0.22631.0`) | Cannot run Xcode or iOS Simulator |
| **Swift Toolchain** | Not installed (`swift` not found) | Cannot compile Swift packages or iOS targets |
| **Xcode / iOS SDK** | Not installed (`xcodebuild` not found) | **Hard blocker** for Phase 1+ builds & signing |
| **ADB CLI** | Not installed (`adb` not found) | Unavailable for local protocol cross-checking |
| **Git** | `git version 2.56.1.windows.1` | Available for source control |

> [!CAUTION]
> **Immediate Blocker:** TVDrop is a native iOS application using `SwiftUI`, `Network.framework`, `CryptoKit`, `Security`, and `SwiftData`. Per project rules (*"Compile after every major implementation phase"* and *"Testing must be performed on real Android TV hardware"*), **Phase 1 cannot be compiled, run, or hardware-verified on this Windows machine.** Development from Phase 1 onward requires a **macOS machine with Xcode** (and an iPhone + Android TV 13+ on the same Wi-Fi network).

---

## 2. Architecture Proposal

### 2.1 Target Platform & Module Boundaries
- **Minimum Deployment Target:** **iOS 17.0** (provides `@Observable`, `SwiftData`, modern `SwiftUI` navigation, `Network.framework` TLS 1.3, `CryptoKit` P-256/SHA-256/AES-GCM, and `UniformTypeIdentifiers`).
- **Targets:**
  1. `TVDrop` (iOS App — SwiftUI Presentation, Application Coordinators, Persistence)
  2. `TVDropShareExtension` (iOS Share Extension — receives `.apk` files and `http`/`https` URLs via App Group container)
  3. `ADBKit` (Local Swift Package — zero SwiftUI dependency; protocol, pairing, TLS transport, sync, package installer)
  4. `APKKit` (Local Swift Package — ZIP streaming, AXML binary manifest parser, signing block/cert reader, SHA-256, compatibility analyzer)

### 2.2 Layered Architecture

```text
Presentation Layer (SwiftUI Views + @Observable ViewModels)
       │
       ▼
Application Layer (AppCoordinator, ConnectionWorkflow, InstallWorkflow)
       │
       ├──► Core Layer (TVDevice, APKFile, InstallationRecord, TVDropError, OSLog)
       │
       ├──► ADBKit (Protocol, SPAKE2 Pairing, X.509 Auth, NWConnection TLS 1.3, Sync, Installer)
       │
       ├──► APKKit (ZIPFoundation, AXMLParser, SigningInspector, CompatibilityAnalyzer, URLDownloader)
       │
       └──► Security & Persistence (KeychainStore, URLValidator, SwiftData Models)
```

### 2.3 Planned Folder Structure
Matches Section 5.3 of the specification:
- `TVDrop/App/` (`TVDropApp.swift`, `AppCoordinator.swift`, `AppConfiguration.swift`)
- `TVDrop/Core/` (`Models/`, `Errors/`, `Utilities/`, `Logging/`)
- `TVDrop/Features/` (`Home/`, `Devices/`, `Pairing/`, `Install/`, `APKInspection/`, `InstallationProgress/`, `History/`, `Settings/`)
- `TVDrop/Services/` (`DeviceDiscovery/`, `DeviceConnection/`, `APKImport/`, `APKDownload/`, `APKInspection/`, `Installation/`, `Persistence/`)
- `TVDrop/Security/` (`Keychain/`, `CertificateValidation/`, `URLValidation/`)
- `Packages/ADBKit/` (`Protocol/`, `Pairing/`, `Authentication/`, `Transport/`, `Services/`, `Sync/`, `PackageInstaller/`, `DeviceInformation/`, `Tests/`)
- `Packages/APKKit/` (`Validation/`, `AXML/`, `Signing/`, `Compatibility/`, `Tests/`)

---

## 3. AOSP ADB Wireless Debugging Protocol Summary

Based on AOSP (`platform/packages/modules/adb`) wireless debugging architecture (Android 11+, targeting Android TV 13+):

1. **Discovery (Bonjour / mDNS):**
   - `_adb-tls-pairing._tcp`: Advertised only while "Pair device with pairing code" is open; carries ephemeral pairing port.
   - `_adb-tls-connect._tcp`: Advertised when Wireless Debugging is enabled; carries ephemeral connection port.
   - Manual IP + port fallback is mandatory for routers with multicast/AP isolation.
2. **Pairing (`adb pair`):**
   - Client connects via TLS 1.3 to the pairing port.
   - Both sides run **SPAKE2** over **NIST P-256** (`adb pair client` / `adb pair server` role strings) using the 6-digit pairing code as the password.
   - Shared secret derives an `AES-128-GCM` key via HKDF (`"adb pairing_auth aes-128-gcm key"`).
   - Peers exchange encrypted `PairingPacket` frames containing `PeerInfo` (client RSA-2048 public key / X.509 certificate). TV stores the host's public key in its trust store.
3. **Authenticated Connection (`adb connect`):**
   - Client connects via **mutual TLS 1.3** (`NWConnection` + `NWProtocolTLS`) to the `_adb-tls-connect._tcp` port, presenting the host X.509 certificate backed by the Keychain-stored RSA-2048 private key.
   - ADB multiplexer framing: 24-byte header (`command`, `arg0`, `arg1`, `data_length`, `data_crc32`, `magic`) supporting `CNXN`, `AUTH`, `OPEN`, `OKAY`, `WRTE`, `CLSE`.
4. **APK Transfer & Installation:**
   - Stream APK in ≤64 KB chunks over `sync:` (`SEND`, `DATA`, `DONE`, `OKAY`/`FAIL`) to `/data/local/tmp/tvdrop_<uuid>.apk` (or stream via `abb_exec:package\0install\0-S\0<size>`).
   - Execute `shell:pm install -r /data/local/tmp/tvdrop_<uuid>.apk`, parse `Success` / `Failure [INSTALL_FAILED_*]`, and remove the temporary file.

---

## 4. Open-Source Reference & Dependency Audit

### 4.1 Open-Source ADB References (Protocol Study Only)
| Project | Language / Stack | License | Relevance & Notes |
| :--- | :--- | :--- | :--- |
| `h33h/iadb-ios` | Swift (iOS) | MIT | Native iOS Wireless Debugging client; useful reference for TLS/pairing flow. |
| `lionlggnd/ADBClient-iOS` | Swift + C + BoringSSL | Open Source | Uses C wrapper over BoringSSL for SPAKE2, RSA, and TLS 1.3. |
| `Zaphkiel-Ivanovna/adb-studio` | Swift / SwiftUI (macOS) | Open Source | Reference for `Network.framework` mDNS discovery + MVVM structure. |
| AOSP `adb` (`pairing_auth`) | C++ | Apache 2.0 | Authoritative specification for `PairingPacket`, `PeerInfo`, and SPAKE2 roles. |

### 4.2 Proposed Dependencies
| Dependency | Purpose | License | iOS Compatibility |
| :--- | :--- | :--- | :--- |
| **Apple `Network.framework`** | `NWBrowser` (mDNS), `NWConnection` (TCP/TLS 1.3) | System SDK | Native (iOS 12+) |
| **Apple `CryptoKit` & `Security`** | SHA-256, AES-GCM, Keychain RSA key storage | System SDK | Native (iOS 13+) |
| **Apple `SwiftData`** | Local persistence for devices & history | System SDK | Native (iOS 17+) |
| **BoringSSL** (XCFramework) *or* **Pure-Swift SPAKE2-P256** | SPAKE2 over P-256 + X.509 cert generation (not in `CryptoKit`) | OpenSSL / SSLeay / ISC (BoringSSL) | Compatible; requires attribution notice in app |
| **`ZIPFoundation`** (SPM) | Streaming APK (ZIP) inspection without full RAM load | MIT | Native Swift (iOS 12+) |
| **Custom Swift AXML Parser** | Decode binary `AndroidManifest.xml` (`0x00080003`) | First-party | Pure Swift, unit-testable |

*Recommendation:* For **Phase 1**, use a minimal `BoringSSL` XCFramework (or C bridge) for SPAKE2-P256 + X.509 cert generation to guarantee exact parity with AOSP `adbd`, while keeping `Network.framework` for socket/TLS transport.

---

## 5. Apple App Store & iOS Platform Requirements

1. **Local Network & Bonjour (`Info.plist`):**
   - `NSLocalNetworkUsageDescription`: Required prompt explaining TV discovery on Wi-Fi.
   - `NSBonjourServices`: Declare `_adb-tls-pairing._tcp` and `_adb-tls-connect._tcp`.
   - Using `NWBrowser` with explicitly declared Bonjour services avoids needing the restricted `com.apple.developer.networking.multicast` entitlement.
2. **File Access & Sharing:**
   - Document Picker via `UIDocumentPickerViewController` / `.fileImporter` with `UTType` for `.apk` (`com.android.package-archive` / fallback `public.data` with ZIP+manifest validation).
   - Share Extension (`TVDropShareExtension`) with App Group container for passing shared APKs/URLs to the main app.
3. **App Store Review Risks:**
   - **Guideline 2.5.2 (Executable Code):** Applies to downloading/running code on iOS itself; TVDrop transfers files to an external Android TV, which is technically compliant, but reviewers may misread "install apps" as iOS sideloading.
   - **Guideline 5.2 (Intellectual Property / Piracy):** Apps associated with sideloading third-party TV APKs face heightened scrutiny.
   - **Mitigation:** No built-in APK catalog/store, clear developer-utility framing, explicit trust confirmation modal before every install, privacy policy, and detailed App Review notes + hardware demo video. App Store approval cannot be guaranteed prior to review.

---

## 6. Risk Register

| ID | Risk | Severity | Mitigation |
| :--- | :--- | :--- | :--- |
| **R1** | No macOS / Xcode in current Windows environment | **Critical** | Provision macOS + Xcode build environment before starting Phase 1. |
| **R2** | SPAKE2 / mTLS mismatch with AOSP `adbd` | **High** | Build Phase 1 minimal CLI/iOS PoC first using BoringSSL SPAKE2 parity; test on real Android TV 13+. |
| **R3** | Android TV OEMs hiding Wireless Debugging or restricting `pm install` | **Medium** | Target Android TV 13+ with Wireless Debugging; document OEM quirks in hardware matrix; surface clear errors. |
| **R4** | Router AP isolation / multicast filtering blocking Bonjour | **Medium** | Provide manual IP + port entry as a first-class workflow alongside mDNS discovery. |
| **R5** | Malformed/split APKs (`.apks`/`.xapk`) or memory spikes on large APKs | **Medium** | Stream ZIP entries via `ZIPFoundation`; stream `sync:` in ≤64 KB chunks; reject split bundles clearly in MVP. |
| **R6** | App Store rejection under IP / sideloading concerns | **High** | Strict utility positioning, zero APK hosting, explicit user confirmation, TestFlight validation first. |

---

## 7. Implementation Sequence (Phases 1–8)

1. **Phase 1 — ADB Proof of Concept:** Minimal Swift/iOS test app on macOS/Xcode: manual IP + pairing port + 6-digit code → SPAKE2 pairing → Keychain X.509 identity → mTLS 1.3 connection to connection port → `shell:getprop ro.build.version.release` → disconnect.
2. **Phase 2 — APK Transfer & Install Proof:** Select local APK → validate ZIP + binary `AndroidManifest.xml` → SHA-256 → `sync:` chunked upload → `pm install` + output parsing → cleanup.
3. **Phase 3 — Full Application Foundation:** SwiftUI 4-tab navigation (Home, Install, Devices, History) + Settings + Pairing & Inspection views wired to real services.
4. **Phase 4 — Discovery & Connection Management:** `NWBrowser` mDNS (`_adb-tls-pairing._tcp`, `_adb-tls-connect._tcp`), saved devices in `SwiftData`, Keychain identity management, reconnect/forget.
5. **Phase 5 — APK Handling:** Files picker, Share Extension, HTTP/HTTPS downloader (SSRF/private-IP guard, redirect validation, size limit, cancellation), AXML metadata + compatibility analyzer, confirmation modal.
6. **Phase 6 — Installation Experience:** Stage-based state machine, retry logic, error mapping, local installation history.
7. **Phase 7 — Quality Assurance:** Unit tests, protocol tests, real Android TV hardware matrix, network interruption & security audit.
8. **Phase 8 — Release Preparation:** App icon, launch screen, privacy policy, App Review notes, TestFlight build.

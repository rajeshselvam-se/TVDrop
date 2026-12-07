# Apple & App Store Compliance Checklist for TVDrop

> [!NOTE]
> Satisfying Apple's technical manifest, entitlement, and guideline requirements is necessary for submission, **but App Store approval is never guaranteed**—especially for utilities that transfer third-party Android APKs. Always include a hardware demo video and clear App Review notes.

---

## 1. Technical & Manifest Compliance (Configured in `TVDropPoC/`)

| Requirement | Status | File / Implementation |
| :--- | :--- | :--- |
| **Privacy Manifest** (`NSPrivacyTracking = false`, no collected data, declared Required Reason APIs `C617.1`, `DDA9.1`, `CA92.1`) | **Configured** | `TVDropPoC/PrivacyInfo.xcprivacy` |
| **Local Network Usage Description** (`NSLocalNetworkUsageDescription`) | **Configured** | `TVDropPoC/Info.plist` |
| **Bonjour Service Types** (`_adb-tls-pairing._tcp`, `_adb-tls-connect._tcp`) | **Configured** | `TVDropPoC/Info.plist` |
| **APK Document Type & UTType** (`com.android.package-archive`, `.apk`) | **Configured** | `TVDropPoC/Info.plist` |
| **Avoid Restricted Multicast Entitlement** | **Compliant by Design** | Uses `NWBrowser` + declared `NSBonjourServices` instead of raw UDP multicast sockets. |
| **App Transport Security (ATS)** | **Compliant by Design** | `NSAllowsArbitraryLoads` is NOT enabled; repository APIs enforce HTTPS. |
| **Keychain & Secret Hygiene** | **Configured** | `ADBKeychainIdentityStore` stores RSA identity in iOS Keychain; `PoCViewModel` clears `pairingCode` immediately after use. |
| **In-App Legal & Open-Source Attributions** | **Configured** | `TVDropPoC/Compliance/AppleComplianceView.swift` (BoringSSL, ZIPFoundation, privacy & safety disclaimers). |

---

## 2. App Store Connect & Xcode Submission Requirements (To Complete on Mac)

1. **Privacy Manifest Membership:**
   - Ensure `TVDropPoC/PrivacyInfo.xcprivacy` is added to the **TVDrop** app target's **Copy Bundle Resources** build phase in Xcode (and in any Share Extension target if created later).
2. **Export Compliance (Encryption):**
   - If TVDrop links **BoringSSL** (non-OS cryptographic implementation for SPAKE2/TLS), answer **Yes** to *"Does your app use encryption?"* in App Store Connect, claim the **standard/exempt encryption** category if applicable (authentication + TLS), and file any required annual self-classification report if you distribute outside exempt categories. Do **not** blindly set `ITSAppUsesNonExemptEncryption = NO` without verifying BoringSSL export classification.
3. **Privacy Policy URL & Support URL:**
   - Required by App Store Connect (Guideline 5.1.1). State clearly that TVDrop collects zero personal data, runs no analytics, and communicates only with the user's local Android TV and user-selected repositories.
4. **App Store Review Guidelines Positioning:**
   - **Guideline 2.5.2 (Executable Code):** Emphasize in Review Notes that TVDrop **never** downloads or executes code on iOS; it is a local-network file transfer and ADB developer utility for user-owned Android TVs.
   - **Guideline 5.2 (Intellectual Property):** TVDrop must **never** host, mirror, or promote copyrighted/pirated media apps. Keep the explicit user confirmation modal before every APK install and clearly attribute `F-Droid` / `IzzyOnDroid` / `GitHub Releases`.
   - **Guideline 2.1 (App Completeness):** Because App Reviewers cannot easily pair with an Android TV in Apple's review lab without instructions, attach a **short unedited screen + TV hardware video** showing Wireless Debugging pairing and installation on a real Android TV.
5. **Share Extension (When Added in Phase 5):**
   - Configure an **App Group** (`group.com.tvdrop.shared`) in both the main app and Share Extension entitlements to pass shared `.apk` files or URLs safely.
   - Add `PrivacyInfo.xcprivacy` to the Share Extension target as well.

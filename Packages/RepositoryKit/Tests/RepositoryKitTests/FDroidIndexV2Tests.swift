import XCTest
import CryptoKit
@testable import RepositoryKit

final class FDroidIndexV2Tests: XCTestCase {
    private struct StubHTTPClient: RepositoryHTTPClient {
        let responses: [URL: Data]
        func fetchData(from url: URL) async throws -> Data {
            guard let data = responses[url] else {
                throw RepositoryError.httpError(statusCode: 404, url: url.absoluteString)
            }
            return data
        }
    }

    private struct StubJarVerifier: FDroidEntryJarVerifier {
        let entryJSON: Data
        func verifyAndExtractEntryJSON(jarData: Data, pinnedCertificateSHA256: String) throws -> Data {
            entryJSON
        }
    }

    private func sha256Hex(_ data: Data) -> String {
        SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }

    func testIndexVerificationPassesAndDetectsTampering() throws {
        let indexBytes = Data("{\"packages\":{}}".utf8)
        let entry = FDroidEntry(
            timestamp: 1_700_000_000_000,
            version: 20000,
            index: FDroidEntryFile(
                name: "/index-v2.json",
                sha256: sha256Hex(indexBytes),
                size: Int64(indexBytes.count),
                numPackages: 0
            )
        )

        XCTAssertNoThrow(try FDroidSignatureVerifier.verifyIndex(data: indexBytes, against: entry))

        let tampered = Data("{\"packages\":{ }}".utf8)
        XCTAssertThrowsError(try FDroidSignatureVerifier.verifyIndex(data: tampered, against: entry)) { error in
            guard case RepositoryError.fileSizeMismatch = error else {
                XCTFail("Expected fileSizeMismatch, got \(error)")
                return
            }
        }

        let sameSizeTampered = Data("{\"packages\":[]}".utf8)
        XCTAssertThrowsError(try FDroidSignatureVerifier.verifyIndex(data: sameSizeTampered, against: entry)) { error in
            guard case RepositoryError.checksumMismatch = error else {
                XCTFail("Expected checksumMismatch, got \(error)")
                return
            }
        }
    }

    func testFetchAndNormalizeFDroidIndexV2() async throws {
        let indexJSON = Data("""
        {
          "repo": { "name": { "en-US": "F-Droid" }, "timestamp": 1700000000000 },
          "packages": {
            "org.videolan.vlc": {
              "metadata": {
                "added": 1600000000000,
                "lastUpdated": 1700000000000,
                "categories": ["Multimedia"],
                "license": "GPL-2.0-or-later",
                "webSite": "https://www.videolan.org/vlc/",
                "authorName": "VideoLAN",
                "name": { "en-US": "VLC" },
                "summary": { "en-US": "Media player" },
                "description": { "en-US": "Plays most multimedia files." },
                "icon": { "en-US": { "name": "/icons/vlc.png", "sha256": "abc", "size": 123 } }
              },
              "versions": {
                "13050400": {
                  "added": 1700000000000,
                  "file": {
                    "name": "/org.videolan.vlc_13050400.apk",
                    "sha256": "deadbeef",
                    "size": 45000000
                  },
                  "manifest": {
                    "versionName": "3.5.4",
                    "versionCode": 13050400,
                    "usesSdk": { "minSdkVersion": 21, "targetSdkVersion": 34 },
                    "signer": { "sha256": ["cafebabe"] },
                    "nativecode": ["arm64-v8a", "armeabi-v7a"],
                    "features": [{ "name": "android.software.leanback" }]
                  }
                }
              }
            }
          }
        }
        """.utf8)

        let entry = FDroidEntry(
            timestamp: 1_700_000_000_000,
            version: 20000,
            index: FDroidEntryFile(
                name: "/index-v2.json",
                sha256: sha256Hex(indexJSON),
                size: Int64(indexJSON.count),
                numPackages: 1
            )
        )
        let entryData = try JSONEncoder().encode(entry)

        let baseURL = URL(string: "https://f-droid.org/repo")!
        let httpClient = StubHTTPClient(responses: [
            baseURL.appendingPathComponent("entry.jar"): Data([0x50, 0x4B, 0x03, 0x04]),
            baseURL.appendingPathComponent("index-v2.json"): indexJSON
        ])

        let tempCacheDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("FDroidTests-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempCacheDir) }

        let provider = FDroidRepositoryProvider(
            baseRepoURL: baseURL,
            httpClient: httpClient,
            jarVerifier: StubJarVerifier(entryJSON: entryData),
            cache: FDroidCacheStore(directoryURL: tempCacheDir)
        )

        let apps = try await provider.fetchApplications(forceRefresh: true)
        XCTAssertEqual(apps.count, 1)

        let vlc = try XCTUnwrap(apps.first)
        XCTAssertEqual(vlc.packageName, "org.videolan.vlc")
        XCTAssertEqual(vlc.applicationName, "VLC")
        XCTAssertEqual(vlc.sourceRepository, .fdroid)
        XCTAssertEqual(vlc.androidTVSupport, .tvDeclared) // Never .tvVerified from metadata alone
        XCTAssertEqual(vlc.latestVersion?.versionName, "3.5.4")
        XCTAssertEqual(vlc.latestVersion?.versionCode, 13050400)
        XCTAssertEqual(vlc.latestVersion?.supportedABIs, ["arm64-v8a", "armeabi-v7a"])
        XCTAssertEqual(vlc.latestVersion?.signingCertificateFingerprint, "cafebabe")
        XCTAssertEqual(vlc.latestVersion?.sha256, "deadbeef")
        XCTAssertEqual(vlc.latestVersion?.minimumSDK, 21)
        XCTAssertEqual(vlc.latestVersion?.targetSDK, 34)
        XCTAssertEqual(vlc.latestVersion?.packageFormat, .apk)
    }

    func testFailClosedWhenJarVerifierNotConfigured() async {
        let baseURL = URL(string: "https://f-droid.org/repo")!
        let httpClient = StubHTTPClient(responses: [
            baseURL.appendingPathComponent("entry.jar"): Data([0x50, 0x4B, 0x03, 0x04])
        ])
        let tempCacheDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("FDroidFailClosed-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempCacheDir) }

        let provider = FDroidRepositoryProvider(
            baseRepoURL: baseURL,
            httpClient: httpClient,
            jarVerifier: UnconfiguredFDroidJarVerifier(),
            cache: FDroidCacheStore(directoryURL: tempCacheDir)
        )

        do {
            _ = try await provider.fetchApplications(forceRefresh: true)
            XCTFail("Expected signatureVerifierNotConfigured error")
        } catch let error as RepositoryError {
            guard case .signatureVerifierNotConfigured = error else {
                XCTFail("Unexpected error: \(error)")
                return
            }
        } catch {
            XCTFail("Unexpected error type: \(error)")
        }
    }
}

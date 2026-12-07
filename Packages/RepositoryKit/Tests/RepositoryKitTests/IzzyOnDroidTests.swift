import XCTest
import CryptoKit
@testable import RepositoryKit

final class IzzyOnDroidTests: XCTestCase {
    private struct StubHTTPClient: RepositoryHTTPClient {
        let responses: [URL: Data]
        func fetchData(from url: URL) async throws -> Data {
            guard let data = responses[url] else {
                throw RepositoryError.httpError(statusCode: 404, url: url.absoluteString)
            }
            return data
        }
    }

    private struct PinCheckingJarVerifier: FDroidEntryJarVerifier {
        let expectedPin: String
        let entryJSON: Data

        func verifyAndExtractEntryJSON(jarData: Data, pinnedCertificateSHA256: String) throws -> Data {
            guard pinnedCertificateSHA256 == expectedPin else {
                throw RepositoryError.signatureVerificationFailed("Pinned certificate mismatch")
            }
            return entryJSON
        }
    }

    func testIzzyOnDroidUsesPinnedFingerprintAndSourceAttribution() async throws {
        let indexJSON = Data("""
        {
          "repo": { "name": { "en-US": "IzzyOnDroid F-Droid Repo" }, "timestamp": 1700000000000 },
          "packages": {
            "com.example.tvapp": {
              "metadata": {
                "lastUpdated": 1700000000000,
                "categories": ["Video"],
                "license": "MIT",
                "authorName": "Example Dev",
                "name": { "en-US": "Example TV" },
                "summary": { "en-US": "Sample app" }
              },
              "versions": {
                "100": {
                  "added": 1700000000000,
                  "file": {
                    "name": "/com.example.tvapp_100.apk",
                    "sha256": "0123456789abcdef",
                    "size": 1234567
                  },
                  "manifest": {
                    "versionName": "1.0.0",
                    "versionCode": 100,
                    "usesSdk": { "minSdkVersion": 24, "targetSdkVersion": 34 },
                    "signer": { "sha256": ["devsingerfp"] },
                    "nativecode": ["arm64-v8a"]
                  }
                }
              }
            }
          }
        }
        """.utf8)

        let digest = SHA256.hash(data: indexJSON).map { String(format: "%02x", $0) }.joined()
        let entry = FDroidEntry(
            timestamp: 1_700_000_000_000,
            version: 20000,
            index: FDroidEntryFile(name: "/index-v2.json", sha256: digest, size: Int64(indexJSON.count), numPackages: 1)
        )
        let entryData = try JSONEncoder().encode(entry)

        let baseURL = IzzyOnDroidRepositoryProvider.defaultRepoURL
        let httpClient = StubHTTPClient(responses: [
            baseURL.appendingPathComponent("entry.jar"): Data([0x50, 0x4B, 0x03, 0x04]),
            baseURL.appendingPathComponent("index-v2.json"): indexJSON
        ])

        let tempCacheDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("IzzyTests-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempCacheDir) }

        let provider = IzzyOnDroidRepositoryProvider(
            httpClient: httpClient,
            jarVerifier: PinCheckingJarVerifier(
                expectedPin: IzzyOnDroidRepositoryProvider.officialCertSHA256,
                entryJSON: entryData
            ),
            cache: FDroidCacheStore(directoryURL: tempCacheDir)
        )

        let apps = try await provider.fetchApplications(forceRefresh: true)
        XCTAssertEqual(apps.count, 1)

        let app = try XCTUnwrap(apps.first)
        XCTAssertEqual(app.sourceRepository, .izzyOnDroid)
        XCTAssertEqual(app.sourceApplicationURL?.absoluteString, "https://apt.izzysoft.de/fdroid/index/apk/com.example.tvapp")
        XCTAssertEqual(app.androidTVSupport, .mayWork)
        XCTAssertEqual(app.latestVersion?.downloadURL.absoluteString, "https://apt.izzysoft.de/fdroid/repo/com.example.tvapp_100.apk")
    }
}

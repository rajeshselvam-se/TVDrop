import Foundation

/// IzzyOnDroid repository adapter using the F-Droid-compatible `entry.jar` + `index-v2.json` pipeline.
///
/// Trust model note: Unlike F-Droid Official (which builds from source and signs with F-Droid's key),
/// IzzyOnDroid distributes upstream developer-signed APKs. Index authenticity is verified against
/// IzzyOnDroid's pinned repository signing key (`3BF0D6AB...937A`).
public final class IzzyOnDroidRepositoryProvider: RepositoryProvider {
    public static let defaultRepoURL = URL(string: "https://apt.izzysoft.de/fdroid/repo")!
    public static let officialCertSHA256 = "3BF0D6ABFEAE2F401707B6D966BE743BF0EEE49C2561B9BA39073711F628937A"
    public static let trustModelDescription =
        "IzzyOnDroid distributes pre-built, developer-signed APKs verified against IzzyOnDroid's repository index signature."

    public let source: RepositorySource = .izzyOnDroid
    public let displayName: String = "IzzyOnDroid"

    private let underlyingProvider: FDroidRepositoryProvider

    public init(
        baseRepoURL: URL = IzzyOnDroidRepositoryProvider.defaultRepoURL,
        pinnedCertificateSHA256: String = IzzyOnDroidRepositoryProvider.officialCertSHA256,
        httpClient: RepositoryHTTPClient = URLSessionRepositoryHTTPClient(),
        jarVerifier: FDroidEntryJarVerifier = UnconfiguredFDroidJarVerifier(),
        cache: FDroidCacheStore? = nil
    ) {
        let resolvedCache: FDroidCacheStore
        if let cache {
            resolvedCache = cache
        } else {
            let caches = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first!
            let izzyDir = caches.appendingPathComponent("RepositoryKit/izzyondroid", isDirectory: true)
            resolvedCache = FDroidCacheStore(directoryURL: izzyDir)
        }

        self.underlyingProvider = FDroidRepositoryProvider(
            source: .izzyOnDroid,
            displayName: "IzzyOnDroid",
            baseRepoURL: baseRepoURL,
            pinnedCertificateSHA256: pinnedCertificateSHA256,
            packagePageURLBuilder: { packageName in
                URL(string: "https://apt.izzysoft.de/fdroid/index/apk/\(packageName)")
            },
            httpClient: httpClient,
            jarVerifier: jarVerifier,
            cache: resolvedCache
        )
    }

    public func fetchApplications(forceRefresh: Bool = false) async throws -> [RepositoryApp] {
        try await underlyingProvider.fetchApplications(forceRefresh: forceRefresh)
    }

    public func lastVerifiedTimestamp() async -> Date? {
        await underlyingProvider.lastVerifiedTimestamp()
    }

    public func clearCache() async throws {
        try await underlyingProvider.clearCache()
    }
}

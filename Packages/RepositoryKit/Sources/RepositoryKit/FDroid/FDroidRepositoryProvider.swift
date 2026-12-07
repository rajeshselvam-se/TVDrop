import Foundation

/// F-Droid-compatible repository adapter using `entry.jar` signature verification + `index-v2.json`.
public final class FDroidRepositoryProvider: RepositoryProvider {
    public let source: RepositorySource
    public let displayName: String

    private let baseRepoURL: URL
    private let pinnedCertificateSHA256: String
    private let packagePageURLBuilder: @Sendable (String) -> URL?
    private let httpClient: RepositoryHTTPClient
    private let jarVerifier: FDroidEntryJarVerifier
    private let cache: FDroidCacheStore

    public init(
        source: RepositorySource = .fdroid,
        displayName: String = "F-Droid Official",
        baseRepoURL: URL = URL(string: "https://f-droid.org/repo")!,
        pinnedCertificateSHA256: String = FDroidSignatureVerifier.officialFDroidCertSHA256,
        packagePageURLBuilder: @escaping @Sendable (String) -> URL? = { URL(string: "https://f-droid.org/packages/\($0)/") },
        httpClient: RepositoryHTTPClient = URLSessionRepositoryHTTPClient(),
        jarVerifier: FDroidEntryJarVerifier = UnconfiguredFDroidJarVerifier(),
        cache: FDroidCacheStore = FDroidCacheStore()
    ) {
        self.source = source
        self.displayName = displayName
        self.baseRepoURL = baseRepoURL
        self.pinnedCertificateSHA256 = pinnedCertificateSHA256
        self.packagePageURLBuilder = packagePageURLBuilder
        self.httpClient = httpClient
        self.jarVerifier = jarVerifier
        self.cache = cache
    }

    public func lastVerifiedTimestamp() async -> Date? {
        await cache.lastVerifiedDate()
    }

    public func clearCache() async throws {
        try await cache.clear()
    }

    public func fetchApplications(forceRefresh: Bool = false) async throws -> [RepositoryApp] {
        let indexData: Data

        if !forceRefresh, let cached = await cache.loadCachedIndexIfFresh() {
            indexData = cached.indexData
        } else {
            // 1. Download and cryptographically verify `entry.jar` against the pinned F-Droid signing key.
            let entryJarURL = baseRepoURL.appendingPathComponent("entry.jar")
            let entryJarData = try await httpClient.fetchData(from: entryJarURL)
            let entryJSONData = try jarVerifier.verifyAndExtractEntryJSON(
                jarData: entryJarData,
                pinnedCertificateSHA256: pinnedCertificateSHA256
            )

            let entry: FDroidEntry
            do {
                entry = try JSONDecoder().decode(FDroidEntry.self, from: entryJSONData)
            } catch {
                throw RepositoryError.malformedIndex("Failed to decode entry.json: \(error.localizedDescription)")
            }

            // 2. Download `index-v2.json` (path specified in verified `entry.json`).
            let relativeIndexPath = entry.index.name.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
            let indexURL = baseRepoURL.appendingPathComponent(relativeIndexPath)
            let downloadedIndex = try await httpClient.fetchData(from: indexURL)

            // 3. Verify `index-v2.json` byte size and SHA-256 against `entry.json`.
            try FDroidSignatureVerifier.verifyIndex(data: downloadedIndex, against: entry)
            try await cache.save(entryData: entryJSONData, entry: entry, indexData: downloadedIndex)
            indexData = downloadedIndex
        }

        let index: FDroidIndexV2
        do {
            index = try JSONDecoder().decode(FDroidIndexV2.self, from: indexData)
        } catch {
            throw RepositoryError.malformedIndex("Failed to decode index-v2.json: \(error.localizedDescription)")
        }

        return normalize(index: index)
    }

    // MARK: - Normalization

    public func normalize(index: FDroidIndexV2) -> [RepositoryApp] {
        index.packages.compactMap { packageName, package in
            normalizePackage(packageName: packageName, package: package)
        }
        .sorted { $0.applicationName.localizedCaseInsensitiveCompare($1.applicationName) == .orderedAscending }
    }

    private func normalizePackage(packageName: String, package: FDroidPackage) -> RepositoryApp? {
        let versionsMap = package.versions ?? [:]
        let releases: [AppRelease] = versionsMap.values
            .compactMap { version -> AppRelease? in
                let relativePath = version.file.name.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
                let downloadURL = baseRepoURL.appendingPathComponent(relativePath)
                guard downloadURL.scheme?.lowercased() == "https" else { return nil }

                let releaseDate = version.added.map { Date(timeIntervalSince1970: TimeInterval($0) / 1000.0) }
                let format: PackageFormat = relativePath.lowercased().hasSuffix(".apk") ? .apk : .unknown

                return AppRelease(
                    versionName: version.manifest.versionName,
                    versionCode: version.manifest.versionCode,
                    releaseDate: releaseDate,
                    downloadURL: downloadURL,
                    fileSize: version.file.size,
                    sha256: version.file.sha256,
                    supportedABIs: version.manifest.nativecode ?? [],
                    minimumSDK: version.manifest.usesSdk?.minSdkVersion,
                    targetSDK: version.manifest.usesSdk?.targetSdkVersion,
                    signingCertificateFingerprint: version.manifest.signer?.sha256.first,
                    packageFormat: format
                )
            }
            .sorted { ($0.versionCode ?? 0) > ($1.versionCode ?? 0) }

        guard !releases.isEmpty else { return nil }

        let meta = package.metadata
        let appName = meta.name?.bestValue() ?? packageName
        let shortDesc = meta.summary?.bestValue() ?? ""
        let fullDesc = meta.description?.bestValue() ?? shortDesc
        let iconURL = meta.icon?.bestIconPath().map { path in
            baseRepoURL.appendingPathComponent(path.trimmingCharacters(in: CharacterSet(charactersIn: "/")))
        }
        let website = meta.webSite.flatMap(URL.init(string:)).flatMap { $0.scheme?.hasPrefix("http") == true ? $0 : nil }
        let sourceAppURL = packagePageURLBuilder(packageName)
        let lastUpdated = meta.lastUpdated.map { Date(timeIntervalSince1970: TimeInterval($0) / 1000.0) }

        let tvSupport = inferTVCompatibilityFromMetadata(versions: Array(versionsMap.values))

        return RepositoryApp(
            id: "\(source.rawValue):\(packageName)",
            packageName: packageName,
            applicationName: appName,
            shortDescription: shortDesc,
            fullDescription: fullDesc,
            iconURL: iconURL,
            developerName: meta.authorName,
            developerWebsite: website,
            sourceRepository: source,
            sourceApplicationURL: sourceAppURL,
            latestVersion: releases.first,
            availableVersions: releases,
            categories: meta.categories ?? [],
            license: meta.license,
            androidTVSupport: tvSupport,
            lastUpdated: lastUpdated
        )
    }

    /// Evaluates metadata-level TV hints only. Never returns `.tvVerified` from metadata alone.
    private func inferTVCompatibilityFromMetadata(versions: [FDroidVersion]) -> TVCompatibilityStatus {
        let features = versions.flatMap { $0.manifest.features ?? [] }.map(\.name)
        if features.contains("android.software.leanback") {
            return .tvDeclared
        }
        return .mayWork
    }
}

import Foundation

/// Supported third-party application repository sources.
public enum RepositorySource: String, Codable, CaseIterable, Sendable, Equatable {
    case fdroid = "F-Droid"
    case izzyOnDroid = "IzzyOnDroid"
    case githubReleases = "GitHub Releases"
}

/// Android TV compatibility classification.
/// Note: `.tvVerified` must ONLY come from the manually curated hardware-tested dataset,
/// never inferred solely from APK or repository metadata.
public enum TVCompatibilityStatus: String, Codable, CaseIterable, Sendable, Equatable {
    case tvVerified = "TV verified"
    case tvDeclared = "TV declared"
    case mayWork = "May work"
    case notRecommended = "Not recommended"
}

/// Package container format reported by a repository or detected in an asset.
public enum PackageFormat: String, Codable, Sendable, Equatable {
    case apk
    case apks
    case xapk
    case unknown
}

/// Normalized application metadata across all repository providers.
public struct RepositoryApp: Identifiable, Codable, Equatable, Sendable {
    public let id: String
    public let packageName: String
    public let applicationName: String
    public let shortDescription: String
    public let fullDescription: String
    public let iconURL: URL?
    public let developerName: String?
    public let developerWebsite: URL?
    public let sourceRepository: RepositorySource
    public let sourceApplicationURL: URL?
    public let latestVersion: AppRelease?
    public let availableVersions: [AppRelease]
    public let categories: [String]
    public let license: String?
    public let androidTVSupport: TVCompatibilityStatus
    public let lastUpdated: Date?

    public init(
        id: String,
        packageName: String,
        applicationName: String,
        shortDescription: String,
        fullDescription: String,
        iconURL: URL?,
        developerName: String?,
        developerWebsite: URL?,
        sourceRepository: RepositorySource,
        sourceApplicationURL: URL?,
        latestVersion: AppRelease?,
        availableVersions: [AppRelease],
        categories: [String],
        license: String?,
        androidTVSupport: TVCompatibilityStatus,
        lastUpdated: Date?
    ) {
        self.id = id
        self.packageName = packageName
        self.applicationName = applicationName
        self.shortDescription = shortDescription
        self.fullDescription = fullDescription
        self.iconURL = iconURL
        self.developerName = developerName
        self.developerWebsite = developerWebsite
        self.sourceRepository = sourceRepository
        self.sourceApplicationURL = sourceApplicationURL
        self.latestVersion = latestVersion
        self.availableVersions = availableVersions
        self.categories = categories
        self.license = license
        self.androidTVSupport = androidTVSupport
        self.lastUpdated = lastUpdated
    }
}

/// Normalized release / APK variant metadata.
public struct AppRelease: Identifiable, Codable, Equatable, Sendable {
    public var id: String { "\(versionCode ?? 0)-\(versionName)-\(downloadURL.absoluteString)" }

    public let versionName: String
    public let versionCode: Int64?
    public let releaseDate: Date?
    public let downloadURL: URL
    public let fileSize: Int64?
    public let sha256: String?
    public let supportedABIs: [String]
    public let minimumSDK: Int?
    public let targetSDK: Int?
    public let signingCertificateFingerprint: String?
    public let packageFormat: PackageFormat

    public init(
        versionName: String,
        versionCode: Int64?,
        releaseDate: Date?,
        downloadURL: URL,
        fileSize: Int64?,
        sha256: String?,
        supportedABIs: [String],
        minimumSDK: Int?,
        targetSDK: Int?,
        signingCertificateFingerprint: String?,
        packageFormat: PackageFormat
    ) {
        self.versionName = versionName
        self.versionCode = versionCode
        self.releaseDate = releaseDate
        self.downloadURL = downloadURL
        self.fileSize = fileSize
        self.sha256 = sha256
        self.supportedABIs = supportedABIs
        self.minimumSDK = minimumSDK
        self.targetSDK = targetSDK
        self.signingCertificateFingerprint = signingCertificateFingerprint
        self.packageFormat = packageFormat
    }
}

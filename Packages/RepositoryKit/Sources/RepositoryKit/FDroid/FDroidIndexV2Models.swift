import Foundation

/// Represents F-Droid's `entry.json` (signed inside `entry.jar`), pointing to `index-v2.json`.
public struct FDroidEntry: Codable, Equatable, Sendable {
    public let timestamp: Int64
    public let version: Int
    public let index: FDroidEntryFile
}

public struct FDroidEntryFile: Codable, Equatable, Sendable {
    public let name: String
    public let sha256: String
    public let size: Int64
    public let numPackages: Int?
}

/// Top-level `index-v2.json` schema.
public struct FDroidIndexV2: Codable, Equatable, Sendable {
    public let repo: FDroidRepoInfo?
    public let packages: [String: FDroidPackage]
}

public struct FDroidRepoInfo: Codable, Equatable, Sendable {
    public let name: FDroidLocalizedString?
    public let address: String?
    public let timestamp: Int64?
}

public struct FDroidPackage: Codable, Equatable, Sendable {
    public let metadata: FDroidPackageMetadata
    public let versions: [String: FDroidVersion]?
}

public struct FDroidPackageMetadata: Codable, Equatable, Sendable {
    public let added: Int64?
    public let lastUpdated: Int64?
    public let categories: [String]?
    public let license: String?
    public let webSite: String?
    public let sourceCode: String?
    public let authorName: String?
    public let name: FDroidLocalizedString?
    public let summary: FDroidLocalizedString?
    public let description: FDroidLocalizedString?
    public let icon: FDroidLocalizedIconMap?
}

public struct FDroidVersion: Codable, Equatable, Sendable {
    public let added: Int64?
    public let file: FDroidFile
    public let manifest: FDroidManifest
}

public struct FDroidFile: Codable, Equatable, Sendable {
    public let name: String
    public let sha256: String
    public let size: Int64
}

public struct FDroidManifest: Codable, Equatable, Sendable {
    public let versionName: String
    public let versionCode: Int64
    public let usesSdk: FDroidUsesSDK?
    public let signer: FDroidSigner?
    public let nativecode: [String]?
    public let features: [FDroidFeature]?
}

public struct FDroidUsesSDK: Codable, Equatable, Sendable {
    public let minSdkVersion: Int?
    public let targetSdkVersion: Int?
}

public struct FDroidSigner: Codable, Equatable, Sendable {
    public let sha256: [String]
}

public struct FDroidFeature: Codable, Equatable, Sendable {
    public let name: String
}

/// Handles F-Droid localized fields that may be either a plain `String` or `[Locale: String]`.
public struct FDroidLocalizedString: Codable, Equatable, Sendable {
    public let translations: [String: String]

    public init(translations: [String: String]) {
        self.translations = translations
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        if let plain = try? container.decode(String.self) {
            self.translations = ["en-US": plain]
        } else {
            self.translations = try container.decode([String: String].self)
        }
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(translations)
    }

    public func bestValue(preferredLocales: [String] = ["en-US", "en", "en-GB"]) -> String? {
        for locale in preferredLocales {
            if let value = translations[locale], !value.isEmpty {
                return value
            }
        }
        return translations.values.first { !$0.isEmpty }
    }
}

public struct FDroidLocalizedIcon: Codable, Equatable, Sendable {
    public let name: String
    public let sha256: String?
    public let size: Int64?
}

public struct FDroidLocalizedIconMap: Codable, Equatable, Sendable {
    public let icons: [String: FDroidLocalizedIcon]

    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        self.icons = try container.decode([String: FDroidLocalizedIcon].self)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(icons)
    }

    public func bestIconPath(preferredLocales: [String] = ["en-US", "en"]) -> String? {
        for locale in preferredLocales {
            if let path = icons[locale]?.name, !path.isEmpty {
                return path
            }
        }
        return icons.values.first { !$0.name.isEmpty }?.name
    }
}

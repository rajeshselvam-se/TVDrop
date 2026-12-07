import Foundation

/// Local file cache for verified F-Droid `entry.json` and `index-v2.json` payloads.
public actor FDroidCacheStore {
    private let directoryURL: URL
    private let ttl: TimeInterval

    public init(directoryURL: URL? = nil, ttl: TimeInterval = 60 * 60 * 6) {
        if let directoryURL {
            self.directoryURL = directoryURL
        } else {
            let caches = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first!
            self.directoryURL = caches.appendingPathComponent("RepositoryKit/fdroid", isDirectory: true)
        }
        self.ttl = ttl
    }

    private var entryURL: URL { directoryURL.appendingPathComponent("entry.json") }
    private var indexURL: URL { directoryURL.appendingPathComponent("index-v2.json") }
    private var metadataURL: URL { directoryURL.appendingPathComponent("cache-meta.json") }

    private struct CacheMeta: Codable {
        let verifiedAt: Date
        let entryTimestamp: Int64
    }

    public func loadCachedIndexIfFresh() -> (indexData: Data, entry: FDroidEntry, verifiedAt: Date)? {
        guard
            let metaData = try? Data(contentsOf: metadataURL),
            let meta = try? JSONDecoder().decode(CacheMeta.self, from: metaData),
            Date().timeIntervalSince(meta.verifiedAt) < ttl,
            let entryData = try? Data(contentsOf: entryURL),
            let entry = try? JSONDecoder().decode(FDroidEntry.self, from: entryData),
            let indexData = try? Data(contentsOf: indexURL)
        else {
            return nil
        }

        // Re-verify cached index digest against cached entry before trusting it.
        guard (try? FDroidSignatureVerifier.verifyIndex(data: indexData, against: entry)) != nil else {
            return nil
        }

        return (indexData, entry, meta.verifiedAt)
    }

    public func lastVerifiedDate() -> Date? {
        guard let metaData = try? Data(contentsOf: metadataURL),
              let meta = try? JSONDecoder().decode(CacheMeta.self, from: metaData) else {
            return nil
        }
        return meta.verifiedAt
    }

    public func save(entryData: Data, entry: FDroidEntry, indexData: Data) throws {
        do {
            try FileManager.default.createDirectory(at: directoryURL, withIntermediateDirectories: true)
            try entryData.write(to: entryURL, options: .atomic)
            try indexData.write(to: indexURL, options: .atomic)
            let meta = CacheMeta(verifiedAt: Date(), entryTimestamp: entry.timestamp)
            let metaData = try JSONEncoder().encode(meta)
            try metaData.write(to: metadataURL, options: .atomic)
        } catch {
            throw RepositoryError.cacheError(error.localizedDescription)
        }
    }

    public func clear() throws {
        if FileManager.default.fileExists(atPath: directoryURL.path) {
            try FileManager.default.removeItem(at: directoryURL)
        }
    }
}

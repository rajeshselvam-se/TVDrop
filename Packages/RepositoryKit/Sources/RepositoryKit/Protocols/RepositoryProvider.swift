import Foundation

/// Errors produced by repository metadata retrieval, signature verification, and caching.
public enum RepositoryError: Error, LocalizedError, Equatable, Sendable {
    case networkFailure(String)
    case httpError(statusCode: Int, url: String)
    case rateLimited(resetAt: Date?)
    case signatureVerificationFailed(String)
    case signatureVerifierNotConfigured(String)
    case checksumMismatch(expected: String, actual: String)
    case fileSizeMismatch(expected: Int64, actual: Int64)
    case malformedIndex(String)
    case unsupportedURLScheme(String)
    case cacheError(String)

    public var errorDescription: String? {
        switch self {
        case .networkFailure(let reason):
            return "Repository network request failed: \(reason)"
        case .httpError(let statusCode, let url):
            return "Repository returned HTTP \(statusCode) for \(url)."
        case .rateLimited(let resetAt):
            if let resetAt {
                return "Repository rate limit reached. Try again after \(resetAt.formatted())."
            }
            return "Repository rate limit reached. Please try again later."
        case .signatureVerificationFailed(let reason):
            return "Repository signature verification failed: \(reason)"
        case .signatureVerifierNotConfigured(let detail):
            return "Repository signature verifier not configured: \(detail)"
        case .checksumMismatch(let expected, let actual):
            return "Index SHA-256 mismatch (expected \(expected.prefix(12))…, got \(actual.prefix(12))…)."
        case .fileSizeMismatch(let expected, let actual):
            return "Index size mismatch (expected \(expected) bytes, got \(actual) bytes)."
        case .malformedIndex(let reason):
            return "Malformed repository index: \(reason)"
        case .unsupportedURLScheme(let scheme):
            return "Unsupported URL scheme: \(scheme). Only HTTPS is permitted for repository metadata."
        case .cacheError(let reason):
            return "Repository cache error: \(reason)"
        }
    }
}

/// Common interface implemented independently by each repository adapter.
public protocol RepositoryProvider: Sendable {
    var source: RepositorySource { get }
    var displayName: String { get }

    /// Retrieves normalized applications, using cached metadata when fresh unless `forceRefresh` is true.
    func fetchApplications(forceRefresh: Bool) async throws -> [RepositoryApp]

    /// Timestamp of the last verified repository index, if cached locally.
    func lastVerifiedTimestamp() async -> Date?

    /// Clears locally cached index data for this repository.
    func clearCache() async throws
}

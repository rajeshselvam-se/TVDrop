import Foundation

/// HTTP transport abstraction for repository metadata retrieval.
public protocol RepositoryHTTPClient: Sendable {
    func fetchData(from url: URL) async throws -> Data
}

/// Production `URLSession`-backed HTTP client enforcing HTTPS.
public struct URLSessionRepositoryHTTPClient: RepositoryHTTPClient {
    private let session: URLSession

    public init(session: URLSession = .shared) {
        self.session = session
    }

    public func fetchData(from url: URL) async throws -> Data {
        guard url.scheme?.lowercased() == "https" else {
            throw RepositoryError.unsupportedURLScheme(url.scheme ?? "none")
        }

        var request = URLRequest(url: url)
        request.timeoutInterval = 30
        request.setValue("TVDrop/1.0", forHTTPHeaderField: "User-Agent")

        let (data, response): (Data, URLResponse)
        do {
            (data, response) = try await session.data(for: request)
        } catch {
            throw RepositoryError.networkFailure(error.localizedDescription)
        }

        if let httpResponse = response as? HTTPURLResponse {
            if httpResponse.statusCode == 429 || httpResponse.statusCode == 403 {
                if let resetHeader = httpResponse.value(forHTTPHeaderField: "X-RateLimit-Reset"),
                   let epoch = TimeInterval(resetHeader) {
                    throw RepositoryError.rateLimited(resetAt: Date(timeIntervalSince1970: epoch))
                }
            }
            guard (200...299).contains(httpResponse.statusCode) else {
                throw RepositoryError.httpError(statusCode: httpResponse.statusCode, url: url.absoluteString)
            }
        }

        return data
    }
}

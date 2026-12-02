import Foundation

/// Transport abstraction for executing HTTP GET requests.
public protocol HTTPClient: Sendable {
    func get(from url: URL) async throws -> (Data, HTTPURLResponse)
}

/// Standard `URLSession`-backed `HTTPClient`.
public final class URLSessionHTTPClient: HTTPClient {
    private let session: URLSession

    /// Builds the production client with bounded request and resource timeouts.
    public convenience init(
        requestTimeout: TimeInterval = 15,
        resourceTimeout: TimeInterval = 30
    ) {
        let configuration = URLSessionConfiguration.default
        configuration.timeoutIntervalForRequest = requestTimeout
        configuration.timeoutIntervalForResource = resourceTimeout
        self.init(session: URLSession(configuration: configuration))
    }

    /// Allows callers and tests to supply a fully configured session.
    public init(session: URLSession) {
        self.session = session
    }

    public enum Error: Swift.Error {
        case unexpectedResponseType
    }

    public func get(from url: URL) async throws -> (Data, HTTPURLResponse) {
        let (data, response) = try await session.data(from: url)
        guard let httpResponse = response as? HTTPURLResponse else {
            throw Error.unexpectedResponseType
        }
        return (data, httpResponse)
    }
}


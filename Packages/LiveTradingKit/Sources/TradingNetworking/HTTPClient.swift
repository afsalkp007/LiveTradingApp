import Foundation

/// Transport abstraction for executing HTTP GET requests.
public protocol HTTPClient: Sendable {
    func get(from url: URL) async throws -> (Data, HTTPURLResponse)
}

/// Standard `URLSession`-backed `HTTPClient`.
public final class URLSessionHTTPClient: HTTPClient {
    private let session: URLSession

    public init(session: URLSession = .shared) {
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


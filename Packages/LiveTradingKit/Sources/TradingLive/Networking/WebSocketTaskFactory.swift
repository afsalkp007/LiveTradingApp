import Foundation

/// Minimal interface over `URLSessionWebSocketTask` for deterministic testing.
public protocol WebSocketTasking: Sendable {
    func resume()
    func receive() async throws -> URLSessionWebSocketTask.Message
    func sendPing() async throws
    func cancel(with closeCode: URLSessionWebSocketTask.CloseCode, reason: Data?)
}

/// Creates WebSocket tasks for a given stream URL.
public protocol WebSocketTaskFactory: Sendable {
    func makeTask(with url: URL) -> WebSocketTasking
}

/// Production `URLSession`-backed WebSocket task factory.
public final class URLSessionWebSocketFactory: WebSocketTaskFactory {
    private let session: URLSession

    public init(session: URLSession) {
        self.session = session
    }

    public func makeTask(with url: URL) -> WebSocketTasking {
        URLSessionWebSocketTaskAdapter(task: session.webSocketTask(with: url))
    }
}

private final class URLSessionWebSocketTaskAdapter: WebSocketTasking, @unchecked Sendable {
    private let task: URLSessionWebSocketTask

    init(task: URLSessionWebSocketTask) {
        self.task = task
    }

    func resume() {
        task.resume()
    }

    func receive() async throws -> URLSessionWebSocketTask.Message {
        try await task.receive()
    }

    func sendPing() async throws {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            task.sendPing { error in
                if let error {
                    continuation.resume(throwing: error)
                } else {
                    continuation.resume()
                }
            }
        }
    }

    func cancel(with closeCode: URLSessionWebSocketTask.CloseCode, reason: Data?) {
        task.cancel(with: closeCode, reason: reason)
    }
}


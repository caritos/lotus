import Foundation

/// A request reached a `StubTransport` that had no response left for it.
public enum StubTransportError: Error, Equatable {
    case nothingQueued(method: String, url: URL?)
}

/// A thread-safe `HTTPTransport` for tests of apps: queue responses, then inspect `requests`.
/// Responses are returned in the order they were queued, whatever the URL.
public final class StubTransport: HTTPTransport, @unchecked Sendable {
    private enum Reply {
        case response(status: Int, body: Data, headers: [String: String])
        case failure(Error)
    }

    private let lock = NSLock()
    private var replies: [Reply] = []
    private var received: [URLRequest] = []

    public init() {}

    /// Every request sent so far, including ones that failed.
    public var requests: [URLRequest] {
        lock.lock(); defer { lock.unlock() }
        return received
    }

    public func enqueue(status: Int, body: Data = Data(), headers: [String: String] = [:]) {
        lock.lock(); defer { lock.unlock() }
        replies.append(.response(status: status, body: body, headers: headers))
    }

    public func enqueue(error: Error) {
        lock.lock(); defer { lock.unlock() }
        replies.append(.failure(error))
    }

    public func send(_ request: URLRequest) async throws -> (Data, HTTPURLResponse) {
        switch next(for: request) {
        case .response(let status, let body, let headers):
            guard let url = request.url,
                  let response = HTTPURLResponse(url: url, statusCode: status, httpVersion: nil, headerFields: headers)
            else { throw APIError.invalidResponse }
            return (body, response)
        case .failure(let error):
            throw error
        case nil:
            throw StubTransportError.nothingQueued(method: request.httpMethod ?? "GET", url: request.url)
        }
    }

    private func next(for request: URLRequest) -> Reply? {
        lock.lock(); defer { lock.unlock() }
        received.append(request)
        return replies.isEmpty ? nil : replies.removeFirst()
    }
}

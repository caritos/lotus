import CaritosNetworking
import Foundation
import Testing

private let request = URLRequest(url: URL(string: "https://example.com/notes")!)

@Test func stubReturnsQueuedResponsesInOrder() async throws {
    let stub = StubTransport()
    stub.enqueue(status: 201, body: Data("first".utf8), headers: ["X-Test": "yes"])
    stub.enqueue(status: 500)

    let (data, response) = try await stub.send(request)
    #expect(data == Data("first".utf8))
    #expect(response.statusCode == 201)
    #expect(response.url == request.url)
    #expect(response.value(forHTTPHeaderField: "X-Test") == "yes")

    let (secondData, second) = try await stub.send(request)
    #expect(secondData.isEmpty)
    #expect(second.statusCode == 500)
}

@Test func stubThrowsAQueuedError() async {
    let stub = StubTransport()
    stub.enqueue(error: APIError.network("offline"))
    await #expect(throws: APIError.network("offline")) { _ = try await stub.send(request) }
}

@Test func stubRecordsEveryRequest() async throws {
    let stub = StubTransport()
    stub.enqueue(status: 200)
    var post = request
    post.httpMethod = "POST"
    post.httpBody = Data("x".utf8)
    _ = try await stub.send(post)
    _ = try? await stub.send(request)
    #expect(stub.requests.map(\.httpMethod) == ["POST", "GET"])
    #expect(stub.requests.first?.httpBody == Data("x".utf8))
}

/// A request nobody planned for must fail the test, not look like an empty success.
@Test func stubThrowsWhenNothingIsQueued() async {
    let stub = StubTransport()
    await #expect(throws: StubTransportError.nothingQueued(method: "GET", url: request.url)) {
        _ = try await stub.send(request)
    }
}

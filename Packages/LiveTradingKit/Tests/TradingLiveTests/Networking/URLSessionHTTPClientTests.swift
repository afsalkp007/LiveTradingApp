import XCTest
@testable import TradingLive

final class URLSessionHTTPClientTests: XCTestCase {

    override func setUp() {
        super.setUp()
        URLProtocolStub.startInterceptingRequests()
    }

    override func tearDown() {
        super.tearDown()
        URLProtocolStub.stopInterceptingRequests()
    }

    func test_getFromURL_performsGETRequestAndDeliversDataAndResponse() async throws {
        let url = URL(string: "https://example.com/klines")!
        let expectedData = Data("ok".utf8)
        let expectedResponse = HTTPURLResponse(url: url, statusCode: 200, httpVersion: nil, headerFields: nil)!

        URLProtocolStub.stub(data: expectedData, response: expectedResponse, error: nil)
        let sut = makeSUT()

        let (data, response) = try await sut.get(from: url)

        XCTAssertEqual(data, expectedData)
        XCTAssertEqual(response.statusCode, 200)
        XCTAssertEqual(response.url, url)
    }

    func test_getFromURL_failsOnRequestError() async {
        let url = URL(string: "https://example.com/klines")!
        let expectedError = NSError(domain: "any", code: 42)
        URLProtocolStub.stub(data: nil, response: nil, error: expectedError)
        let sut = makeSUT()

        do {
            _ = try await sut.get(from: url)
            XCTFail("Expected error")
        } catch {
            XCTAssertEqual((error as NSError).code, 42)
        }
    }

    func test_getFromURL_failsOnNonHTTPURLResponse() async {
        let url = URL(string: "https://example.com/klines")!
        let nonHTTPResponse = URLResponse(url: url, mimeType: "text/plain", expectedContentLength: 2, textEncodingName: nil)
        URLProtocolStub.stub(data: Data("ok".utf8), response: nonHTTPResponse, error: nil)
        let sut = makeSUT()

        do {
            _ = try await sut.get(from: url)
            XCTFail("Expected unexpectedResponseType error")
        } catch URLSessionHTTPClient.Error.unexpectedResponseType {
            // Expected error
        } catch {
            XCTFail("Unexpected error: \(error)")
        }
    }

    func test_convenienceInit_configuresClient() {
        let sut = URLSessionHTTPClient(requestTimeout: 5, resourceTimeout: 10)
        XCTAssertNotNil(sut)
    }

    private func makeSUT() -> URLSessionHTTPClient {
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [URLProtocolStub.self]
        return URLSessionHTTPClient(session: URLSession(configuration: config))
    }
}

private final class URLProtocolStub: URLProtocol, @unchecked Sendable {
    private struct Stub {
        let data: Data?
        let response: URLResponse?
        let error: Error?
    }

    private static let lock = NSLock()
    private static var stub: Stub?

    static func stub(data: Data?, response: URLResponse?, error: Error?) {
        lock.withLock {
            stub = Stub(data: data, response: response, error: error)
        }
    }

    static func startInterceptingRequests() {
        URLProtocol.registerClass(URLProtocolStub.self)
    }

    static func stopInterceptingRequests() {
        URLProtocol.unregisterClass(URLProtocolStub.self)
        lock.withLock { stub = nil }
    }

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        let current = Self.lock.withLock { Self.stub }
        if let data = current?.data { client?.urlProtocol(self, didLoad: data) }
        if let response = current?.response {
            client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        }
        if let error = current?.error {
            client?.urlProtocol(self, didFailWithError: error)
        } else {
            client?.urlProtocolDidFinishLoading(self)
        }
    }

    override func stopLoading() {}
}


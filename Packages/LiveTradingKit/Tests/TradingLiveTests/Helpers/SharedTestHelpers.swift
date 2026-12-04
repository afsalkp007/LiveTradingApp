import Foundation
import XCTest
@testable import TradingLive

func anyNSError() -> NSError {
    NSError(domain: "any error", code: 0)
}

func connectivityNSError() -> NSError {
    NSError(domain: "net", code: -1009)
}

func anyURL() -> URL {
    URL(string: "https://any-url.com")!
}

func anyData() -> Data {
    Data("any data".utf8)
}

func emptyKlinesData() -> Data {
    Data("[]".utf8)
}

func makeKlinesResponse(
    data: Data = emptyKlinesData(),
    statusCode: Int = 200
) -> (Data, HTTPURLResponse) {
    (data, HTTPURLResponse(statusCode: statusCode))
}

func makeCandle(offsetSeconds: TimeInterval, close: Decimal, isClosed: Bool = true) -> Candle {
    let openTime = Date(timeIntervalSince1970: 1_700_000_000 + offsetSeconds)
    return Candle(
        openTime: openTime,
        closeTime: openTime.addingTimeInterval(59),
        open: close - 100,
        high: close + 100,
        low: close - 200,
        close: close,
        volume: 10,
        isClosed: isClosed
    )
}

extension HTTPURLResponse {
    convenience init(statusCode: Int) {
        self.init(url: anyURL(), statusCode: statusCode, httpVersion: nil, headerFields: nil)!
    }
}

@MainActor
func waitUntil(
    maxAttempts: Int = 50,
    failOnTimeout: Bool = false,
    file: StaticString = #filePath,
    line: UInt = #line,
    _ condition: () -> Bool
) async {
    for _ in 0..<maxAttempts {
        if condition() { return }
        try? await Task.sleep(for: .milliseconds(10))
    }
    if failOnTimeout {
        XCTFail("Condition was not met in time.", file: file, line: line)
    }
}

import Foundation
import SwiftUI
import TradingLive
import UIKit
import XCTest
@testable import LiveTradingApp

@MainActor
final class LiveTradingAcceptanceTests: XCTestCase {

    func test_onFirstLaunch_whenOnline_persistsSeedLoadsCandlesAndStreamsLivePrice() async throws {
        let storeURL = makeTemporaryStoreURL()
        defer { cleanupStoreFiles(at: storeURL) }

        let httpClient = AcceptanceHTTPClientStub { url in
            try Self.klineResponse(
                for: url,
                rows: [
                    [1_699_999_940_000, "94000.00", "95200.00", "93800.00", "95000.00", "12.50", 1_699_999_999_999],
                    [1_700_000_000_000, "95000.00", "96500.00", "94800.00", "96000.00", "20.00", 1_700_000_059_999]
                ]
            )
        }
        let socketFactory = AcceptanceWebSocketFactoryStub()

        let session = launchHostedTerminal(
            storeURL: storeURL,
            httpClient: httpClient,
            socketFactory: socketFactory
        )
        defer { session.cleanup() }

        await waitUntil { !socketFactory.createdTasks.isEmpty && !httpClient.requestedURLs.isEmpty }

        let socket = try XCTUnwrap(socketFactory.createdTasks.first)
        socket.sendMessage(
            Self.klineEventJSON(
                openTimeMs: 1_700_000_000_000,
                closeTimeMs: 1_700_000_059_999,
                open: "95000.00",
                high: "100500.00",
                low: "94800.00",
                close: "100000.00",
                volume: "25.00",
                isClosed: false
            )
        )

        await waitUntil {
            session.viewModel.connectionState == .connected
                && session.viewModel.livePriceUSD == 100_000
                && session.viewModel.candles.count == 2
        }

        XCTAssertEqual(httpClient.requestedURLs.first?.path, "/api/v3/klines")
        let query = try XCTUnwrap(httpClient.requestedURLs.first?.query)
        XCTAssertTrue(query.contains("symbol=BTCUSDT"))
        XCTAssertTrue(query.contains("interval=1m"))
        XCTAssertEqual(socketFactory.requestedURLs.first?.lastPathComponent, "btcusdt@kline_1m")

        XCTAssertEqual(session.viewModel.wallet, .initial)
        XCTAssertTrue(session.viewModel.trades.isEmpty)
        XCTAssertEqual(session.viewModel.candles.count, 2)
        XCTAssertEqual(session.viewModel.candles.last?.close, 100_000)
        XCTAssertEqual(session.viewModel.connectionState, .connected)
        XCTAssertNil(session.viewModel.stalePriceBannerMessage)
        XCTAssertNil(session.viewModel.historyErrorMessage)

        session.viewModel.amountText = "2500"
        XCTAssertTrue(session.viewModel.canSubmitOrder)

        let verificationStore = try SwiftDataTradingStore(storeURL: storeURL)
        let persistedState = try await verificationStore.loadAccountState()
        XCTAssertEqual(persistedState?.wallet, .initial)
        XCTAssertEqual(persistedState?.trades, [])
    }

    func test_onLaunch_whenOffline_preservesPersistedStateAndBlocksOrders() async throws {
        let storeURL = makeTemporaryStoreURL()
        defer { cleanupStoreFiles(at: storeURL) }

        // Seed an executed trade on disk during an online session.
        let initialHTTPClient = AcceptanceHTTPClientStub { url in
            try Self.klineResponse(
                for: url,
                rows: [
                    [1_700_000_000_000, "95000.00", "96500.00", "94800.00", "96000.00", "20.00", 1_700_000_059_999]
                ]
            )
        }
        let initialSocketFactory = AcceptanceWebSocketFactoryStub()
        let onlineSession = launchHostedTerminal(
            storeURL: storeURL,
            httpClient: initialHTTPClient,
            socketFactory: initialSocketFactory
        )

        await waitUntil { !initialSocketFactory.createdTasks.isEmpty }
        try XCTUnwrap(initialSocketFactory.createdTasks.first).sendMessage(
            Self.klineEventJSON(close: "100000.00")
        )
        await waitUntil {
            onlineSession.viewModel.connectionState == .connected
                && onlineSession.viewModel.livePriceUSD == 100_000
        }

        onlineSession.viewModel.orderSide = .buy
        onlineSession.viewModel.inputMode = .usd
        onlineSession.viewModel.amountText = "2000"
        await onlineSession.viewModel.submitOrder()
        XCTAssertEqual(onlineSession.viewModel.wallet.usdBalance, 8_000)
        XCTAssertEqual(onlineSession.viewModel.trades.count, 1)
        onlineSession.cleanup()

        // Relaunch offline against the same SQLite store.
        let offlineHTTPClient = AcceptanceHTTPClientStub { _ in
            throw URLError(.notConnectedToInternet)
        }
        let offlineSocketFactory = AcceptanceWebSocketFactoryStub { task in
            task.fail(with: URLError(.notConnectedToInternet))
        }
        let offlineSession = launchHostedTerminal(
            storeURL: storeURL,
            httpClient: offlineHTTPClient,
            socketFactory: offlineSocketFactory
        )
        defer { offlineSession.cleanup() }

        await waitUntil {
            offlineSession.viewModel.historyErrorMessage != nil
                && offlineSession.viewModel.wallet.usdBalance == 8_000
        }

        XCTAssertEqual(offlineSession.viewModel.historyErrorMessage, TradingStrings.historyConnectivityError)
        XCTAssertEqual(offlineSession.viewModel.wallet.usdBalance, 8_000)
        XCTAssertEqual(offlineSession.viewModel.wallet.btcBalance, Decimal(string: "0.02")!)
        XCTAssertEqual(offlineSession.viewModel.trades.count, 1)
        XCTAssertFalse(offlineSession.viewModel.connectionState.isLive)

        offlineSession.viewModel.orderSide = .buy
        offlineSession.viewModel.inputMode = .usd
        offlineSession.viewModel.amountText = "500"
        XCTAssertFalse(offlineSession.viewModel.canSubmitOrder)

        await offlineSession.viewModel.submitOrder()
        XCTAssertEqual(offlineSession.viewModel.orderFeedback, .error(TradingStrings.orderLivePriceUnavailableError))
        XCTAssertEqual(offlineSession.viewModel.wallet.usdBalance, 8_000)
        XCTAssertEqual(offlineSession.viewModel.trades.count, 1)
    }

    func test_onStreamDropAndReconnect_pausesAndResumesTrading() async throws {
        let storeURL = makeTemporaryStoreURL()
        defer { cleanupStoreFiles(at: storeURL) }

        let httpClient = AcceptanceHTTPClientStub { url in
            try Self.klineResponse(
                for: url,
                rows: [
                    [1_700_000_000_000, "95000.00", "96500.00", "94800.00", "96000.00", "20.00", 1_700_000_059_999]
                ]
            )
        }
        let socketFactory = AcceptanceWebSocketFactoryStub()
        let session = launchHostedTerminal(
            storeURL: storeURL,
            httpClient: httpClient,
            socketFactory: socketFactory
        )
        defer { session.cleanup() }

        await waitUntil { !socketFactory.createdTasks.isEmpty }
        let firstSocket = try XCTUnwrap(socketFactory.createdTasks.first)
        firstSocket.sendMessage(Self.klineEventJSON(close: "98000.00"))

        await waitUntil {
            session.viewModel.connectionState == .connected
                && session.viewModel.livePriceUSD == 98_000
        }

        session.viewModel.amountText = "1000"
        XCTAssertTrue(session.viewModel.canSubmitOrder)

        // Drop the active socket and confirm trading pauses while reconnecting.
        firstSocket.fail(with: URLError(.networkConnectionLost))
        await waitUntil {
            !session.viewModel.connectionState.isLive
                && socketFactory.createdTasks.count >= 2
        }

        XCTAssertFalse(session.viewModel.canSubmitOrder)
        XCTAssertNotNil(session.viewModel.stalePriceBannerMessage)

        // Deliver a fresh tick on the reconnected socket.
        let secondSocket = socketFactory.createdTasks[1]
        secondSocket.sendMessage(Self.klineEventJSON(close: "99500.00"))

        await waitUntil {
            session.viewModel.connectionState == .connected
                && session.viewModel.livePriceUSD == 99_500
        }

        XCTAssertNil(session.viewModel.stalePriceBannerMessage)
        XCTAssertTrue(session.viewModel.canSubmitOrder)
    }

    func test_onBuySellRestartAndReset_persistsBalancesLedgerAndRestoresInitialSeed() async throws {
        let storeURL = makeTemporaryStoreURL()
        defer { cleanupStoreFiles(at: storeURL) }

        let httpClient = AcceptanceHTTPClientStub { url in
            try Self.klineResponse(
                for: url,
                rows: [
                    [1_700_000_000_000, "95000.00", "96500.00", "94800.00", "96000.00", "20.00", 1_700_000_059_999]
                ]
            )
        }

        // Session 1: Buy $4,000 @ $100,000 -> Sell 0.01 BTC @ $110,000.
        let firstSocketFactory = AcceptanceWebSocketFactoryStub()
        let firstSession = launchHostedTerminal(
            storeURL: storeURL,
            httpClient: httpClient,
            socketFactory: firstSocketFactory
        )

        await waitUntil { !firstSocketFactory.createdTasks.isEmpty }
        let firstSocket = try XCTUnwrap(firstSocketFactory.createdTasks.first)
        firstSocket.sendMessage(Self.klineEventJSON(close: "100000.00"))

        await waitUntil {
            firstSession.viewModel.connectionState == .connected
                && firstSession.viewModel.livePriceUSD == 100_000
        }

        firstSession.viewModel.orderSide = .buy
        firstSession.viewModel.inputMode = .usd
        firstSession.viewModel.amountText = "4000"
        await firstSession.viewModel.submitOrder()

        XCTAssertEqual(firstSession.viewModel.wallet.usdBalance, 6_000)
        XCTAssertEqual(firstSession.viewModel.wallet.btcBalance, Decimal(string: "0.04")!)

        firstSocket.sendMessage(Self.klineEventJSON(close: "110000.00"))
        await waitUntil { firstSession.viewModel.livePriceUSD == 110_000 }

        firstSession.viewModel.orderSide = .sell
        firstSession.viewModel.inputMode = .btc
        firstSession.viewModel.amountText = "0.01"
        await firstSession.viewModel.submitOrder()

        XCTAssertEqual(firstSession.viewModel.wallet.usdBalance, 7_100)
        XCTAssertEqual(firstSession.viewModel.wallet.btcBalance, Decimal(string: "0.03")!)
        XCTAssertEqual(firstSession.viewModel.trades.map(\.side), [.sell, .buy])
        firstSession.cleanup()

        // Session 2: Verify persisted balances, trade order, portfolio valuation, then reset account.
        let secondSocketFactory = AcceptanceWebSocketFactoryStub()
        let secondSession = launchHostedTerminal(
            storeURL: storeURL,
            httpClient: httpClient,
            socketFactory: secondSocketFactory
        )

        await waitUntil { !secondSocketFactory.createdTasks.isEmpty }
        try XCTUnwrap(secondSocketFactory.createdTasks.first).sendMessage(
            Self.klineEventJSON(close: "120000.00")
        )

        await waitUntil {
            secondSession.viewModel.connectionState == .connected
                && secondSession.viewModel.livePriceUSD == 120_000
                && secondSession.viewModel.trades.count == 2
        }

        XCTAssertEqual(secondSession.viewModel.wallet.usdBalance, 7_100)
        XCTAssertEqual(secondSession.viewModel.wallet.btcBalance, Decimal(string: "0.03")!)
        XCTAssertEqual(secondSession.viewModel.trades.map(\.side), [.sell, .buy])
        XCTAssertEqual(secondSession.viewModel.portfolio.totalValueUSD, 10_700)

        await secondSession.viewModel.resetAccount()
        XCTAssertEqual(secondSession.viewModel.wallet, .initial)
        XCTAssertTrue(secondSession.viewModel.trades.isEmpty)
        secondSession.cleanup()

        // Session 3: Verify account reset survived relaunch.
        let thirdSocketFactory = AcceptanceWebSocketFactoryStub()
        let thirdSession = launchHostedTerminal(
            storeURL: storeURL,
            httpClient: httpClient,
            socketFactory: thirdSocketFactory
        )
        defer { thirdSession.cleanup() }

        await waitUntil { !thirdSocketFactory.createdTasks.isEmpty }
        XCTAssertEqual(thirdSession.viewModel.wallet, .initial)
        XCTAssertTrue(thirdSession.viewModel.trades.isEmpty)
    }

    func test_onTimeframeSwitch_fetchesNewHistoryAndResubscribesStream() async throws {
        let storeURL = makeTemporaryStoreURL()
        defer { cleanupStoreFiles(at: storeURL) }

        let httpClient = AcceptanceHTTPClientStub { url in
            let isOneHour = url.query?.contains("interval=1h") == true
            let close = isOneHour ? "102500.00" : "96000.00"
            return try Self.klineResponse(
                for: url,
                rows: [
                    [1_700_000_000_000, "95000.00", "103000.00", "94800.00", close, "20.00", 1_700_000_059_999]
                ]
            )
        }
        let socketFactory = AcceptanceWebSocketFactoryStub()

        let session = launchHostedTerminal(
            storeURL: storeURL,
            httpClient: httpClient,
            socketFactory: socketFactory
        )
        defer { session.cleanup() }

        await waitUntil { !socketFactory.createdTasks.isEmpty }
        try XCTUnwrap(socketFactory.createdTasks.first).sendMessage(
            Self.klineEventJSON(close: "96000.00")
        )
        await waitUntil {
            session.viewModel.connectionState == .connected
                && session.viewModel.candles.last?.close == 96_000
        }

        await session.viewModel.selectTimeframe(.oneHour)
        await waitUntil { socketFactory.createdTasks.count >= 2 }

        socketFactory.createdTasks[1].sendMessage(
            Self.klineEventJSON(close: "103000.00")
        )
        await waitUntil {
            session.viewModel.connectionState == .connected
                && session.viewModel.livePriceUSD == 103_000
                && session.viewModel.candles.last?.close == 103_000
        }

        XCTAssertEqual(session.viewModel.selectedTimeframe, .oneHour)
        XCTAssertTrue(httpClient.requestedURLs.contains { $0.query?.contains("interval=1m") == true })
        XCTAssertTrue(httpClient.requestedURLs.contains { $0.query?.contains("interval=1h") == true })
        XCTAssertEqual(socketFactory.requestedURLs.map(\.lastPathComponent), [
            "btcusdt@kline_1m",
            "btcusdt@kline_1h"
        ])
    }

    // MARK: - Hosting & Test Helpers

    private struct HostedSession {
        let viewModel: TradingTerminalViewModel
        let cleanup: @MainActor () -> Void
    }

    private func launchHostedTerminal(
        storeURL: URL,
        httpClient: HTTPClient,
        socketFactory: WebSocketTaskFactory
    ) -> HostedSession {
        let scene = AppComposer.makeRootScene(
            storeURL: storeURL,
            httpClient: httpClient,
            socketFactory: socketFactory,
            loaderRetryDelay: { _ in .zero },
            streamReconnectDelay: { _ in .zero }
        )

        let hostingController = UIHostingController(rootView: scene.view)
        let window: UIWindow
        if let windowScene = UIApplication.shared.connectedScenes.first as? UIWindowScene {
            window = UIWindow(windowScene: windowScene)
        } else {
            window = UIWindow(frame: CGRect(x: 0, y: 0, width: 390, height: 844))
        }
        window.rootViewController = hostingController
        window.makeKeyAndVisible()
        window.layoutIfNeeded()

        return HostedSession(viewModel: scene.viewModel) {
            scene.viewModel.stopStream()
            window.isHidden = true
            window.rootViewController = nil
        }
    }

    private func waitUntil(
        maxAttempts: Int = 200,
        _ condition: () -> Bool
    ) async {
        for _ in 0..<maxAttempts {
            if condition() { return }
            try? await Task.sleep(for: .milliseconds(10))
        }
    }

    private func makeTemporaryStoreURL() -> URL {
        FileManager.default.temporaryDirectory
            .appendingPathComponent("TradingAcceptance-\(UUID().uuidString)")
            .appendingPathExtension("sqlite")
    }

    private func cleanupStoreFiles(at url: URL) {
        let fm = FileManager.default
        for suffix in ["", "-wal", "-shm"] {
            try? fm.removeItem(atPath: url.path + suffix)
        }
    }

    nonisolated private static func klineResponse(for url: URL, rows: [[Any]]) throws -> (Data, HTTPURLResponse) {
        let data = try JSONSerialization.data(withJSONObject: rows)
        let response = HTTPURLResponse(
            url: url,
            statusCode: 200,
            httpVersion: nil,
            headerFields: nil
        )!
        return (data, response)
    }

    nonisolated private static func klineEventJSON(
        openTimeMs: Int64 = 1_700_000_000_000,
        closeTimeMs: Int64 = 1_700_000_059_999,
        open: String = "95000.00",
        high: String = "110500.00",
        low: String = "94800.00",
        close: String,
        volume: String = "25.00",
        isClosed: Bool = false
    ) -> String {
        """
        {
          "e": "kline",
          "E": 1700000030000,
          "k": {
            "t": \(openTimeMs),
            "T": \(closeTimeMs),
            "o": "\(open)",
            "h": "\(high)",
            "l": "\(low)",
            "c": "\(close)",
            "v": "\(volume)",
            "x": \(isClosed)
          }
        }
        """
    }
}

// MARK: - Transport Boundary Stubs

private final class AcceptanceHTTPClientStub: HTTPClient, @unchecked Sendable {
    private let lock = NSLock()
    private var recordedURLs: [URL] = []
    private let handler: @Sendable (URL) async throws -> (Data, HTTPURLResponse)

    var requestedURLs: [URL] {
        lock.withLock { recordedURLs }
    }

    init(handler: @escaping @Sendable (URL) async throws -> (Data, HTTPURLResponse)) {
        self.handler = handler
    }

    func get(from url: URL) async throws -> (Data, HTTPURLResponse) {
        lock.withLock { recordedURLs.append(url) }
        return try await handler(url)
    }
}

private final class AcceptanceWebSocketFactoryStub: WebSocketTaskFactory, @unchecked Sendable {
    private let lock = NSLock()
    private var urls: [URL] = []
    private var tasks: [AcceptanceWebSocketTaskStub] = []
    private let onCreate: @Sendable (AcceptanceWebSocketTaskStub) -> Void

    var requestedURLs: [URL] {
        lock.withLock { urls }
    }

    var createdTasks: [AcceptanceWebSocketTaskStub] {
        lock.withLock { tasks }
    }

    init(onCreate: @escaping @Sendable (AcceptanceWebSocketTaskStub) -> Void = { _ in }) {
        self.onCreate = onCreate
    }

    func makeTask(with url: URL) -> WebSocketTasking {
        let task = AcceptanceWebSocketTaskStub()
        lock.withLock {
            urls.append(url)
            tasks.append(task)
        }
        onCreate(task)
        return task
    }
}

private final class AcceptanceWebSocketTaskStub: WebSocketTasking, @unchecked Sendable {
    private let lock = NSLock()
    private var queue: [Result<URLSessionWebSocketTask.Message, Error>] = []
    private var pendingContinuation: CheckedContinuation<URLSessionWebSocketTask.Message, Error>?
    private var isCancelled = false

    func resume() {}

    func receive() async throws -> URLSessionWebSocketTask.Message {
        try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                let immediateResult: Result<URLSessionWebSocketTask.Message, Error>? = lock.withLock {
                    if !queue.isEmpty {
                        return queue.removeFirst()
                    }
                    if isCancelled {
                        return .failure(CancellationError())
                    }
                    pendingContinuation = continuation
                    return nil
                }
                if let immediateResult {
                    continuation.resume(with: immediateResult)
                }
            }
        } onCancel: {
            cancelPendingReceive(with: CancellationError())
        }
    }

    func sendPing() async throws {}

    func sendMessage(_ text: String) {
        enqueue(.success(.string(text)))
    }

    func fail(with error: Error) {
        enqueue(.failure(error))
    }

    func cancel(with closeCode: URLSessionWebSocketTask.CloseCode, reason: Data?) {
        lock.withLock { isCancelled = true }
        cancelPendingReceive(with: CancellationError())
    }

    private func enqueue(_ result: Result<URLSessionWebSocketTask.Message, Error>) {
        let continuation: CheckedContinuation<URLSessionWebSocketTask.Message, Error>? = lock.withLock {
            if let existing = pendingContinuation {
                pendingContinuation = nil
                return existing
            }
            queue.append(result)
            return nil
        }
        continuation?.resume(with: result)
    }

    private func cancelPendingReceive(with error: Error) {
        let continuation: CheckedContinuation<URLSessionWebSocketTask.Message, Error>? = lock.withLock {
            let current = pendingContinuation
            pendingContinuation = nil
            return current
        }
        continuation?.resume(throwing: error)
    }
}

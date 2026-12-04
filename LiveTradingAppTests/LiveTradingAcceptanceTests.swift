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
            try BinanceStubPayload.klineResponse(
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
            BinanceStubPayload.klineEventJSON(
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
            try BinanceStubPayload.klineResponse(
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
            BinanceStubPayload.klineEventJSON(close: "100000.00")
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
            try BinanceStubPayload.klineResponse(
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
        firstSocket.sendMessage(BinanceStubPayload.klineEventJSON(close: "98000.00"))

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
        secondSocket.sendMessage(BinanceStubPayload.klineEventJSON(close: "99500.00"))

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
            try BinanceStubPayload.klineResponse(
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
        firstSocket.sendMessage(BinanceStubPayload.klineEventJSON(close: "100000.00"))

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

        firstSocket.sendMessage(BinanceStubPayload.klineEventJSON(close: "110000.00"))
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
            BinanceStubPayload.klineEventJSON(close: "120000.00")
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
            return try BinanceStubPayload.klineResponse(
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
            BinanceStubPayload.klineEventJSON(close: "96000.00")
        )
        await waitUntil {
            session.viewModel.connectionState == .connected
                && session.viewModel.candles.last?.close == 96_000
        }

        await session.viewModel.selectTimeframe(.oneHour)
        await waitUntil { socketFactory.createdTasks.count >= 2 }

        socketFactory.createdTasks[1].sendMessage(
            BinanceStubPayload.klineEventJSON(close: "103000.00")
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
}

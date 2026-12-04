[![CI-iOS](https://github.com/afsalkp007/LiveTradingApp/actions/workflows/CI-iOS.yml/badge.svg)](https://github.com/afsalkp007/LiveTradingApp/actions/workflows/CI-iOS.yml)
[![CI-macOS](https://github.com/afsalkp007/LiveTradingApp/actions/workflows/CI-macOS.yml/badge.svg)](https://github.com/afsalkp007/LiveTradingApp/actions/workflows/CI-macOS.yml)

# BTC / USD Live-Data Paper Trading Simulator

A modular iOS 17+ paper trading simulator for the **BTC/USD** spot market built with **SwiftUI**, **Swift Charts**, **SwiftData**, and a local **Swift Package (`LiveTradingKit`)** following Clean Architecture, strict Swift concurrency (`complete`), and Test-Driven Development.

## Overview

- **Live Market Data**: Fetches historical `BTCUSDT` OHLCV candlesticks across `1m`, `5m`, `15m`, `1H`, `4H`, and `1D` timeframes via Binance REST and streams real-time WebSocket price ticks and active candle updates with automatic exponential-backoff reconnection.
- **Offline Paper Trading Engine**: Initializes new accounts with `$10,000.00 USD` and `0.0000 BTC`, validates order sizing and balances before mutating state, pauses order execution when the stream drops, and executes deterministic `Decimal` Buy/Sell fills using the live WebSocket price.
- **Local Persistence & Portfolio Valuation**: Persists wallet balances and a newest-first trade ledger on disk with SwiftData while dynamically updating BTC valuation, total portfolio equity, and net PnL on every tick.

---

## Modules

### `LiveTradingKit` (`Packages/LiveTradingKit`)
- **`TradingLive`** *(iOS 17+ & macOS 14+)*: Core platform-agnostic business and presentation module organized into:
  - **Domain**: `TradingEngine` / `PaperTradingEngine`, `OrderQuoteCalculator`, `TradingModels` (`WalletBalance`, `ExecutedTrade`, `PortfolioSummary`), `MarketModels` (`Candle`, `Timeframe`, `MarketTick`, `StreamConnectionState`), and `Decimal+Rounding`.
  - **Networking**: `HTTPClient` / `URLSessionHTTPClient`, `MarketEndpoint`, `RemoteKlineLoader`, `RetryingKlineLoader` (decorator with `Clock<Duration>`), `BinanceLiveMarketStream`, and `WebSocketTaskFactory` / `WebSocketTasking`.
  - **Persistence**: `TradingStore`, `SwiftDataTradingStore`, and `InMemoryTradingStore`.
  - **Presentation**: `TradingTerminalViewModel`, `TradingOrderPresenter`, `TradingErrorMapper`, `TradingFormatters`, and localized `TradingStrings`.
- **`TradingUI`** *(iOS 17+)*: SwiftUI and Swift Charts interface components (`TradingTerminalView`, `CandlestickChartView`, `OrderTicketView`, `PortfolioSummaryCard`, `TradeLedgerView`, `TradingTheme`).
- **Package Test Targets**: `TradingLiveTests` (unit & localization tests), `TradingCacheIntegrationTests` (isolated SwiftData persistence tests), and `TradingAPIEndToEndTests` (live Binance REST & WebSocket contract verification).

### `LiveTradingApp` (`LiveTradingApp.xcodeproj`)
- **`LiveTradingApp`**: Composition root (`MyApp`, `AppComposer`, `AppLaunchExperienceView`) connecting networking, persistence, engine, and SwiftUI views.
- **`LiveTradingAppTests`**: Full-stack acceptance tests (`LiveTradingAcceptanceTests`) hosted through `AppComposer` plus composition integration tests (`LiveTradingUIIntegrationTests`).
- **`LiveTradingUISnapshotTests`**: Deterministic UI snapshot suite (`TradingTerminalSnapshotTests`) verifying light/dark themes, Dynamic Type (`AX3`), portrait/landscape/unfolded layouts, error states, and order validation states.

---

## Flowchart

![Paper Trading Flowchart](docs/diagrams/trading_flowchart.png)

## Model Specs

### Candle

| Property    | Type      |
|-------------|-----------|
| `openTime`  | `Date`    |
| `closeTime` | `Date`    |
| `open`      | `Decimal` |
| `high`      | `Decimal` |
| `low`       | `Decimal` |
| `close`     | `Decimal` |
| `volume`    | `Decimal` |
| `isClosed`  | `Bool`    |

### WalletBalance & ExecutedTrade

| Model            | Property            | Type        |
|------------------|---------------------|-------------|
| `WalletBalance`  | `usdBalance`        | `Decimal`   |
| `WalletBalance`  | `btcBalance`        | `Decimal`   |
| `ExecutedTrade`  | `id`                | `UUID`      |
| `ExecutedTrade`  | `side`              | `TradeSide` |
| `ExecutedTrade`  | `btcQuantity`       | `Decimal`   |
| `ExecutedTrade`  | `executionPriceUSD` | `Decimal`   |
| `ExecutedTrade`  | `usdTotal`          | `Decimal`   |
| `ExecutedTrade`  | `executedAt`        | `Date`      |

### Payload Contracts

```
GET https://api.binance.com/api/v3/klines?symbol=BTCUSDT&interval=1m&limit=120

200 RESPONSE

[
  [
    1700000000000,
    "95000.00",
    "95200.00",
    "94900.00",
    "95100.50",
    "8.50000000",
    1700000059999
  ]
]
```

```
WSS wss://stream.binance.com:9443/ws/btcusdt@kline_1m

{
  "e": "kline",
  "E": 1700000010000,
  "s": "BTCUSDT",
  "k": {
    "t": 1700000000000,
    "T": 1700000059999,
    "o": "95000.00",
    "c": "95123.45",
    "h": "95200.00",
    "l": "94950.00",
    "v": "4.25000000",
    "x": false
  }
}
```

---

## App Architecture

![App Architecture](docs/diagrams/architecture.png)

---

## Screenshots

| Dark Mode (Live) | Light Mode (Live) | iPhone Duo (Cover) | iPhone Duo (Two-Pane Split) |
|---|---|---|---|
| ![Dark Mode](docs/screenshots/sim_portrait_dark.png) | ![Light Mode](docs/screenshots/sim_portrait_light.png) | ![iPhone Duo Cover](docs/screenshots/sim_iphone_duo_cover.png) | ![iPhone Duo Split](LiveTradingUISnapshotTests/snapshots/terminal_iphone_duo_dark.png) |

---

## Build & Run Locally

### Requirements
- Xcode 16+ (verified on Xcode 27.2)
- iOS 17.0+ Simulator runtime (e.g. `iPhone 17`)

### Run the App
1. Clone the repository and open `LiveTradingApp.xcodeproj`.
2. Select the `LiveTradingApp` scheme and an iOS Simulator (e.g., `iPhone 17`, `iPhone 18 Pro`, or `iPhone Duo`), then press **Run (`⌘R`)**.

### Run All Tests
1. Select the desired scheme in Xcode and press **Test (`⌘U`)**:
   - **`CI_iOS`**: Runs the full offline iOS suite (`LiveTradingAppTests`, `LiveTradingUISnapshotTests`, `TradingLiveTests`, and `TradingCacheIntegrationTests`) on an iOS Simulator.
   - **`CI_macOS`**: Runs `TradingLiveTests` and `TradingCacheIntegrationTests` natively on macOS.
   - **`LiveTradingKit`** / **`TradingCacheIntegrationTests`** / **`TradingAPIEndToEndTests`**: Runs the unit tests, standalone SwiftData cache integration tests, or live Binance API end-to-end tests individually.

# BTC / USD Live-Data Paper Trading Simulator (iOS)

A modular, production-minded iOS paper trading simulator for the **BTC/USD** spot market built with **SwiftUI**, **Swift Charts**, **SwiftData**, and a local **Swift Package Manager (`LiveTradingKit`)** following Clean Architecture, Dependency Inversion, and Test-Driven Development (TDD).

Historical candlesticks and real-time market ticks stream from Binance's public unauthenticated `BTCUSDT` REST & WebSocket APIs (formatted as **USD** throughout the UI), while every market order executes **100% offline** in a local `Decimal`-precision trading engine persisted on-device with SwiftData.

---

## Features

- **Live K-Line Candlestick Chart:** Loads historical `BTCUSDT` candles via Binance REST (`GET /api/v3/klines`) and updates the active candle in real time via WebSocket (`wss://stream.binance.com:9443/ws/btcusdt@kline_<interval>`), with timeframe switching (`1m`, `5m`, `15m`, `1H`, `4H`, `1D`) and interactive OHLC crosshair scrubbing.
- **Offline `Decimal` Trading Engine:** Starts at **$10,000.00 USD** and **0.0000 BTC**. Market Buy/Sell orders execute atomically at the exact live WebSocket price with zero network requests and strict `Decimal` rounding/balance validation.
- **On-Device Persistence:** Dual-wallet balances, dynamic total portfolio valuation (`USD + BTC × livePrice`), and a chronological trade ledger persist across app restarts via **SwiftData**.
- **Production Resilience:** Automatic exponential-backoff WebSocket reconnection and an explicit stale-price safety guard that pauses order execution with a visible status banner until live ticks resume.
- **Adaptive & Accessible iOS UI:**
  - Minimum deployment target **iOS 17.0+** (iOS only).
  - Full **Light & Dark Mode** semantic palette.
  - **Dynamic Type** scaling through `AX3` with `ViewThatFits` adaptive stacking.
  - **Portrait, Landscape, and iPhone Duo** responsive layouts (two-pane terminal on wide/unfolded and landscape viewports).
  - Custom App Icon and adaptive Launch Screen.

---

## Modular Architecture

Inspired by Clean Architecture and modular composition patterns, all domain, networking, persistence, presentation, and UI code lives in a local Swift Package (`Packages/LiveTradingKit`), while `LiveTradingApp` acts strictly as the **Composition Root**.

```mermaid
flowchart TD
    App["LiveTradingApp (Composition Root)<br/>AppComposer • AppIcon • LaunchScreen"]

    subgraph SPM ["Local Swift Package: LiveTradingKit"]
        UI["TradingUI<br/>SwiftUI Views • Swift Charts • Adaptive Layouts"]
        Pres["TradingPresentation<br/>@Observable ViewModels • USD/BTC Formatters"]
        Net["TradingNetworking<br/>URLSessionHTTPClient • RemoteKlineLoader • BinanceLiveMarketStream"]
        Pers["TradingPersistence<br/>SwiftDataTradingStore • InMemoryTradingStore"]
        Dom["TradingDomain (Pure Swift)<br/>PaperTradingEngine • Decimal Math • Entities • Protocols"]
    end

    App --> UI
    App --> Pres
    App --> Net
    App --> Pers
    App --> Dom

    UI --> Pres
    UI --> Dom
    Pres --> Dom
    Net --> Dom
    Pers --> Dom
```

### Module Breakdown

| Module | Responsibility | External Frameworks |
|---|---|---|
| `TradingDomain` | Pure business entities (`Candle`, `WalletBalance`, `ExecutedTrade`, `PortfolioSummary`), `Decimal` rounding, `PaperTradingEngine` actor, and boundary protocols (`KlineLoader`, `LiveMarketStream`, `TradingStore`). | Foundation only |
| `TradingNetworking` | Binance REST Klines client/mapper and `URLSessionWebSocketTask` stream with exponential-backoff reconnection. | Foundation |
| `TradingPersistence` | `SwiftDataTradingStore` (`@Model` records storing exact `Decimal` strings) + `InMemoryTradingStore`. | SwiftData |
| `TradingPresentation` | `@MainActor @Observable` `TradingTerminalViewModel`, live-candle merging, stale-price guardrails, and `en_US` USD/BTC formatters. | Observation |
| `TradingUI` | SwiftUI terminal (`TradingTerminalView`), Swift Charts candlesticks, portfolio card, order ticket, and chronological ledger. | SwiftUI, Charts |
| `LiveTradingApp` | `AppComposer` wiring production dependencies, `AppIcon`, and `LaunchBackground`/`LaunchLogo`. | SwiftUI |

---

## Market Data & Offline Order Flow

```mermaid
sequenceDiagram
    actor User
    participant UI as TradingUI
    participant VM as TradingTerminalViewModel
    participant REST as RemoteKlineLoader
    participant WS as BinanceLiveMarketStream
    participant Engine as PaperTradingEngine
    participant DB as SwiftDataTradingStore

    UI->>VM: startIfNeeded()
    VM->>Engine: loadState()
    Engine->>DB: loadAccountState()
    DB-->>VM: Wallet ($10,000 USD, 0 BTC) + Trades
    par Market Boot
        VM->>REST: GET /api/v3/klines?symbol=BTCUSDT
        REST-->>VM: Historical [Candle]
    and Live Stream
        VM->>WS: wss://stream.binance.com:9443/ws/btcusdt@kline_1m
        WS-->>VM: .stateChanged(.connected) + MarketTick
    end

    Note over VM: If WS disconnects, connectionState != .connected<br/>and Buy/Sell is paused with a Reconnecting banner.

    User->>UI: Tap Buy / Sell (USD or BTC)
    UI->>VM: submitOrder()
    VM->>Engine: executeOrder(side, quantity, livePriceUSD)
    Engine->>Engine: Validate balance & compute Decimal fill
    Engine->>DB: saveTradeExecution(wallet, trade)
    DB-->>VM: Persisted
    VM-->>UI: Updated Wallet, Portfolio Value & Ledger
```

---

## Screenshots

| Dark Mode (Live) | Light Mode (Live) | iPhone Duo (Cover) | iPhone Duo (Two-Pane Split) |
|---|---|---|---|
| ![Dark Mode](docs/screenshots/sim_portrait_dark.png) | ![Light Mode](docs/screenshots/sim_portrait_light.png) | ![iPhone Duo Cover](docs/screenshots/sim_iphone_duo_cover.png) | ![iPhone Duo Split](LiveTradingUISnapshotTests/snapshots/terminal_iphone_duo_dark.png) |

---

## Getting Started

### Prerequisites

- **macOS** with **Xcode 16+** (verified on Xcode 27.2)
- **iOS 17.0+** Simulator runtime

### Build & Run Locally

1. **Clone the repository:**
   ```bash
   git clone <repository-url>
   cd LiveTradingApp
   ```
2. **Open in Xcode:**
   ```bash
   open LiveTradingApp.xcodeproj
   ```
3. **Select an iOS Simulator** (e.g., `iPhone 17`, `iPhone 18 Pro`, or `iPhone Duo`) and press **Run (`⌘R`)**.

> **Running on a Physical Device (No Signing Credentials Committed):**
> Signing settings are excluded from version control via `Config/LocalSigning.xcconfig`.
> Copy the template and set your Apple Developer Team ID locally:
> ```bash
> cp Config/LocalSigning.xcconfig.template Config/LocalSigning.xcconfig
> ```
> Then edit `Config/LocalSigning.xcconfig` with your `DEVELOPMENT_TEAM` and custom `PRODUCT_BUNDLE_IDENTIFIER`.

### Running Tests

Run the local Swift Package unit & SwiftData persistence tests:

```bash
cd Packages/LiveTradingKit
xcodebuild -scheme LiveTradingKit-Package \
  -destination 'platform=iOS Simulator,name=iPhone 17' \
  test
```

Run the app integration & UI snapshot tests (Light/Dark, `AX3` Dynamic Type, Landscape, iPhone Duo):

```bash
xcodebuild -project LiveTradingApp.xcodeproj \
  -scheme LiveTradingApp \
  -destination 'platform=iOS Simulator,name=iPhone 17' \
  test
```

*(Regenerate the `.xcodeproj` from `project.yml` if needed with `xcodegen generate`.)*

# BTC / USD Live-Data Paper Trading Simulator

A modular iOS 17+ paper trading simulator for the **BTC/USD** spot market built with **SwiftUI**, **Swift Charts**, **SwiftData**, and a local **Swift Package (`LiveTradingKit`)** following Clean Architecture and Test-Driven Development.

---

## Live-Data Paper Trading Feature Specs

### Story: Trader views live market chart and executes offline paper trades

### Narrative #1

```
As an online trader
I want the app to load historical BTC/USD candlesticks and stream live price ticks
So I can monitor real-time market movement before executing a simulated trade
```

#### Scenarios (Acceptance criteria)

```
Given the trader has connectivity
 When the trader opens the trading terminal or switches timeframe
 Then the app should load historical BTCUSDT K-Lines from Binance REST API formatted as USD
  And subscribe to the live WebSocket kline stream to tick price and active candle in real time
```

```
Given the trader loses connectivity while streaming
 When the WebSocket stream drops
 Then the app should display a Reconnecting status banner
  And pause Buy/Sell order execution until the live stream resumes
  And automatically reconnect using exponential backoff
```

### Narrative #2

```
As a paper trader
I want to execute Buy and Sell market orders offline at the live WebSocket price
So I can simulate trading with my local $10,000 USD starting balance without network risk
```

#### Scenarios (Acceptance criteria)

```
Given the trader launches the app for the first time
 When the local store is empty
 Then the app should initialize the account with $10,000.00 USD and 0.0000 BTC
```

```
Given the live WebSocket stream is connected
  And the trader has sufficient balance
 When the trader taps Buy or Sell
 Then the app should capture the exact live WebSocket price
  And execute the market order locally using Decimal precision without network requests
  And update both wallets, total portfolio valuation, and the chronological trade ledger
  And persist the updated state in SwiftData across app restarts
```

---

## Use Cases

### Load Historical K-Lines From Remote Use Case

#### Data:
- Symbol (`BTCUSDT`), Timeframe (`1m`, `5m`, `15m`, `1h`, `4h`, `1d`), Limit

#### Primary course (happy path):
1. Execute "Load Historical K-Lines" command with above data.
2. System downloads candle array from Binance REST endpoint.
3. System validates HTTP 200 status and JSON structure.
4. System maps rows into chronological `Candle` models using `Decimal`.
5. System delivers historical candles.

#### Invalid data – error course (sad path):
1. System delivers invalid data error.

#### No connectivity – error course (sad path):
1. System delivers connectivity error.

---

### Stream Live Market Ticks Use Case

#### Data:
- Symbol (`btcusdt`), Timeframe

#### Primary course (happy path):
1. Execute "Stream Live Market Ticks" command with above data.
2. System opens WebSocket connection to `btcusdt@kline_<interval>`.
3. System delivers `.connected` state and incoming `MarketTick` updates.
4. System updates the active candle and live USD price in real time.

#### Disconnection course (sad path):
1. System emits `.reconnecting(attempt:)` state.
2. System pauses order execution until live ticks resume.
3. System reconnects automatically with exponential backoff.

---

### Execute Offline Market Order Use Case

#### Data:
- Side (`buy` | `sell`), Quantity (`USD` | `BTC`), Live WebSocket Price (`Decimal`)

#### Primary course (happy path):
1. Execute "Execute Order" command with above data.
2. System validates positive amount, live price, and sufficient wallet balance.
3. System computes atomic `Decimal` fill and updates USD and BTC wallets.
4. System appends `ExecutedTrade` record and saves to `SwiftDataTradingStore`.
5. System delivers updated wallet and trade ledger.

#### Validation / balance error course (sad path):
1. System rejects order without mutating wallet or persisted store.

---

### Load & Reset Local Paper Account Use Case

#### Primary course (happy path):
1. System fetches persisted `WalletRecord` and `TradeRecord` entries from SwiftData.
2. If empty, system seeds `$10,000.00 USD` and `0.0000 BTC`.
3. On reset confirmation, system restores initial balance and clears trade history.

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
- iOS 17.0+ Simulator runtime

### Run the App
1. Clone the repository and open `LiveTradingApp.xcodeproj`.
2. Select an iOS Simulator (e.g., `iPhone 17`, `iPhone 18 Pro`, or `iPhone Duo`) and press **Run (`⌘R`)**.

> **Physical Device Signing (Credentials Excluded):**
> Personal team identifiers are excluded via `Configurations/LocalSigning.xcconfig`.
> ```bash
> cp Configurations/LocalSigning.xcconfig.template Configurations/LocalSigning.xcconfig
> ```
> Set `DEVELOPMENT_TEAM` and `APP_BUNDLE_IDENTIFIER` inside `Configurations/LocalSigning.xcconfig` before running on hardware.

### Run All Tests

```bash
# Business logic & presentation tests on macOS (TradingDomain, TradingNetworking, TradingPersistence, TradingPresentation)
cd Packages/LiveTradingKit
xcodebuild clean build test \
  -scheme CI_macOS \
  CODE_SIGN_IDENTITY="" CODE_SIGNING_REQUIRED=NO \
  -sdk macosx \
  -destination 'platform=macOS' \
  -enableThreadSanitizer YES
cd ../..

# Full app, UI snapshot, and business-logic test suite on iOS Simulator
xcodebuild clean build test \
  -project LiveTradingApp.xcodeproj \
  -scheme CI_iOS \
  CODE_SIGN_IDENTITY="" CODE_SIGNING_REQUIRED=NO \
  -sdk iphonesimulator \
  -destination 'platform=iOS Simulator,name=iPhone 17' \
  -enableThreadSanitizer YES

# Live Binance REST & WebSocket End-to-End tests (requires live Binance access)
cd Packages/LiveTradingKit
xcodebuild test \
  -scheme TradingAPIEndToEndTests \
  CODE_SIGN_IDENTITY="" CODE_SIGNING_REQUIRED=NO \
  -sdk macosx \
  -destination 'platform=macOS'
cd ../..
```

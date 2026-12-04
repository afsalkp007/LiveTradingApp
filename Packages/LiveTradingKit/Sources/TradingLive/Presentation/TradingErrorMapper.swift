import Foundation

/// Maps domain and transport failures into user-facing localized copy.
enum TradingErrorMapper {
    static func message(for error: KlineLoadFailure) -> String {
        switch error {
        case .invalidRequest:
            return TradingStrings.historyInvalidRequestError
        case .connectivity:
            return TradingStrings.historyConnectivityError
        case .invalidData:
            return TradingStrings.historyInvalidDataError
        case .unacceptableStatus(429):
            return TradingStrings.historyRateLimitError
        case .unacceptableStatus(451):
            return TradingStrings.historyRegionRestrictedError
        case .unacceptableStatus(let code) where (500...599).contains(code):
            return TradingStrings.historyServerUnavailableError
        case .unacceptableStatus(let code):
            return TradingStrings.unacceptableStatusError(code: code)
        }
    }

    static func message(for error: TradingEngineError) -> String {
        switch error {
        case .invalidOrderAmount: return TradingStrings.engineInvalidAmountError
        case .invalidMarketPrice: return TradingStrings.engineInvalidPriceError
        case .orderAmountTooSmall: return TradingStrings.engineAmountTooSmallError
        case .insufficientUSDBalance: return TradingStrings.engineInsufficientUSDError
        case .insufficientBTCBalance: return TradingStrings.engineInsufficientBTCError
        }
    }
}


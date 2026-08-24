import Foundation

/// Normalized quote returned by every provider
struct StockQuote: Sendable {
    let price: Double
    let previousClose: Double
    let high: Double
    let low: Double
    let open: Double
    let timestamp: Date
    let isExtendedHours: Bool
}

/// Errors common to all providers
enum StockQuoteProviderError: Error, Sendable {
    case missingAPIKey
    case invalidURL
    case invalidSymbol(String)
    case httpError(statusCode: Int, body: String?)
    case decodingError(String)
    case providerError(provider: String, message: String)
    case unsupported(String)
}

extension StockQuoteProviderError: LocalizedError {
    var errorDescription: String? {
        switch self {
        case .missingAPIKey:
            return "API key required"
        case .invalidURL:
            return "Invalid API request URL"
        case .invalidSymbol(let symbol):
            return "Invalid symbol: \(symbol)"
        case .httpError(let statusCode, let body):
            let trimmed = body?.trimmingCharacters(in: .whitespacesAndNewlines)
            if let trimmed, !trimmed.isEmpty {
                return "HTTP \(statusCode): \(trimmed)"
            }
            return "HTTP \(statusCode)"
        case .decodingError(let detail):
            return "Decoding failed: \(detail)"
        case .providerError(let provider, let message):
            return "\(provider): \(message)"
        case .unsupported(let detail):
            return detail
        }
    }
}

/// Unified interface that every stock-price API implements
protocol StockQuoteProvider: Sendable {
    /// Human-readable name shown in the UI
    var displayName: String { get }

    /// Whether this provider needs an API key
    var requiresAPIKey: Bool { get }

    /// Short hint for the key field (e.g. "Get a free key at finnhub.io")
    var apiKeyHint: String { get }

    /// Whether this provider supports extended-hours data
    var supportsExtendedHours: Bool { get }

    /// Fetch quotes for the given tickers
    func fetchQuotes(tickers: [String]) async throws -> [String: StockQuote]
}

/// Identifies the selected provider and persists across launches
enum StockQuoteProviderType: String, CaseIterable, Identifiable, Sendable, Hashable {
    case finnhub = "Finnhub"
    case twelveData = "TwelveData"
    case yahooFinance = "YahooFinance"
    case alpaca = "Alpaca"

    var id: String { rawValue }

    var label: String {
        switch self {
        case .finnhub: return "Finnhub"
        case .twelveData: return "Twelve Data"
        case .yahooFinance: return "Yahoo Finance"
        case .alpaca: return "Alpaca"
        }
    }

    var subtitle: String {
        switch self {
        case .finnhub: return "Regular hours only"
        case .twelveData: return "Extended hours (prepost)"
        case .yahooFinance: return "Free, unofficial"
        case .alpaca: return "24/5 (mixed real-time/delayed)"
        }
    }

    var requiresAPIKey: Bool {
        self != .yahooFinance
    }

    func makeProvider(apiKey: String) -> StockQuoteProvider {
        switch self {
        case .finnhub:
            return FinnhubProvider(apiKey: apiKey)
        case .twelveData:
            return TwelveDataProvider(apiKey: apiKey)
        case .yahooFinance:
            return YahooFinanceProvider()
        case .alpaca:
            return AlpacaProvider(apiKey: apiKey)
        }
    }
}

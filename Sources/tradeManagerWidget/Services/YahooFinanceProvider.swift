import Foundation

/// Yahoo Finance chart API (unofficial) — includes pre/post-market data, no API key required
struct YahooFinanceProvider: StockQuoteProvider {
    var displayName: String { "Yahoo Finance" }
    var requiresAPIKey: Bool { false }
    var apiKeyHint: String { "No API key required (unofficial)" }
    var supportsExtendedHours: Bool { true }

    private let baseURL = "https://query1.finance.yahoo.com/v8/finance/chart"

    func fetchQuotes(tickers: [String]) async throws -> [String: StockQuote] {
        let cleaned = tickers
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines).uppercased() }
            .filter { !$0.isEmpty }
        guard !cleaned.isEmpty else { return [:] }

        return try await withThrowingTaskGroup(of: (String, StockQuote?).self) { group in
            for ticker in cleaned {
                group.addTask {
                    let quote = try? await fetchSingle(symbol: ticker)
                    return (ticker, quote)
                }
            }
            var results: [String: StockQuote] = [:]
            for try await (ticker, quote) in group {
                if let quote { results[ticker] = quote }
            }
            return results
        }
    }

    private func fetchSingle(symbol: String) async throws -> StockQuote {
        var components = URLComponents(string: "\(baseURL)/\(symbol)")
        components?.queryItems = [
            URLQueryItem(name: "interval", value: "1d"),
            URLQueryItem(name: "range", value: "1d"),
            URLQueryItem(name: "includePrePost", value: "true"),
        ]
        guard let url = components?.url else {
            throw StockQuoteProviderError.invalidURL
        }

        var request = URLRequest(url: url)
        request.timeoutInterval = 15
        request.setValue("Mozilla/5.0", forHTTPHeaderField: "User-Agent")

        let (data, response) = try await URLSession.shared.data(for: request)
        if let http = response as? HTTPURLResponse, http.statusCode >= 400 {
            throw StockQuoteProviderError.httpError(
                statusCode: http.statusCode,
                body: String(data: data, encoding: .utf8)
            )
        }

        let decoded = try JSONDecoder().decode(YahooChartResponse.self, from: data)
        guard let result = decoded.chart.result?.first,
              let meta = result.meta else {
            throw StockQuoteProviderError.invalidSymbol(symbol)
        }

        let price = meta.regularMarketPrice ?? 0
        let prePost = meta.preMarketPrice ?? meta.postMarketPrice
        let currentPrice = prePost ?? price
        let isExtended = prePost != nil

        guard currentPrice > 0 else {
            throw StockQuoteProviderError.invalidSymbol(symbol)
        }

        return StockQuote(
            price: currentPrice,
            previousClose: meta.chartPreviousClose ?? meta.previousClose ?? 0,
            high: meta.regularMarketDayHigh ?? 0,
            low: meta.regularMarketDayLow ?? 0,
            open: meta.regularMarketOpen ?? 0,
            timestamp: Date(),
            isExtendedHours: isExtended
        )
    }
}

// MARK: - Yahoo Chart JSON structures

private struct YahooChartResponse: Decodable {
    let chart: YahooChart
}

private struct YahooChart: Decodable {
    let result: [YahooChartResult]?
}

private struct YahooChartResult: Decodable {
    let meta: YahooChartMeta?
}

private struct YahooChartMeta: Decodable {
    let regularMarketPrice: Double?
    let previousClose: Double?
    let chartPreviousClose: Double?
    let regularMarketDayHigh: Double?
    let regularMarketDayLow: Double?
    let regularMarketOpen: Double?
    let preMarketPrice: Double?
    let postMarketPrice: Double?
}

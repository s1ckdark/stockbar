import Foundation

/// Yahoo Finance chart API (unofficial) — includes pre/post-market data, no API key required
struct YahooFinanceProvider: StockQuoteProvider {
    private let session: URLSession
    private let baseURL: URL

    var displayName: String { "Yahoo Finance" }
    var requiresAPIKey: Bool { false }
    var apiKeyHint: String { "No API key required (unofficial)" }
    var supportsExtendedHours: Bool { true }

    init(
        session: URLSession = .shared,
        baseURL: URL = URL(string: "https://query1.finance.yahoo.com/v8/finance/chart")!
    ) {
        self.session = session
        self.baseURL = baseURL
    }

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
        var components = URLComponents(
            url: baseURL.appendingPathComponent(symbol),
            resolvingAgainstBaseURL: false
        )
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

        let (data, response) = try await session.data(for: request)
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

        let candidates = [
            YahooPriceCandidate(
                price: meta.regularMarketPrice,
                timestamp: meta.regularMarketTime,
                isExtendedHours: false
            ),
            YahooPriceCandidate(
                price: meta.preMarketPrice,
                timestamp: meta.preMarketTime,
                isExtendedHours: true
            ),
            YahooPriceCandidate(
                price: meta.postMarketPrice,
                timestamp: meta.postMarketTime,
                isExtendedHours: true
            ),
        ].compactMap { $0.validated }
        guard let current = candidates.max(by: { $0.timestamp < $1.timestamp }) else {
            throw StockQuoteProviderError.invalidSymbol(symbol)
        }

        return StockQuote(
            price: current.price,
            previousClose: meta.chartPreviousClose ?? meta.previousClose ?? 0,
            high: meta.regularMarketDayHigh ?? 0,
            low: meta.regularMarketDayLow ?? 0,
            open: meta.regularMarketOpen ?? 0,
            timestamp: Date(timeIntervalSince1970: TimeInterval(current.timestamp)),
            isExtendedHours: current.isExtendedHours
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
    let regularMarketTime: Int?
    let previousClose: Double?
    let chartPreviousClose: Double?
    let regularMarketDayHigh: Double?
    let regularMarketDayLow: Double?
    let regularMarketOpen: Double?
    let preMarketPrice: Double?
    let preMarketTime: Int?
    let postMarketPrice: Double?
    let postMarketTime: Int?
}

private struct YahooPriceCandidate {
    let price: Double?
    let timestamp: Int?
    let isExtendedHours: Bool

    var validated: (price: Double, timestamp: Int, isExtendedHours: Bool)? {
        guard let price, price > 0, let timestamp, timestamp > 0 else { return nil }
        return (price, timestamp, isExtendedHours)
    }
}

import Foundation

/// Alpaca Markets Data API — 24/5 coverage (overnight + pre/post-market)
/// API key format: "KEY_ID:SECRET_KEY" (both parts needed)
struct AlpacaProvider: StockQuoteProvider {
    let apiKey: String

    var displayName: String { "Alpaca" }
    var requiresAPIKey: Bool { true }
    var apiKeyHint: String { "Enter as KEY_ID:SECRET_KEY — get free keys at alpaca.markets" }
    var supportsExtendedHours: Bool { true }

    private let baseURL = "https://data.alpaca.markets/v2/stocks"

    init(apiKey: String) {
        self.apiKey = apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var keyID: String {
        let parts = apiKey.split(separator: ":", maxSplits: 1)
        return parts.first.map(String.init) ?? ""
    }

    private var secretKey: String {
        let parts = apiKey.split(separator: ":", maxSplits: 1)
        return parts.count > 1 ? String(parts[1]) : ""
    }

    func fetchQuotes(tickers: [String]) async throws -> [String: StockQuote] {
        let cleaned = tickers
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines).uppercased() }
            .filter { !$0.isEmpty }
        guard !cleaned.isEmpty else { return [:] }
        guard !keyID.isEmpty, !secretKey.isEmpty else {
            throw StockQuoteProviderError.missingAPIKey
        }

        // Alpaca snapshot endpoint supports multiple symbols
        let symbols = cleaned.joined(separator: ",")
        var components = URLComponents(string: "\(baseURL)/snapshots")
        components?.queryItems = [
            URLQueryItem(name: "symbols", value: symbols),
            URLQueryItem(name: "feed", value: "iex"),
        ]
        guard let url = components?.url else {
            throw StockQuoteProviderError.invalidURL
        }

        var request = URLRequest(url: url)
        request.timeoutInterval = 15
        request.setValue(keyID, forHTTPHeaderField: "APCA-API-KEY-ID")
        request.setValue(secretKey, forHTTPHeaderField: "APCA-API-SECRET-KEY")

        let (data, response) = try await URLSession.shared.data(for: request)
        if let http = response as? HTTPURLResponse, http.statusCode >= 400 {
            throw StockQuoteProviderError.httpError(
                statusCode: http.statusCode,
                body: String(data: data, encoding: .utf8)
            )
        }

        let snapshots = try JSONDecoder().decode(
            [String: AlpacaSnapshot].self, from: data
        )

        var results: [String: StockQuote] = [:]
        for (symbol, snapshot) in snapshots {
            let trade = snapshot.latestTrade
            let bar = snapshot.dailyBar
            let prevBar = snapshot.prevDailyBar

            let price = trade?.p ?? bar?.c ?? 0
            guard price > 0 else { continue }

            let isExtended: Bool = {
                guard let conditions = trade?.c else { return false }
                // Alpaca condition codes for extended hours: "T" = form-T (extended)
                return conditions.contains("T")
            }()

            results[symbol.uppercased()] = StockQuote(
                price: price,
                previousClose: prevBar?.c ?? 0,
                high: bar?.h ?? 0,
                low: bar?.l ?? 0,
                open: bar?.o ?? 0,
                timestamp: trade?.t.flatMap { parseISO8601($0) } ?? Date(),
                isExtendedHours: isExtended
            )
        }
        return results
    }

    private func parseISO8601(_ string: String) -> Date? {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return formatter.date(from: string) ?? ISO8601DateFormatter().date(from: string)
    }
}

// MARK: - Alpaca JSON structures

private struct AlpacaSnapshot: Decodable {
    let latestTrade: AlpacaTrade?
    let dailyBar: AlpacaBar?
    let prevDailyBar: AlpacaBar?
}

private struct AlpacaTrade: Decodable {
    let p: Double   // price
    let s: Int?     // size
    let t: String?  // timestamp
    let c: [String]? // conditions
}

private struct AlpacaBar: Decodable {
    let o: Double   // open
    let h: Double   // high
    let l: Double   // low
    let c: Double   // close
    let v: Int?     // volume
}

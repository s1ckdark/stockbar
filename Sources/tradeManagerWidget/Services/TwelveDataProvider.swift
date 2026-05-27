import Foundation

/// Twelve Data `/quote?prepost=true` — extended hours (7 AM–8 PM ET)
struct TwelveDataProvider: StockQuoteProvider {
    let apiKey: String

    var displayName: String { "Twelve Data" }
    var requiresAPIKey: Bool { true }
    var apiKeyHint: String { "Get a key at twelvedata.com (Pro plan for real-time extended hours)" }
    var supportsExtendedHours: Bool { true }

    private let baseURL = "https://api.twelvedata.com"

    init(apiKey: String) {
        self.apiKey = apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    func fetchQuotes(tickers: [String]) async throws -> [String: StockQuote] {
        let cleaned = tickers
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines).uppercased() }
            .filter { !$0.isEmpty }
        guard !cleaned.isEmpty else { return [:] }
        guard !apiKey.isEmpty else { throw StockQuoteProviderError.missingAPIKey }

        // Twelve Data supports comma-separated symbols in a single call
        let symbols = cleaned.joined(separator: ",")
        var components = URLComponents(string: "\(baseURL)/quote")
        components?.queryItems = [
            URLQueryItem(name: "symbol", value: symbols),
            URLQueryItem(name: "prepost", value: "true"),
            URLQueryItem(name: "apikey", value: apiKey),
        ]
        guard let url = components?.url else {
            throw StockQuoteProviderError.invalidURL
        }

        var request = URLRequest(url: url)
        request.timeoutInterval = 15

        let (data, response) = try await URLSession.shared.data(for: request)
        if let http = response as? HTTPURLResponse, http.statusCode >= 400 {
            throw StockQuoteProviderError.httpError(
                statusCode: http.statusCode,
                body: String(data: data, encoding: .utf8)
            )
        }

        // Single symbol → object, multiple → array
        if cleaned.count == 1 {
            let raw = try JSONDecoder().decode(TwelveDataRawQuote.self, from: data)
            guard let quote = raw.toStockQuote() else { return [:] }
            return [cleaned[0]: quote]
        } else {
            let rawArray = try JSONDecoder().decode([TwelveDataRawQuote].self, from: data)
            var results: [String: StockQuote] = [:]
            for raw in rawArray {
                if let symbol = raw.symbol?.uppercased(), let quote = raw.toStockQuote() {
                    results[symbol] = quote
                }
            }
            return results
        }
    }
}

private struct TwelveDataRawQuote: Decodable {
    let symbol: String?
    let open: String?
    let high: String?
    let low: String?
    let close: String?
    let previous_close: String?
    let timestamp: Int?
    let is_extended_hours: Bool?

    func toStockQuote() -> StockQuote? {
        guard let closeVal = close.flatMap(Double.init), closeVal > 0 else { return nil }
        return StockQuote(
            price: closeVal,
            previousClose: previous_close.flatMap(Double.init) ?? 0,
            high: high.flatMap(Double.init) ?? 0,
            low: low.flatMap(Double.init) ?? 0,
            open: open.flatMap(Double.init) ?? 0,
            timestamp: timestamp.map { Date(timeIntervalSince1970: TimeInterval($0)) } ?? Date(),
            isExtendedHours: is_extended_hours ?? false
        )
    }
}

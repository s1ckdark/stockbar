import Foundation

/// Finnhub REST `/quote` — regular-hours only
struct FinnhubProvider: StockQuoteProvider {
    let apiKey: String

    var displayName: String { "Finnhub" }
    var requiresAPIKey: Bool { true }
    var apiKeyHint: String { "Get a free key at finnhub.io" }
    var supportsExtendedHours: Bool { false }

    private let baseURL = "https://finnhub.io/api/v1"

    init(apiKey: String) {
        self.apiKey = apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    func fetchQuotes(tickers: [String]) async throws -> [String: StockQuote] {
        let cleaned = tickers
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines).uppercased() }
            .filter { !$0.isEmpty }
        guard !cleaned.isEmpty else { return [:] }
        guard !apiKey.isEmpty else { throw StockQuoteProviderError.missingAPIKey }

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
        var components = URLComponents(string: "\(baseURL)/quote")
        components?.queryItems = [
            URLQueryItem(name: "symbol", value: symbol),
            URLQueryItem(name: "token", value: apiKey),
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

        let raw = try JSONDecoder().decode(FinnhubRawQuote.self, from: data)
        guard raw.c > 0 else {
            throw StockQuoteProviderError.invalidSymbol(symbol)
        }

        return StockQuote(
            price: raw.c,
            previousClose: raw.pc,
            high: raw.h,
            low: raw.l,
            open: raw.o,
            timestamp: Date(timeIntervalSince1970: TimeInterval(raw.t)),
            isExtendedHours: false
        )
    }
}

private struct FinnhubRawQuote: Decodable {
    let c: Double   // current price
    let h: Double   // high
    let l: Double   // low
    let o: Double   // open
    let pc: Double  // previous close
    let t: Int      // timestamp
}

import Foundation

/// Twelve Data `/quote?prepost=true` — extended hours (7 AM–8 PM ET)
struct TwelveDataProvider: StockQuoteProvider {
    let apiKey: String
    private let session: URLSession
    private let baseURL: URL

    var displayName: String { "Twelve Data" }
    var requiresAPIKey: Bool { true }
    var apiKeyHint: String { "Get a key at twelvedata.com (Pro plan for real-time extended hours)" }
    var supportsExtendedHours: Bool { true }

    init(
        apiKey: String,
        session: URLSession = .shared,
        baseURL: URL = URL(string: "https://api.twelvedata.com")!
    ) {
        self.apiKey = apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
        self.session = session
        self.baseURL = baseURL
    }

    func fetchQuotes(tickers: [String]) async throws -> [String: StockQuote] {
        let cleaned = tickers
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines).uppercased() }
            .filter { !$0.isEmpty }
        guard !cleaned.isEmpty else { return [:] }
        guard !apiKey.isEmpty else { throw StockQuoteProviderError.missingAPIKey }

        // Twelve Data supports comma-separated symbols in a single call
        let symbols = cleaned.joined(separator: ",")
        var components = URLComponents(
            url: baseURL.appendingPathComponent("quote"),
            resolvingAgainstBaseURL: false
        )
        components?.queryItems = [
            URLQueryItem(name: "symbol", value: symbols),
            URLQueryItem(name: "interval", value: "1min"),
            URLQueryItem(name: "prepost", value: "true"),
            URLQueryItem(name: "apikey", value: apiKey),
        ]
        guard let url = components?.url else {
            throw StockQuoteProviderError.invalidURL
        }

        var request = URLRequest(url: url)
        request.timeoutInterval = 15

        let (data, response) = try await session.data(for: request)
        if let http = response as? HTTPURLResponse, http.statusCode >= 400 {
            throw StockQuoteProviderError.httpError(
                statusCode: http.statusCode,
                body: String(data: data, encoding: .utf8)
            )
        }

        let decoder = JSONDecoder()
        if let apiError = try? decoder.decode(TwelveDataAPIError.self, from: data),
           apiError.status == "error" {
            throw StockQuoteProviderError.providerError(
                provider: displayName,
                message: apiError.message ?? "Request failed"
            )
        }

        // Single symbol → quote object, multiple symbols → object keyed by symbol.
        if cleaned.count == 1 {
            let raw = try decoder.decode(TwelveDataRawQuote.self, from: data)
            guard let quote = raw.toStockQuote() else { return [:] }
            return [cleaned[0]: quote]
        } else {
            let rawBySymbol = try decoder.decode([String: TwelveDataRawQuote].self, from: data)
            var results: [String: StockQuote] = [:]
            var firstErrorMessage: String?
            for (responseSymbol, raw) in rawBySymbol {
                if let message = raw.message, firstErrorMessage == nil {
                    firstErrorMessage = message
                }
                if let quote = raw.toStockQuote() {
                    let symbol = raw.symbol?.uppercased() ?? responseSymbol.uppercased()
                    results[symbol] = quote
                }
            }
            if results.isEmpty, let firstErrorMessage {
                throw StockQuoteProviderError.providerError(
                    provider: displayName,
                    message: firstErrorMessage
                )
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
    let extended_price: String?
    let extended_timestamp: Int?
    let is_extended_hours: Bool?
    let message: String?

    func toStockQuote() -> StockQuote? {
        let regularPrice = close.flatMap(Double.init)
        let extendedPrice = extended_price.flatMap(Double.init).flatMap { $0 > 0 ? $0 : nil }
        guard let price = extendedPrice ?? regularPrice, price > 0 else { return nil }
        let isExtended = extendedPrice != nil || is_extended_hours == true
        return StockQuote(
            price: price,
            previousClose: previous_close.flatMap(Double.init) ?? 0,
            high: high.flatMap(Double.init) ?? 0,
            low: low.flatMap(Double.init) ?? 0,
            open: open.flatMap(Double.init) ?? 0,
            timestamp: (isExtended ? extended_timestamp : nil)
                .map { Date(timeIntervalSince1970: TimeInterval($0)) }
                ?? timestamp.map { Date(timeIntervalSince1970: TimeInterval($0)) }
                ?? Date(),
            isExtendedHours: isExtended
        )
    }
}

private struct TwelveDataAPIError: Decodable {
    let status: String?
    let message: String?
}

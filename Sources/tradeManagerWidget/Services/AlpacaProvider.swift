import Foundation

/// Alpaca Markets Data API — 24/5 coverage (overnight + pre/post-market)
/// API key format: "KEY_ID:SECRET_KEY" (both parts needed)
struct AlpacaProvider: StockQuoteProvider {
    let apiKey: String
    private let session: URLSession
    private let baseURL: URL
    private let now: @Sendable () -> Date

    var displayName: String { "Alpaca" }
    var requiresAPIKey: Bool { true }
    var apiKeyHint: String {
        "Enter KEY_ID:SECRET_KEY — free tier mixes real-time and delayed market feeds"
    }
    var supportsExtendedHours: Bool { true }

    init(
        apiKey: String,
        session: URLSession = .shared,
        baseURL: URL = URL(string: "https://data.alpaca.markets/v2/stocks")!,
        now: @escaping @Sendable () -> Date = Date.init
    ) {
        self.apiKey = apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
        self.session = session
        self.baseURL = baseURL
        self.now = now
    }

    private var keyID: String {
        let parts = apiKey.split(separator: ":", maxSplits: 1)
        return parts.first
            .map(String.init)?
            .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
    }

    private var secretKey: String {
        let parts = apiKey.split(separator: ":", maxSplits: 1)
        return parts.count > 1
            ? String(parts[1]).trimmingCharacters(in: .whitespacesAndNewlines)
            : ""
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
        let feed = Self.marketDataFeed(at: now())
        var components = URLComponents(
            url: baseURL.appendingPathComponent("snapshots"),
            resolvingAgainstBaseURL: false
        )
        components?.queryItems = [
            URLQueryItem(name: "symbols", value: symbols),
            URLQueryItem(name: "feed", value: feed),
        ]
        guard let url = components?.url else {
            throw StockQuoteProviderError.invalidURL
        }

        var request = URLRequest(url: url)
        request.timeoutInterval = 15
        request.setValue(keyID, forHTTPHeaderField: "APCA-API-KEY-ID")
        request.setValue(secretKey, forHTTPHeaderField: "APCA-API-SECRET-KEY")

        let (data, response) = try await session.data(for: request)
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
            let quote = snapshot.latestQuote
            let bar = snapshot.dailyBar
            let prevBar = snapshot.prevDailyBar

            let indicativePrice = quote?.midpoint
            let usesIndicativePrice = feed == "overnight" && indicativePrice != nil
            let price = (usesIndicativePrice ? indicativePrice : nil) ?? trade?.p ?? bar?.c ?? 0
            guard price > 0 else { continue }

            let conditions = trade?.c ?? []
            let isExtended = feed != "iex"
                || conditions.contains("T")
                || conditions.contains("U")
            let timestampText = usesIndicativePrice ? quote?.t : trade?.t

            results[symbol.uppercased()] = StockQuote(
                price: price,
                previousClose: prevBar?.c ?? 0,
                high: bar?.h ?? 0,
                low: bar?.l ?? 0,
                open: bar?.o ?? 0,
                timestamp: timestampText.flatMap { parseISO8601($0) } ?? Date(),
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

    static func isOvernightSession(at date: Date) -> Bool {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "America/New_York")!
        let weekday = calendar.component(.weekday, from: date)
        let hour = calendar.component(.hour, from: date)

        switch weekday {
        case 1: return hour >= 20
        case 2...5: return hour < 4 || hour >= 20
        case 6: return hour < 4
        default: return false
        }
    }

    static func marketDataFeed(at date: Date) -> String {
        if isOvernightSession(at: date) { return "overnight" }

        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "America/New_York")!
        let weekday = calendar.component(.weekday, from: date)
        let hour = calendar.component(.hour, from: date)
        let isWeekday = (2...6).contains(weekday)
        let needsFullMarketCoverage = (4..<8).contains(hour) || (17..<20).contains(hour)
        return isWeekday && needsFullMarketCoverage ? "delayed_sip" : "iex"
    }
}

// MARK: - Alpaca JSON structures

private struct AlpacaSnapshot: Decodable {
    let latestTrade: AlpacaTrade?
    let latestQuote: AlpacaQuote?
    let dailyBar: AlpacaBar?
    let prevDailyBar: AlpacaBar?
}

private struct AlpacaQuote: Decodable {
    let bp: Double?
    let ap: Double?
    let t: String?

    var midpoint: Double? {
        switch (bp, ap) {
        case let (bid?, ask?) where bid > 0 && ask > 0:
            return (bid + ask) / 2
        case let (bid?, _) where bid > 0:
            return bid
        case let (_, ask?) where ask > 0:
            return ask
        default:
            return nil
        }
    }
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

import Foundation
import XCTest
@testable import tradeManagerWidget

final class StockQuoteProviderTests: XCTestCase {
    func testTwelveDataDecodesBatchAndPrefersExtendedPrice() async throws {
        let stub = makeStubbedSession { request in
            let components = try XCTUnwrap(URLComponents(url: request.url!, resolvingAgainstBaseURL: false))
            let query = Dictionary(uniqueKeysWithValues: components.queryItems!.map { ($0.name, $0.value) })
            XCTAssertEqual(query["symbol"]!, "AAPL,MSFT")
            XCTAssertEqual(query["interval"]!, "1min")
            XCTAssertEqual(query["prepost"]!, "true")

            return response(
                for: request,
                json: """
                {
                  "AAPL": {
                    "symbol": "AAPL",
                    "open": "186.10",
                    "high": "188.20",
                    "low": "185.90",
                    "close": "187.50",
                    "previous_close": "186.00",
                    "timestamp": 1770000000,
                    "extended_price": "189.25",
                    "extended_timestamp": 1770003600
                  },
                  "MSFT": {
                    "symbol": "MSFT",
                    "open": "410.00",
                    "high": "415.00",
                    "low": "409.00",
                    "close": "414.00",
                    "previous_close": "408.00",
                    "timestamp": 1770000000
                  }
                }
                """
            )
        }
        let provider = TwelveDataProvider(
            apiKey: "test-key",
            session: stub.session,
            baseURL: stub.baseURL
        )

        let quotes = try await provider.fetchQuotes(tickers: ["aapl", "MSFT"])

        let apple = try XCTUnwrap(quotes["AAPL"])
        XCTAssertEqual(apple.price, 189.25, accuracy: 0.0001)
        XCTAssertTrue(apple.isExtendedHours)
        XCTAssertEqual(apple.timestamp, Date(timeIntervalSince1970: 1_770_003_600))

        let microsoft = try XCTUnwrap(quotes["MSFT"])
        XCTAssertEqual(microsoft.price, 414, accuracy: 0.0001)
        XCTAssertFalse(microsoft.isExtendedHours)
    }

    func testTwelveDataSurfacesAPIErrorReturnedWithHTTP200() async throws {
        let stub = makeStubbedSession { request in
            response(
                for: request,
                json: #"{"code":401,"message":"Invalid API key","status":"error"}"#
            )
        }
        let provider = TwelveDataProvider(
            apiKey: "bad-key",
            session: stub.session,
            baseURL: stub.baseURL
        )

        do {
            _ = try await provider.fetchQuotes(tickers: ["AAPL"])
            XCTFail("Expected the provider error to be surfaced")
        } catch {
            XCTAssertTrue(error.localizedDescription.contains("Invalid API key"))
        }
    }

    func testYahooSelectsMostRecentMarketPrice() async throws {
        let stub = makeStubbedSession { request in
            response(
                for: request,
                json: """
                {
                  "chart": {
                    "result": [{
                      "meta": {
                        "regularMarketPrice": 100,
                        "regularMarketTime": 300,
                        "chartPreviousClose": 98,
                        "regularMarketDayHigh": 103,
                        "regularMarketDayLow": 97,
                        "regularMarketOpen": 99,
                        "preMarketPrice": 101,
                        "preMarketTime": 100,
                        "postMarketPrice": 102,
                        "postMarketTime": 400
                      }
                    }],
                    "error": null
                  }
                }
                """
            )
        }
        let provider = YahooFinanceProvider(
            session: stub.session,
            baseURL: stub.baseURL.appendingPathComponent("chart")
        )

        let quotes = try await provider.fetchQuotes(tickers: ["AAPL"])

        let quote = try XCTUnwrap(quotes["AAPL"])
        XCTAssertEqual(quote.price, 102, accuracy: 0.0001)
        XCTAssertEqual(quote.timestamp, Date(timeIntervalSince1970: 400))
        XCTAssertTrue(quote.isExtendedHours)
    }

    func testAlpacaUsesOvernightFeedAndIndicativeQuoteMidpoint() async throws {
        let stub = makeStubbedSession { request in
            let components = try XCTUnwrap(URLComponents(url: request.url!, resolvingAgainstBaseURL: false))
            let query = Dictionary(uniqueKeysWithValues: components.queryItems!.map { ($0.name, $0.value) })
            XCTAssertEqual(query["feed"]!, "overnight")
            XCTAssertEqual(request.value(forHTTPHeaderField: "APCA-API-KEY-ID"), "key-id")
            XCTAssertEqual(request.value(forHTTPHeaderField: "APCA-API-SECRET-KEY"), "secret")

            return response(
                for: request,
                json: """
                {
                  "AAPL": {
                    "latestTrade": {"p": 99, "t": "2026-08-24T05:00:00Z", "c": []},
                    "latestQuote": {"bp": 100, "ap": 102, "t": "2026-08-24T05:01:00Z"},
                    "dailyBar": {"o": 98, "h": 103, "l": 97, "c": 100, "v": 1000},
                    "prevDailyBar": {"o": 96, "h": 100, "l": 95, "c": 97, "v": 900}
                  }
                }
                """
            )
        }
        let overnight = ISO8601DateFormatter().date(from: "2026-08-24T05:00:00Z")!
        let provider = AlpacaProvider(
            apiKey: " key-id : secret ",
            session: stub.session,
            baseURL: stub.baseURL.appendingPathComponent("stocks"),
            now: { overnight }
        )

        let quotes = try await provider.fetchQuotes(tickers: ["AAPL"])

        let quote = try XCTUnwrap(quotes["AAPL"])
        XCTAssertEqual(quote.price, 101, accuracy: 0.0001)
        XCTAssertTrue(quote.isExtendedHours)
        XCTAssertEqual(
            quote.timestamp,
            ISO8601DateFormatter().date(from: "2026-08-24T05:01:00Z")
        )
    }

    func testAlpacaUsesDelayedSIPOutsideIEXExtendedHours() {
        let formatter = ISO8601DateFormatter()
        let earlyPremarket = formatter.date(from: "2026-08-24T09:00:00Z")!
        let iexPremarket = formatter.date(from: "2026-08-24T12:30:00Z")!
        let lateAfterHours = formatter.date(from: "2026-08-24T22:00:00Z")!

        XCTAssertEqual(AlpacaProvider.marketDataFeed(at: earlyPremarket), "delayed_sip")
        XCTAssertEqual(AlpacaProvider.marketDataFeed(at: iexPremarket), "iex")
        XCTAssertEqual(AlpacaProvider.marketDataFeed(at: lateAfterHours), "delayed_sip")
    }
}

@MainActor
final class PortfolioViewModelProviderTests: XCTestCase {
    func testCredentialsAreMigratedAndKeptSeparateByProvider() {
        let suiteName = "PortfolioViewModelProviderTests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }
        defaults.set("legacy-finnhub-key", forKey: "finnhubApiKey")
        let credentials = InMemoryCredentialStore()

        let viewModel = PortfolioViewModel(
            userDefaults: defaults,
            credentialStore: credentials,
            startServices: false
        )

        XCTAssertEqual(viewModel.apiKey, "legacy-finnhub-key")
        XCTAssertNil(defaults.string(forKey: "finnhubApiKey"))

        viewModel.apiKey = "new-finnhub-key"
        viewModel.saveAPIKey()
        viewModel.selectedProviderType = .alpaca
        XCTAssertEqual(viewModel.apiKey, "")

        viewModel.apiKey = "alpaca-id:alpaca-secret"
        viewModel.saveAPIKey()
        viewModel.selectedProviderType = .finnhub
        XCTAssertEqual(viewModel.apiKey, "new-finnhub-key")

        viewModel.selectedProviderType = .alpaca
        XCTAssertEqual(viewModel.apiKey, "alpaca-id:alpaca-secret")
        XCTAssertEqual(credentials.values[.finnhub], "new-finnhub-key")
        XCTAssertEqual(credentials.values[.alpaca], "alpaca-id:alpaca-secret")
    }

    func testProviderChangeClearsQuotesAndOldRequestCannotPublish() async {
        let suiteName = "PortfolioViewModelProviderTests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let credentials = InMemoryCredentialStore(values: [.finnhub: "key"])
        let viewModel = PortfolioViewModel(
            userDefaults: defaults,
            credentialStore: credentials,
            startServices: false,
            providerFactory: { type, _ in
                DelayedQuoteProvider(
                    price: type == .finnhub ? 10 : 20,
                    delay: type == .finnhub ? .milliseconds(100) : .zero
                )
            }
        )
        viewModel.holdings = [Holding(ticker: "AAPL", shares: 1, costBasis: 1)]

        let oldRequest = Task { await viewModel.refreshQuotes() }
        try? await Task.sleep(for: .milliseconds(20))
        viewModel.selectedProviderType = .yahooFinance
        XCTAssertTrue(viewModel.priceByTicker.isEmpty)

        await viewModel.refreshQuotes()
        await oldRequest.value

        XCTAssertEqual(viewModel.priceByTicker["AAPL"], 20)
    }
}

private final class InMemoryCredentialStore: ProviderCredentialStoring {
    var values: [StockQuoteProviderType: String]

    init(values: [StockQuoteProviderType: String] = [:]) {
        self.values = values
    }

    func credential(for provider: StockQuoteProviderType) -> String? {
        values[provider]
    }

    func setCredential(_ credential: String, for provider: StockQuoteProviderType) throws {
        if credential.isEmpty {
            values.removeValue(forKey: provider)
        } else {
            values[provider] = credential
        }
    }
}

private struct DelayedQuoteProvider: StockQuoteProvider {
    let price: Double
    let delay: Duration

    var displayName: String { "Test" }
    var requiresAPIKey: Bool { false }
    var apiKeyHint: String { "" }
    var supportsExtendedHours: Bool { false }

    func fetchQuotes(tickers: [String]) async throws -> [String: StockQuote] {
        try await Task.sleep(for: delay)
        return Dictionary(uniqueKeysWithValues: tickers.map { ticker in
            (
                ticker,
                StockQuote(
                    price: price,
                    previousClose: price,
                    high: price,
                    low: price,
                    open: price,
                    timestamp: Date(),
                    isExtendedHours: false
                )
            )
        })
    }
}

private final class URLProtocolStub: URLProtocol, @unchecked Sendable {
    typealias Handler = (URLRequest) throws -> (HTTPURLResponse, Data)

    private static let lock = NSLock()
    nonisolated(unsafe) private static var handlers: [String: Handler] = [:]

    static func register(_ handler: @escaping Handler) -> URL {
        let identifier = UUID().uuidString.lowercased()
        lock.lock()
        handlers[identifier] = handler
        lock.unlock()
        return URL(string: "https://\(identifier).example.test")!
    }

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        guard let identifier = request.url?.host?.components(separatedBy: ".").first else {
            client?.urlProtocol(self, didFailWithError: URLError(.badServerResponse))
            return
        }
        Self.lock.lock()
        let handler = Self.handlers[identifier]
        Self.lock.unlock()
        guard let handler else {
            client?.urlProtocol(self, didFailWithError: URLError(.resourceUnavailable))
            return
        }

        do {
            let (response, data) = try handler(request)
            client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
            client?.urlProtocol(self, didLoad: data)
            client?.urlProtocolDidFinishLoading(self)
        } catch {
            client?.urlProtocol(self, didFailWithError: error)
        }
    }

    override func stopLoading() {}
}

private struct StubbedSession {
    let session: URLSession
    let baseURL: URL
}

private func makeStubbedSession(
    handler: @escaping (URLRequest) throws -> (HTTPURLResponse, Data)
) -> StubbedSession {
    let baseURL = URLProtocolStub.register(handler)
    let configuration = URLSessionConfiguration.ephemeral
    configuration.protocolClasses = [URLProtocolStub.self]
    return StubbedSession(
        session: URLSession(configuration: configuration),
        baseURL: baseURL
    )
}

private func response(for request: URLRequest, json: String) -> (HTTPURLResponse, Data) {
    let response = HTTPURLResponse(
        url: request.url!,
        statusCode: 200,
        httpVersion: nil,
        headerFields: ["Content-Type": "application/json"]
    )!
    return (response, Data(json.utf8))
}

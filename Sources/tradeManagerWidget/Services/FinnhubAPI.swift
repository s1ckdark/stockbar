import Foundation

struct FinnhubAPI {
    let apiKey: String
    private let baseURL = "https://finnhub.io/api/v1"

    init(apiKey: String) {
        self.apiKey = apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Fetches quotes for multiple tickers concurrently
    func fetchQuotes(tickers: [String]) async throws -> [String: FinnhubQuote] {
        let cleaned = tickers
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines).uppercased() }
            .filter { !$0.isEmpty }

        guard !cleaned.isEmpty else { return [:] }
        guard !apiKey.isEmpty else { throw FinnhubAPIError.missingAPIKey }

        // Fetch all quotes concurrently
        return try await withThrowingTaskGroup(of: (String, FinnhubQuote?).self) { group in
            for ticker in cleaned {
                group.addTask {
                    let quote = try? await self.fetchQuote(symbol: ticker)
                    return (ticker, quote)
                }
            }

            var results: [String: FinnhubQuote] = [:]
            for try await (ticker, quote) in group {
                if let quote {
                    results[ticker] = quote
                }
            }
            return results
        }
    }

    /// Fetches a single quote for a symbol
    private func fetchQuote(symbol: String) async throws -> FinnhubQuote {
        var components = URLComponents(string: "\(baseURL)/quote")
        components?.queryItems = [
            URLQueryItem(name: "symbol", value: symbol),
            URLQueryItem(name: "token", value: apiKey),
        ]

        guard let url = components?.url else {
            throw FinnhubAPIError.invalidURL
        }

        var request = URLRequest(url: url)
        request.timeoutInterval = 15

        let (data, response) = try await URLSession.shared.data(for: request)

        if let http = response as? HTTPURLResponse, http.statusCode >= 400 {
            let body = String(data: data, encoding: .utf8)
            throw FinnhubAPIError.httpError(statusCode: http.statusCode, body: body)
        }

        let quote = try JSONDecoder().decode(FinnhubQuote.self, from: data)

        // Finnhub returns c=0 for invalid symbols
        guard quote.c > 0 else {
            throw FinnhubAPIError.invalidSymbol(symbol)
        }

        return quote
    }
}

enum FinnhubAPIError: Error {
    case missingAPIKey
    case invalidURL
    case invalidSymbol(String)
    case httpError(statusCode: Int, body: String?)
}

extension FinnhubAPIError: LocalizedError {
    var errorDescription: String? {
        switch self {
        case .missingAPIKey:
            return "Finnhub API key required"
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
        }
    }
}

struct FinnhubQuote: Decodable {
    let c: Double   // Current price
    let h: Double   // High price of the day
    let l: Double   // Low price of the day
    let o: Double   // Open price of the day
    let pc: Double  // Previous close price
    let t: Int      // Timestamp
}

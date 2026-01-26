import Foundation

struct ExchangeRateAPI {
    private let baseURL = "https://open.er-api.com/v6/latest/USD"

    /// Fetches current USD to KRW exchange rate
    func fetchUSDtoKRW() async throws -> Double {
        guard let url = URL(string: baseURL) else {
            throw ExchangeRateError.invalidURL
        }

        var request = URLRequest(url: url)
        request.timeoutInterval = 10

        let (data, response) = try await URLSession.shared.data(for: request)

        if let http = response as? HTTPURLResponse, http.statusCode >= 400 {
            throw ExchangeRateError.httpError(statusCode: http.statusCode)
        }

        let decoded = try JSONDecoder().decode(ExchangeRateResponse.self, from: data)

        guard let krwRate = decoded.rates["KRW"] else {
            throw ExchangeRateError.currencyNotFound("KRW")
        }

        return krwRate
    }
}

enum ExchangeRateError: Error {
    case invalidURL
    case httpError(statusCode: Int)
    case currencyNotFound(String)
}

extension ExchangeRateError: LocalizedError {
    var errorDescription: String? {
        switch self {
        case .invalidURL:
            return "Invalid exchange rate URL"
        case .httpError(let statusCode):
            return "Exchange rate HTTP error: \(statusCode)"
        case .currencyNotFound(let currency):
            return "Currency not found: \(currency)"
        }
    }
}

private struct ExchangeRateResponse: Decodable {
    let result: String
    let rates: [String: Double]
}

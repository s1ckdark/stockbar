import Foundation

struct PredictionAPI {
    let baseURL: String

    init(baseURL: String = "http://localhost:8000") {
        self.baseURL = baseURL.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
    }

    /// Fetches prediction for a single ticker
    func fetchPrediction(ticker: String) async throws -> PredictionResult {
        let cleaned = ticker.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()

        guard !cleaned.isEmpty else {
            throw PredictionAPIError.invalidTicker
        }

        var components = URLComponents(string: "\(baseURL)/predict")
        components?.queryItems = [
            URLQueryItem(name: "ticker", value: cleaned)
        ]

        guard let url = components?.url else {
            throw PredictionAPIError.invalidURL
        }

        var request = URLRequest(url: url)
        request.timeoutInterval = 30  // Longer timeout for ML inference

        let (data, response) = try await URLSession.shared.data(for: request)

        if let http = response as? HTTPURLResponse {
            if http.statusCode >= 400 {
                let body = String(data: data, encoding: .utf8)
                throw PredictionAPIError.httpError(statusCode: http.statusCode, body: body)
            }
        }

        let decoder = JSONDecoder()
        return try decoder.decode(PredictionResult.self, from: data)
    }

    /// Fetches predictions for multiple tickers concurrently
    func fetchPredictions(tickers: [String]) async throws -> [String: PredictionResult] {
        let cleaned = tickers
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines).uppercased() }
            .filter { !$0.isEmpty }

        guard !cleaned.isEmpty else { return [:] }

        return try await withThrowingTaskGroup(of: (String, PredictionResult?).self) { group in
            for ticker in cleaned {
                group.addTask {
                    let prediction = try? await self.fetchPrediction(ticker: ticker)
                    return (ticker, prediction)
                }
            }

            var results: [String: PredictionResult] = [:]
            for try await (ticker, prediction) in group {
                if let prediction {
                    results[ticker] = prediction
                }
            }
            return results
        }
    }

    /// Checks if the prediction server is available
    func healthCheck() async -> Bool {
        guard let url = URL(string: "\(baseURL)/health") else {
            return false
        }

        do {
            var request = URLRequest(url: url)
            request.timeoutInterval = 5

            let (data, response) = try await URLSession.shared.data(for: request)

            guard let http = response as? HTTPURLResponse, http.statusCode == 200 else {
                return false
            }

            struct HealthResponse: Decodable {
                let status: String
                let modelLoaded: Bool

                enum CodingKeys: String, CodingKey {
                    case status
                    case modelLoaded = "model_loaded"
                }
            }

            let health = try JSONDecoder().decode(HealthResponse.self, from: data)
            return health.status == "ok" && health.modelLoaded

        } catch {
            return false
        }
    }
}

enum PredictionAPIError: Error {
    case invalidTicker
    case invalidURL
    case serverUnavailable
    case httpError(statusCode: Int, body: String?)
}

extension PredictionAPIError: LocalizedError {
    var errorDescription: String? {
        switch self {
        case .invalidTicker:
            return "Invalid ticker symbol"
        case .invalidURL:
            return "Invalid API URL"
        case .serverUnavailable:
            return "Prediction server unavailable"
        case .httpError(let statusCode, let body):
            let trimmed = body?.trimmingCharacters(in: .whitespacesAndNewlines)
            if let trimmed, !trimmed.isEmpty {
                return "HTTP \(statusCode): \(trimmed)"
            }
            return "HTTP \(statusCode)"
        }
    }
}

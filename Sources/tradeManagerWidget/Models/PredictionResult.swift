import Foundation

/// Result from the prediction API
struct PredictionResult: Decodable {
    let ticker: String
    let probability: Double      // 0-100
    let signal: TrendSignal
    let indicators: Indicators
    let modelVersion: String?
    let lastTrained: String?

    enum CodingKeys: String, CodingKey {
        case ticker
        case probability
        case signal
        case indicators
        case modelVersion = "model_version"
        case lastTrained = "last_trained"
    }
}

enum TrendSignal: String, Decodable {
    case bullish
    case bearish
    case neutral

    var emoji: String {
        switch self {
        case .bullish: return "📈"
        case .bearish: return "📉"
        case .neutral: return "➡️"
        }
    }

    var arrow: String {
        switch self {
        case .bullish: return "▲"
        case .bearish: return "▼"
        case .neutral: return "─"
        }
    }

    var color: String {
        switch self {
        case .bullish: return "green"
        case .bearish: return "red"
        case .neutral: return "gray"
        }
    }
}

struct Indicators: Decodable {
    let dailyChange: Double
    let rsi: Double
    let maSignal: String
    let ma5: Double
    let ma20: Double
    let volatility: Double
    let volumeRatio: Double
    let analyst: AnalystData

    enum CodingKeys: String, CodingKey {
        case dailyChange = "daily_change"
        case rsi
        case maSignal = "ma_signal"
        case ma5
        case ma20
        case volatility
        case volumeRatio = "volume_ratio"
        case analyst
    }
}

struct AnalystData: Decodable {
    let score: Double
    let buy: Int
    let hold: Int
    let sell: Int

    var recommendation: String {
        if score > 0.3 {
            return "Buy"
        } else if score < -0.3 {
            return "Sell"
        } else {
            return "Hold"
        }
    }
}

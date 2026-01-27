import Foundation

enum CurrencyFormatter {
    static let usd: NumberFormatter = {
        let formatter = NumberFormatter()
        formatter.numberStyle = .currency
        formatter.currencyCode = "USD"
        formatter.currencySymbol = "$"
        formatter.maximumFractionDigits = 2
        return formatter
    }()

    static let usdCompact: NumberFormatter = {
        let formatter = NumberFormatter()
        formatter.numberStyle = .currency
        formatter.currencyCode = "USD"
        formatter.currencySymbol = "$"
        formatter.maximumFractionDigits = 0
        return formatter
    }()

    static let krw: NumberFormatter = {
        let formatter = NumberFormatter()
        formatter.numberStyle = .currency
        formatter.currencyCode = "KRW"
        formatter.currencySymbol = "₩"
        formatter.maximumFractionDigits = 0  // KRW doesn't use decimals
        return formatter
    }()

    /// Legacy shared formatter (uses system locale)
    static let shared: NumberFormatter = usd
}

enum PercentFormatter {
    static let shared: NumberFormatter = {
        let formatter = NumberFormatter()
        formatter.numberStyle = .percent
        formatter.maximumFractionDigits = 2
        formatter.multiplier = 1
        return formatter
    }()
}

extension NumberFormatter {
    func string(from value: Double) -> String {
        string(from: NSNumber(value: value)) ?? "-"
    }
}

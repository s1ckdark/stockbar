import Foundation
import SwiftUI

enum DisplayCurrency: String, CaseIterable, Identifiable {
    case usd = "USD"
    case krw = "KRW"
    case both = "Both"

    var id: String { rawValue }

    var label: String {
        switch self {
        case .usd: return "USD ($)"
        case .krw: return "KRW (₩)"
        case .both: return "Both"
        }
    }
}

@MainActor
final class PortfolioViewModel: ObservableObject {
    @Published var holdings: [Holding] = [] {
        didSet {
            Task { @MainActor in self.saveHoldings() }
        }
    }
    @Published var priceByTicker: [String: Double] = [:]
    @Published var lastUpdated: Date?
    @Published var statusMessage: String?
    @Published var usdToKrwRate: Double = 1350.0  // Default fallback rate

    @Published var apiKey: String = "" {
        didSet {
            Task { @MainActor in self.saveSetting(self.apiKey, forKey: Keys.apiKey) }
        }
    }

    @Published var displayCurrency: DisplayCurrency = .both {
        didSet {
            Task { @MainActor in self.saveSetting(self.displayCurrency.rawValue, forKey: Keys.displayCurrency) }
        }
    }

    private var timer: Timer?

    init() {
        loadHoldings()
        apiKey = loadSetting(forKey: Keys.apiKey) ?? ""
        if let savedCurrency = loadSetting(forKey: Keys.displayCurrency),
           let currency = DisplayCurrency(rawValue: savedCurrency) {
            displayCurrency = currency
        }
        startAutoRefresh()
        Task {
            await refreshExchangeRate()
            await refreshQuotes()
        }
    }

    func startAutoRefresh() {
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: 60, repeats: true) { [weak self] _ in
            Task { await self?.refreshQuotes() }
        }
        timer?.tolerance = 5
    }

    func stopAutoRefresh() {
        timer?.invalidate()
        timer = nil
    }

    func refreshQuotes() async {
        let tickers = holdings.map { $0.normalizedTicker }
        guard !tickers.isEmpty else {
            statusMessage = "No tickers configured"
            return
        }

        guard !apiKey.isEmpty else {
            statusMessage = "Finnhub API key required"
            return
        }

        do {
            let api = FinnhubAPI(apiKey: apiKey)
            let quotes = try await api.fetchQuotes(tickers: tickers)
            var nextPrices: [String: Double] = [:]
            for (ticker, quote) in quotes {
                // Use current price (c), fallback to previous close (pc)
                let price = quote.c > 0 ? quote.c : quote.pc
                if price > 0 {
                    nextPrices[ticker] = price
                }
            }
            priceByTicker = nextPrices
            lastUpdated = Date()
            statusMessage = nil
        } catch {
            statusMessage = "Refresh failed: \(error.localizedDescription)"
        }
    }

    func totalValue() -> Double {
        holdings.reduce(0) { partial, holding in
            let price = priceByTicker[holding.normalizedTicker] ?? 0
            return partial + holding.shares * price
        }
    }

    func totalCost() -> Double {
        holdings.reduce(0) { $0 + ($1.shares * $1.costBasis) }
    }

    func profitLoss() -> Double {
        totalValue() - totalCost()
    }

    func profitLossPercent() -> Double {
        let cost = totalCost()
        guard cost > 0 else { return 0 }
        return (profitLoss() / cost) * 100
    }

    /// Converts USD amount to KRW using current exchange rate
    func toKRW(_ usdAmount: Double) -> Double {
        usdAmount * usdToKrwRate
    }

    /// Formats amount based on display currency preference
    func formatAmount(_ usdAmount: Double) -> String {
        switch displayCurrency {
        case .usd:
            return CurrencyFormatter.usd.string(from: usdAmount)
        case .krw:
            return CurrencyFormatter.krw.string(from: toKRW(usdAmount))
        case .both:
            let usd = CurrencyFormatter.usd.string(from: usdAmount)
            let krw = CurrencyFormatter.krw.string(from: toKRW(usdAmount))
            return "\(usd) / \(krw)"
        }
    }

    /// Formats amount compactly (no decimals) for menu bar label
    func formatAmountCompact(_ usdAmount: Double) -> String {
        switch displayCurrency {
        case .usd:
            return CurrencyFormatter.usdCompact.string(from: usdAmount)
        case .krw:
            return CurrencyFormatter.krw.string(from: toKRW(usdAmount))
        case .both:
            let usd = CurrencyFormatter.usdCompact.string(from: usdAmount)
            let krw = CurrencyFormatter.krw.string(from: toKRW(usdAmount))
            return "\(usd) / \(krw)"
        }
    }

    /// Fetches current USD to KRW exchange rate
    func refreshExchangeRate() async {
        do {
            let api = ExchangeRateAPI()
            usdToKrwRate = try await api.fetchUSDtoKRW()
        } catch {
            // Keep existing rate on failure, don't show error to user
            print("Exchange rate fetch failed: \(error)")
        }
    }

    private func loadHoldings() {
        guard let data = UserDefaults.standard.data(forKey: Keys.holdings) else {
            holdings = []
            return
        }
        do {
            holdings = try JSONDecoder().decode([Holding].self, from: data)
        } catch {
            holdings = []
        }
    }

    private func saveHoldings() {
        do {
            let data = try JSONEncoder().encode(holdings)
            UserDefaults.standard.set(data, forKey: Keys.holdings)
        } catch {
            statusMessage = "Failed to save holdings"
        }
    }

    private func saveSetting(_ value: String, forKey key: String) {
        UserDefaults.standard.set(value, forKey: key)
    }

    private func loadSetting(forKey key: String) -> String? {
        UserDefaults.standard.string(forKey: key)
    }

    func normalizeHoldings() {
        holdings = holdings.map { holding in
            var updated = holding
            updated.ticker = holding.normalizedTicker
            return updated
        }
    }
}

private enum Keys {
    static let holdings = "holdings"
    static let apiKey = "finnhubApiKey"
    static let displayCurrency = "displayCurrency"
}

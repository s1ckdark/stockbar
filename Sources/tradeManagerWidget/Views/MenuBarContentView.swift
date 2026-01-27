import SwiftUI

struct MenuBarContentView: View {
    @ObservedObject var viewModel: PortfolioViewModel

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            summarySection
            Divider()
            holdingsSection
            Divider()
            controlsSection
        }
        .padding(12)
        .frame(minWidth: 320)
        .onAppear {
            Task { await viewModel.refreshQuotes() }
        }
    }

    private var summarySection: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("Total")
                Spacer()
                Text(viewModel.formatAmount(viewModel.totalValue()))
                    .font(.headline)
            }
            HStack {
                Text("Cost")
                Spacer()
                Text(viewModel.formatAmount(viewModel.totalCost()))
            }
            HStack {
                Text("P/L")
                Spacer()
                let pl = viewModel.profitLoss()
                let pct = viewModel.profitLossPercent()
                let pctText = PercentFormatter.shared.string(from: pct)
                Text("\(viewModel.formatAmount(pl))  (\(pctText))")
                    .foregroundStyle(pl >= 0 ? .green : .red)
            }
            if viewModel.displayCurrency != .usd {
                HStack {
                    Text("Rate")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Spacer()
                    Text("1 USD = \(viewModel.usdToKrwRate, specifier: "%.2f") KRW")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            if let lastUpdated = viewModel.lastUpdated {
                Text("Updated \(lastUpdated.formatted(date: .omitted, time: .shortened))")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            if let status = viewModel.statusMessage {
                Text(status)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private var holdingsSection: some View {
        VStack(alignment: .leading, spacing: 6) {
            if viewModel.holdings.isEmpty {
                Text("No holdings yet")
                    .foregroundStyle(.secondary)
            } else {
                ForEach(viewModel.holdings) { holding in
                    let ticker = holding.normalizedTicker
                    let price = viewModel.priceByTicker[ticker] ?? 0
                    let value = holding.shares * price
                    let pl = (price - holding.costBasis) * holding.shares
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            HStack(spacing: 6) {
                                Text(ticker)
                                    .font(.headline)
                                Text("$\(price, specifier: "%.2f")")
                                    .font(.subheadline)
                                    .foregroundStyle(.secondary)
                            }
                            Text("\(holding.shares, specifier: "%.2f")주 @ $\(holding.costBasis, specifier: "%.2f")")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        VStack(alignment: .trailing, spacing: 2) {
                            Text(viewModel.formatAmount(value))
                            Text(viewModel.formatAmount(pl))
                                .font(.caption)
                                .foregroundStyle(pl >= 0 ? .green : .red)
                        }
                    }
                }
            }
        }
    }

    private var controlsSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Button("Refresh Now") {
                Task { await viewModel.refreshQuotes() }
            }
            SettingsLink {
                Text("Edit Holdings & API Settings")
            }
            Button("Quit") {
                NSApp.terminate(nil)
            }
        }
    }
}

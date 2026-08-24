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
            Task {
                await viewModel.refreshQuotes()
                await viewModel.checkPredictionServer()
                await viewModel.refreshPredictions()
            }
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
                    let prediction = viewModel.predictionByTicker[ticker]
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            HStack(spacing: 6) {
                                Text(ticker)
                                    .font(.headline)
                                Text("$\(price, specifier: "%.2f")")
                                    .font(.subheadline)
                                    .foregroundStyle(.secondary)
                                if let q = viewModel.quoteByTicker[ticker], q.isExtendedHours {
                                    Text("EXT")
                                        .font(.system(size: 8, weight: .bold))
                                        .padding(.horizontal, 3)
                                        .padding(.vertical, 1)
                                        .background(Color.purple.opacity(0.2))
                                        .foregroundStyle(.purple)
                                        .cornerRadius(3)
                                }
                                // Prediction badge
                                if let prediction {
                                    predictionBadge(prediction)
                                }
                            }
                            HStack(spacing: 8) {
                                Text("\(holding.shares, specifier: "%.2f")주 @ $\(holding.costBasis, specifier: "%.2f")")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                // Daily change from prediction
                                if let prediction {
                                    let change = prediction.indicators.dailyChange
                                    Text("\(change >= 0 ? "+" : "")\(change, specifier: "%.1f")%")
                                        .font(.caption)
                                        .foregroundStyle(change >= 0 ? .green : .red)
                                }
                            }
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

    /// Prediction probability badge
    private func predictionBadge(_ prediction: PredictionResult) -> some View {
        let prob = prediction.probability
        let signal = prediction.signal

        return HStack(spacing: 2) {
            Text(signal.arrow)
            Text("\(Int(prob))%")
        }
        .font(.caption.bold())
        .padding(.horizontal, 4)
        .padding(.vertical, 1)
        .background(badgeColor(for: signal).opacity(0.2))
        .foregroundStyle(badgeColor(for: signal))
        .cornerRadius(4)
    }

    private func badgeColor(for signal: TrendSignal) -> Color {
        switch signal {
        case .bullish: return .green
        case .bearish: return .red
        case .neutral: return .gray
        }
    }

    private var controlsSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            // AI prediction server status
            if viewModel.predictionsEnabled {
                HStack {
                    Circle()
                        .fill(viewModel.predictionServerAvailable ? .green : .red)
                        .frame(width: 8, height: 8)
                    Text(viewModel.predictionServerAvailable ? "AI Server Connected" : "AI Server Offline")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }

            Button("Refresh Now") {
                Task {
                    await viewModel.refreshQuotes()
                    await viewModel.checkPredictionServer()
                    await viewModel.refreshPredictions()
                }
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

import SwiftUI

struct SettingsView: View {
    @ObservedObject var viewModel: PortfolioViewModel

    var body: some View {
        TabView {
            SettingsTab(viewModel: viewModel)
                .tabItem {
                    Label("Settings", systemImage: "gear")
                }

            HoldingsTab(viewModel: viewModel)
                .tabItem {
                    Label("Holdings", systemImage: "list.bullet")
                }
        }
        .frame(width: 460, height: 580)
    }
}

private struct SettingsTab: View {
    @ObservedObject var viewModel: PortfolioViewModel

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            GroupBox("Stock Data Provider") {
                VStack(alignment: .leading, spacing: 8) {
                    Picker("Provider", selection: $viewModel.selectedProviderType) {
                        ForEach(StockQuoteProviderType.allCases) { provider in
                            Text("\(provider.label) — \(provider.subtitle)").tag(provider)
                        }
                    }

                    if viewModel.currentProvider.requiresAPIKey {
                        HStack {
                            SecureField("API Key", text: $viewModel.apiKey)
                            Button("Save") {
                                viewModel.saveAPIKey()
                            }
                        }
                        Text(viewModel.currentProvider.apiKeyHint)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    } else {
                        Text(viewModel.currentProvider.apiKeyHint)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }

                    if viewModel.currentProvider.supportsExtendedHours {
                        Label("Extended hours supported", systemImage: "clock.badge.checkmark")
                            .font(.caption)
                            .foregroundStyle(.green)
                    } else {
                        Label("Regular hours only", systemImage: "clock")
                            .font(.caption)
                            .foregroundStyle(.orange)
                    }
                }
                .padding(.top, 4)
            }

            GroupBox("Display") {
                VStack(alignment: .leading, spacing: 8) {
                    Picker("Currency", selection: $viewModel.displayCurrency) {
                        ForEach(DisplayCurrency.allCases) { currency in
                            Text(currency.label).tag(currency)
                        }
                    }
                    .pickerStyle(.segmented)
                    if viewModel.displayCurrency != .usd {
                        Text("Exchange Rate: 1 USD = \(viewModel.usdToKrwRate, specifier: "%.2f") KRW")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                .padding(.top, 4)
            }

            GroupBox("AI Trend Prediction") {
                VStack(alignment: .leading, spacing: 8) {
                    Toggle("Enable Predictions", isOn: $viewModel.predictionsEnabled)
                    TextField("Server URL", text: $viewModel.predictionServerURL)
                        .disabled(!viewModel.predictionsEnabled)
                    HStack {
                        Circle()
                            .fill(viewModel.predictionServerAvailable ? .green : .red)
                            .frame(width: 8, height: 8)
                        Text(viewModel.predictionServerAvailable ? "Connected" : "Offline")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        Spacer()
                        Button("Test Connection") {
                            Task { await viewModel.checkPredictionServer() }
                        }
                        .disabled(!viewModel.predictionsEnabled)
                    }
                    Text("DQN model predicts trend probability based on technical indicators")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .padding(.top, 4)
            }

            Spacer()
        }
        .padding(16)
    }
}

private struct HoldingsTab: View {
    @ObservedObject var viewModel: PortfolioViewModel

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Drag ≡ to reorder • Click 🗑 to delete")
                .font(.caption)
                .foregroundStyle(.secondary)

            List {
                ForEach(Array(viewModel.holdings.enumerated()), id: \.element.id) { index, _ in
                    HoldingRow(
                        holding: $viewModel.holdings[index],
                        onDelete: {
                            viewModel.holdings.remove(at: index)
                        }
                    )
                }
                .onMove { source, destination in
                    viewModel.holdings.move(fromOffsets: source, toOffset: destination)
                }
            }
            .frame(maxHeight: .infinity)

            HStack {
                Button("Add Holding") {
                    viewModel.holdings.append(Holding(ticker: "", shares: 0, costBasis: 0))
                }
                Button("Normalize Tickers") {
                    viewModel.normalizeHoldings()
                }
            }
        }
        .padding(16)
    }
}

private struct HoldingRow: View {
    @Binding var holding: Holding
    var onDelete: () -> Void

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "line.3.horizontal")
                .foregroundStyle(.secondary)
                .font(.caption)
            TextField("Ticker", text: $holding.ticker)
                .autocorrectionDisabled()
                .frame(width: 80)
            TextField("Shares", value: $holding.shares, format: .number)
                .frame(width: 80)
            TextField("Cost", value: $holding.costBasis, format: .number)
                .frame(width: 80)
            Button(action: onDelete) {
                Image(systemName: "trash")
                    .foregroundStyle(.red)
            }
            .buttonStyle(.plain)
        }
    }
}

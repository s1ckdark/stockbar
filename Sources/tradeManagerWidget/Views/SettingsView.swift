import SwiftUI

struct SettingsView: View {
    @ObservedObject var viewModel: PortfolioViewModel

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            GroupBox("Finnhub API") {
                VStack(alignment: .leading, spacing: 8) {
                    SecureField("API Key", text: $viewModel.apiKey)
                    Text("Get your free API key at finnhub.io")
                        .font(.caption)
                        .foregroundStyle(.secondary)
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

            GroupBox("Holdings") {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Drag ≡ to reorder. Ticker = symbol, Shares = count, Cost = avg price.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    List {
                        ForEach($viewModel.holdings) { $holding in
                            HoldingRow(holding: $holding)
                        }
                        .onDelete { indexSet in
                            viewModel.holdings.remove(atOffsets: indexSet)
                        }
                        .onMove { source, destination in
                            viewModel.holdings.move(fromOffsets: source, toOffset: destination)
                        }
                    }
                    .frame(height: 240)

                    HStack {
                        Button("Add Holding") {
                            viewModel.holdings.append(Holding(ticker: "", shares: 0, costBasis: 0))
                        }
                        Button("Normalize Tickers") {
                            viewModel.normalizeHoldings()
                        }
                    }
                }
                .padding(.top, 4)
            }

            Spacer()
        }
        .padding(16)
        .frame(width: 460, height: 520)
    }
}

private struct HoldingRow: View {
    @Binding var holding: Holding

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "line.3.horizontal")
                .foregroundStyle(.secondary)
                .font(.caption)
            TextField("Ticker", text: $holding.ticker)
                .autocorrectionDisabled()
                .frame(width: 80)
            TextField("Shares", value: $holding.shares, format: .number)
                .frame(width: 100)
            TextField("Cost", value: $holding.costBasis, format: .number)
                .frame(width: 100)
        }
    }
}

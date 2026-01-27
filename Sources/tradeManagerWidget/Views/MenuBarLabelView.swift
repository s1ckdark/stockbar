import SwiftUI

struct MenuBarLabelView: View {
    @ObservedObject var viewModel: PortfolioViewModel

    var body: some View {
        let total = viewModel.totalValue()
        let formatted = viewModel.formatAmountCompact(total)
        HStack(spacing: 6) {
            Image(systemName: "chart.line.uptrend.xyaxis")
            Text(formatted)
        }
        .accessibilityLabel("Total value \(formatted)")
    }
}

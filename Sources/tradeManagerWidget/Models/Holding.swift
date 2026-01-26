import Foundation

struct Holding: Identifiable, Codable, Hashable {
    var id: UUID = UUID()
    var ticker: String
    var shares: Double
    var costBasis: Double

    var normalizedTicker: String {
        ticker.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
    }
}

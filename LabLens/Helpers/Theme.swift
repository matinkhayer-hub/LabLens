import SwiftUI

extension RangeStatus {
    var color: Color {
        switch self {
        case .normal:
            return Color(red: 0.08, green: 0.62, blue: 0.42)
        case .borderlineLow, .borderlineHigh:
            return Color(red: 0.90, green: 0.58, blue: 0.10)
        case .low, .high:
            return Color(red: 0.84, green: 0.24, blue: 0.24)
        }
    }

    var backgroundColor: Color {
        color.opacity(0.14)
    }

    var symbolName: String {
        switch self {
        case .normal: return "checkmark.circle.fill"
        case .borderlineLow, .borderlineHigh: return "exclamationmark.triangle.fill"
        case .low: return "arrow.down.circle.fill"
        case .high: return "arrow.up.circle.fill"
        }
    }
}

enum AppTheme {
    static let accent = Color(red: 0.055, green: 0.525, blue: 0.612)
    static let cardBackground = Color(.secondarySystemGroupedBackground)
    static let screenBackground = Color(.systemGroupedBackground)
}

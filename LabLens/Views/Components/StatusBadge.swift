import SwiftUI

struct StatusBadge: View {
    let status: RangeStatus

    var body: some View {
        HStack(spacing: 4) {
            Image(systemName: status.symbolName)
                .font(.caption2.weight(.semibold))
            Text(status.rawValue)
                .font(.caption.weight(.semibold))
        }
        .foregroundStyle(status.color)
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .background(status.backgroundColor, in: Capsule())
    }
}

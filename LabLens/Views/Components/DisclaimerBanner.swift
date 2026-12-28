import SwiftUI

struct DisclaimerBanner: View {
    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: "info.circle.fill")
                .foregroundStyle(AppTheme.accent)
                .font(.subheadline)
                .padding(.top, 1)

            Text("Educational only — not a medical diagnosis. Everything runs privately on your device. Always review lab results with a licensed clinician.")
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(AppTheme.accent.opacity(0.09), in: RoundedRectangle(cornerRadius: 12))
    }
}

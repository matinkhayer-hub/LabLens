import SwiftUI

struct RangeGaugeBar: View {
    let evaluation: RangeEvaluator.Evaluation
    var height: CGFloat = 10

    var body: some View {
        GeometryReader { geo in
            let width = geo.size.width
            let bandX = width * evaluation.normalBandStart
            let bandWidth = max(width * (evaluation.normalBandEnd - evaluation.normalBandStart), 6)
            let markerX = min(max(width * evaluation.normalizedPosition, 6), width - 6)

            ZStack(alignment: .leading) {
                Capsule()
                    .fill(Color.secondary.opacity(0.18))
                    .frame(height: height)

                RoundedRectangle(cornerRadius: height / 2)
                    .fill(RangeStatus.normal.color.opacity(0.45))
                    .frame(width: bandWidth, height: height)
                    .offset(x: bandX)

                Circle()
                    .fill(evaluation.status.color)
                    .frame(width: height + 8, height: height + 8)
                    .overlay(
                        Circle()
                            .stroke(Color(.systemBackground), lineWidth: 2)
                    )
                    .shadow(color: .black.opacity(0.15), radius: 2, y: 1)
                    .offset(x: markerX - (height + 8) / 2)
            }
            .frame(height: height + 8)
        }
        .frame(height: height + 8)
    }
}

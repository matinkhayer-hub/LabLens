import Foundation

public enum RangeEvaluator {
    public struct Evaluation: Sendable {
        public let status: RangeStatus
        /// Normalized position in 0...1 along a display gauge spanning slightly beyond the reference range.
        public let normalizedPosition: Double
        /// Start and end (0...1) of the green "in range" band inside the gauge.
        public let normalBandStart: Double
        public let normalBandEnd: Double
        public let deltaDescription: String
    }

    public static func evaluate(
        value: Double,
        for biomarker: Biomarker,
        sex: BiologicalSex
    ) -> Evaluation {
        let range = biomarker.referenceRange(for: sex)
        let status = classify(value: value, in: range)

        // Build visual scale bounds (conventional units)
        let (scaleMin, scaleMax, bandStart, bandEnd) = gaugeBounds(for: range, value: value)
        let span = max(scaleMax - scaleMin, 0.0001)
        let rawPos = (value - scaleMin) / span
        let clampedPos = min(max(rawPos, 0.02), 0.98)

        let delta: String
        switch status {
        case .normal:
            delta = "Within typical reference range"
        case .low:
            if let low = range.low {
                let diff = max(low - value, 0)
                delta = "\(biomarker.format(value: diff, in: .conventional)) \(biomarker.conventionalUnit) below lower limit"
            } else {
                delta = "Below reference range"
            }
        case .borderlineLow:
            delta = "Slightly below reference threshold"
        case .high:
            if let high = range.high {
                let diff = max(value - high, 0)
                delta = "\(biomarker.format(value: diff, in: .conventional)) \(biomarker.conventionalUnit) above upper limit"
            } else {
                delta = "Above reference range"
            }
        case .borderlineHigh:
            delta = "Slightly above reference threshold"
        }

        return Evaluation(
            status: status,
            normalizedPosition: clampedPos,
            normalBandStart: bandStart,
            normalBandEnd: bandEnd,
            deltaDescription: delta
        )
    }

    public static func classify(value: Double, in range: ReferenceRange) -> RangeStatus {
        let borderlineMargin = 0.08

        if let low = range.low, value < low {
            let threshold = max(low * borderlineMargin, 0.01)
            return (low - value) <= threshold ? .borderlineLow : .low
        }

        if let high = range.high, value > high {
            let threshold = max(high * borderlineMargin, 0.01)
            return (value - high) <= threshold ? .borderlineHigh : .high
        }

        return .normal
    }

    private static func gaugeBounds(
        for range: ReferenceRange,
        value: Double
    ) -> (scaleMin: Double, scaleMax: Double, bandStart: Double, bandEnd: Double) {
        let refLow: Double
        let refHigh: Double
        var bandStart = 0.25
        var bandEnd = 0.75

        switch (range.low, range.high) {
        case let (low?, high?):
            let width = max(high - low, 0.1)
            refLow = max(0, low - width * 0.5)
            refHigh = high + width * 0.5
            let span = max(refHigh - refLow, 0.0001)
            bandStart = (low - refLow) / span
            bandEnd = (high - refLow) / span
        case let (nil, high?):
            refLow = 0
            refHigh = max(high * 1.6, value * 1.15)
            bandStart = 0.0
            bandEnd = high / max(refHigh, 0.0001)
        case let (low?, nil):
            refLow = 0
            refHigh = max(low * 2.0, value * 1.15)
            bandStart = low / max(refHigh, 0.0001)
            bandEnd = 1.0
        case (nil, nil):
            refLow = 0
            refHigh = max(value * 2.0, 1.0)
            bandStart = 0.0
            bandEnd = 1.0
        }

        return (refLow, refHigh, min(max(bandStart, 0), 1), min(max(bandEnd, 0), 1))
    }
}

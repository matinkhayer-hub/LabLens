import Foundation

public enum BiomarkerCategory: String, Codable, CaseIterable, Identifiable, Sendable {
    case cbc = "Complete Blood Count"
    case lipids = "Lipid Panel"
    case metabolic = "Metabolic & Glucose"
    case thyroid = "Thyroid"
    case liver = "Liver Function"
    case kidney = "Kidney Function"
    case electrolytes = "Electrolytes"
    case vitaminsAndIron = "Iron & Vitamins"

    public var id: String { rawValue }

    public var shortTitle: String {
        switch self {
        case .cbc: return "CBC"
        case .lipids: return "Lipids"
        case .metabolic: return "Metabolic"
        case .thyroid: return "Thyroid"
        case .liver: return "Liver"
        case .kidney: return "Kidney"
        case .electrolytes: return "Electrolytes"
        case .vitaminsAndIron: return "Vitamins & Iron"
        }
    }

    public var symbolName: String {
        switch self {
        case .cbc: return "drop.fill"
        case .lipids: return "heart.fill"
        case .metabolic: return "bolt.heart.fill"
        case .thyroid: return "waveform.path.ecg"
        case .liver: return "cross.case.fill"
        case .kidney: return "cross.vial.fill"
        case .electrolytes: return "atom"
        case .vitaminsAndIron: return "sun.max.fill"
        }
    }
}

public enum UnitSystem: String, Codable, CaseIterable, Identifiable, Sendable {
    case conventional = "US (Conventional)"
    case si = "SI (International)"

    public var id: String { rawValue }
}

public enum BiologicalSex: String, Codable, CaseIterable, Identifiable, Sendable {
    case unspecified = "General Adult"
    case female = "Female"
    case male = "Male"

    public var id: String { rawValue }
}

public struct ReferenceRange: Codable, Hashable, Sendable {
    public let low: Double?
    public let high: Double?
    public let optimalLow: Double?
    public let optimalHigh: Double?

    public init(low: Double?, high: Double?, optimalLow: Double? = nil, optimalHigh: Double? = nil) {
        self.low = low
        self.high = high
        self.optimalLow = optimalLow
        self.optimalHigh = optimalHigh
    }
}

public struct Citation: Codable, Hashable, Identifiable, Sendable {
    public let id: String
    public let source: String
    public let title: String
    public let url: String

    public init(id: String, source: String, title: String, url: String) {
        self.id = id
        self.source = source
        self.title = title
        self.url = url
    }
}

public struct Biomarker: Codable, Hashable, Identifiable, Sendable {
    public let id: String
    public let name: String
    public let shortName: String
    public let aliases: [String]
    public let category: BiomarkerCategory
    public let conventionalUnit: String
    public let siUnit: String
    /// Multiply conventional value by `siConversionFactor` to obtain SI value.
    public let siConversionFactor: Double
    /// Added after multiplying, for scales that do not share a zero point (HbA1c: % to mmol/mol).
    public let siOffset: Double?
    public let rangeGeneral: ReferenceRange
    public let rangeMale: ReferenceRange?
    public let rangeFemale: ReferenceRange?
    public let plainSummary: String
    public let whyTested: String
    public let lowNotes: String
    public let highNotes: String
    public let questionsForDoctor: [String]
    public let citations: [Citation]
    public let decimalPlaces: Int

    public func referenceRange(for sex: BiologicalSex) -> ReferenceRange {
        switch sex {
        case .male:
            return rangeMale ?? rangeGeneral
        case .female:
            return rangeFemale ?? rangeGeneral
        case .unspecified:
            return rangeGeneral
        }
    }

    public func unit(for system: UnitSystem) -> String {
        system == .conventional ? conventionalUnit : siUnit
    }

    public func convert(value: Double, from source: UnitSystem, to target: UnitSystem) -> Double {
        guard source != target, siConversionFactor > 0 else { return value }
        let offset = siOffset ?? 0
        if source == .conventional && target == .si {
            return value * siConversionFactor + offset
        } else {
            return (value - offset) / siConversionFactor
        }
    }

    public func format(value: Double, in system: UnitSystem) -> String {
        let decimals: Int
        if system == .conventional || abs(siConversionFactor - 1.0) <= 0.001 {
            decimals = decimalPlaces
        } else if siConversionFactor >= 10 {
            decimals = 0
        } else if siConversionFactor < 0.3 {
            decimals = 2
        } else {
            decimals = max(decimalPlaces, 1)
        }
        return String(format: "%.\(decimals)f", value)
    }

    public func formattedRange(for sex: BiologicalSex, in system: UnitSystem) -> String {
        let r = referenceRange(for: sex)
        let unitLabel = unit(for: system)
        switch (r.low, r.high) {
        case let (low?, high?):
            let l = format(value: convert(value: low, from: .conventional, to: system), in: system)
            let h = format(value: convert(value: high, from: .conventional, to: system), in: system)
            return "\(l) – \(h) \(unitLabel)"
        case let (nil, high?):
            let h = format(value: convert(value: high, from: .conventional, to: system), in: system)
            return "< \(h) \(unitLabel)"
        case let (low?, nil):
            let l = format(value: convert(value: low, from: .conventional, to: system), in: system)
            return "> \(l) \(unitLabel)"
        case (nil, nil):
            return "Varies by lab"
        }
    }
}

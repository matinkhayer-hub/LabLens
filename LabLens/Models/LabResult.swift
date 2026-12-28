import Foundation

public enum RangeStatus: String, Codable, Hashable, Sendable {
    case low = "Low"
    case borderlineLow = "Borderline Low"
    case normal = "In Range"
    case borderlineHigh = "Borderline High"
    case high = "High"

    public var isFlagged: Bool {
        self != .normal
    }

    public var priority: Int {
        switch self {
        case .high, .low: return 0
        case .borderlineHigh, .borderlineLow: return 1
        case .normal: return 2
        }
    }
}

public struct LabEntry: Codable, Hashable, Identifiable, Sendable {
    public let id: UUID
    public var biomarkerID: String
    /// Stored canonically in the biomarker's conventional (US) unit.
    public var value: Double
    public var note: String

    public init(id: UUID = UUID(), biomarkerID: String, value: Double, note: String = "") {
        self.id = id
        self.biomarkerID = biomarkerID
        self.value = value
        self.note = note
    }
}

public struct LabPanelReport: Codable, Hashable, Identifiable, Sendable {
    public let id: UUID
    public var title: String
    public var date: Date
    public var labName: String
    public var entries: [LabEntry]

    public var isSample: Bool { labName == SampleData.labName }

    public init(
        id: UUID = UUID(),
        title: String,
        date: Date,
        labName: String = "",
        entries: [LabEntry]
    ) {
        self.id = id
        self.title = title
        self.date = date
        self.labName = labName
        self.entries = entries
    }
}

public struct ParsedLabDraft: Identifiable, Hashable, Sendable {
    public let id: UUID
    public var biomarkerID: String
    public var rawLine: String
    public var value: Double
    public var detectedUnit: String
    public var isSelected: Bool

    public init(
        id: UUID = UUID(),
        biomarkerID: String,
        rawLine: String,
        value: Double,
        detectedUnit: String,
        isSelected: Bool = true
    ) {
        self.id = id
        self.biomarkerID = biomarkerID
        self.rawLine = rawLine
        self.value = value
        self.detectedUnit = detectedUnit
        self.isSelected = isSelected
    }
}

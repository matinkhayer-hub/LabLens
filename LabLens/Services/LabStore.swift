import Foundation
import Observation

@MainActor
@Observable
public final class LabStore {
    public var reports: [LabPanelReport] = []
    public var unitSystem: UnitSystem = .conventional {
        didSet { savePreferences() }
    }
    public var biologicalSex: BiologicalSex = .unspecified {
        didSet { savePreferences() }
    }

    public let database: BiomarkerDatabase = .shared

    private let reportsFileURL: URL
    private let unitSystemKey = "lablens.unitSystem"
    private let biologicalSexKey = "lablens.biologicalSex"

    public init() {
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        self.reportsFileURL = docs.appendingPathComponent("lablens_reports.json")

        if let rawUnit = UserDefaults.standard.string(forKey: unitSystemKey),
           let parsedUnit = UnitSystem(rawValue: rawUnit) {
            self.unitSystem = parsedUnit
        }
        if let rawSex = UserDefaults.standard.string(forKey: biologicalSexKey),
           let parsedSex = BiologicalSex(rawValue: rawSex) {
            self.biologicalSex = parsedSex
        }

        loadReports()
    }

    public var sortedReports: [LabPanelReport] {
        reports.sorted { $0.date > $1.date }
    }

    public var latestReport: LabPanelReport? {
        sortedReports.first
    }

    public var hasOwnReports: Bool {
        reports.contains { !$0.isSample }
    }

    public func addReport(_ report: LabPanelReport) {
        removeSamples()
        reports.append(report)
        saveReports()
    }

    public func addOrAppendEntry(
        biomarkerID: String,
        valueInCurrentUnit: Double,
        date: Date,
        reportTitle: String,
        note: String = ""
    ) {
        guard let biomarker = database.biomarker(id: biomarkerID) else { return }
        let canonical = biomarker.convert(
            value: valueInCurrentUnit,
            from: unitSystem,
            to: .conventional
        )
        let entry = LabEntry(biomarkerID: biomarkerID, value: canonical, note: note)
        removeSamples()

        if let index = reports.firstIndex(where: { Calendar.current.isDate($0.date, inSameDayAs: date) }) {
            reports[index].entries.removeAll { $0.biomarkerID == biomarkerID }
            reports[index].entries.append(entry)
        } else {
            reports.append(LabPanelReport(title: reportTitle, date: date, entries: [entry]))
        }
        saveReports()
    }

    public func deleteReport(id: UUID) {
        reports.removeAll { $0.id == id }
        saveReports()
    }

    /// Sample values must never mix with, or replace, the user's own results.
    private func removeSamples() {
        reports.removeAll(where: \.isSample)
    }

    public func loadSampleData() {
        guard !hasOwnReports else { return }
        reports = SampleData.sampleReports()
        saveReports()
    }

    public func clearAllData() {
        reports = []
        saveReports()
    }

    public func history(for biomarkerID: String) -> [(date: Date, value: Double, reportTitle: String)] {
        reports
            .sorted { $0.date < $1.date }
            .compactMap { report in
                guard let entry = report.entries.first(where: { $0.biomarkerID == biomarkerID }) else {
                    return nil
                }
                return (report.date, entry.value, report.title)
            }
    }

    public func trackedBiomarkers() -> [Biomarker] {
        let ids = Set(reports.flatMap { $0.entries.map(\.biomarkerID) })
        return database.all.filter { ids.contains($0.id) }
    }

    private func loadReports() {
        guard FileManager.default.fileExists(atPath: reportsFileURL.path) else {
            // Preload sample data on first launch so users can explore trends immediately.
            reports = SampleData.sampleReports()
            saveReports()
            return
        }
        // An existing file that cannot be read is the user's data: never overwrite it with samples.
        guard let data = try? Data(contentsOf: reportsFileURL) else { return }
        guard let decoded = try? JSONDecoder().decode([LabPanelReport].self, from: data) else {
            let backupURL = reportsFileURL.deletingLastPathComponent()
                .appendingPathComponent("lablens_reports_unreadable_\(Int(Date().timeIntervalSince1970)).json")
            try? FileManager.default.moveItem(at: reportsFileURL, to: backupURL)
            return
        }
        reports = decoded
    }

    private func saveReports() {
        guard let data = try? JSONEncoder().encode(reports) else { return }
        try? data.write(to: reportsFileURL, options: [.atomic, .completeFileProtection])
    }

    private func savePreferences() {
        UserDefaults.standard.set(unitSystem.rawValue, forKey: unitSystemKey)
        UserDefaults.standard.set(biologicalSex.rawValue, forKey: biologicalSexKey)
    }
}

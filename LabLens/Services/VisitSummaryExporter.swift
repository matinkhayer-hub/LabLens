import Foundation

public enum VisitSummaryExporter {
    public static func buildTextSummary(
        report: LabPanelReport,
        sex: BiologicalSex,
        unitSystem: UnitSystem,
        database: BiomarkerDatabase = .shared
    ) -> String {
        let formatter = DateFormatter()
        formatter.dateStyle = .medium

        var lines: [String] = []
        lines.append("LabLens — Visit Prep Summary")
        lines.append("Report: \(report.title)")
        lines.append("Date: \(formatter.string(from: report.date))")
        if !report.labName.isEmpty {
            lines.append("Lab: \(report.labName)")
        }
        lines.append("Reference Profile: \(sex.rawValue) | Units: \(unitSystem.rawValue)")
        lines.append("")

        let evaluated: [(Biomarker, LabEntry, RangeEvaluator.Evaluation)] = report.entries.compactMap { entry in
            guard let biomarker = database.biomarker(id: entry.biomarkerID) else { return nil }
            let eval = RangeEvaluator.evaluate(value: entry.value, for: biomarker, sex: sex)
            return (biomarker, entry, eval)
        }

        let flagged = evaluated.filter { $0.2.status.isFlagged }
            .sorted { $0.2.status.priority < $1.2.status.priority }
        let normal = evaluated.filter { !$0.2.status.isFlagged }

        lines.append("FLAGGED RESULTS (\(flagged.count))")
        if flagged.isEmpty {
            lines.append("  • None outside reference ranges.")
        } else {
            for (marker, entry, eval) in flagged {
                let displayValue = marker.convert(value: entry.value, from: .conventional, to: unitSystem)
                lines.append("  • \(marker.name): \(marker.format(value: displayValue, in: unitSystem)) \(marker.unit(for: unitSystem)) [\(eval.status.rawValue)] (Ref: \(marker.formattedRange(for: sex, in: unitSystem)))")
            }
        }

        lines.append("")
        lines.append("IN RANGE (\(normal.count))")
        for (marker, entry, _) in normal {
            let displayValue = marker.convert(value: entry.value, from: .conventional, to: unitSystem)
            lines.append("  • \(marker.name): \(marker.format(value: displayValue, in: unitSystem)) \(marker.unit(for: unitSystem))")
        }

        let questions = flagged.flatMap { $0.0.questionsForDoctor }
        if !questions.isEmpty {
            lines.append("")
            lines.append("QUESTIONS TO ASK YOUR DOCTOR")
            var unique = Set<String>()
            for q in questions where unique.insert(q).inserted {
                lines.append("  - \(q)")
            }
        }

        lines.append("")
        lines.append("Disclaimer: Educational summary generated on-device by LabLens. It is not a medical diagnosis. Always review results with a qualified clinician.")
        return lines.joined(separator: "\n")
    }
}

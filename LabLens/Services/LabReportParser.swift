import Foundation

/// Parses raw OCR or PDF text lines into structured biomarker draft entries.
public enum LabReportParser {
    private static let numberUnitPattern = try! NSRegularExpression(
        pattern: #"(?<![A-Za-z0-9\-/])([<>≤≥]?\s*\d{1,4}(?:[.,]\d{1,3})?)\s*(mg/dL|mmol/L|mmol/mol|g/dL|g/L|ng/mL|ng/dL|pg/mL|pmol/L|umol/L|µmol/L|ug/L|µg/L|ug/dL|µg/dL|uIU/mL|mIU/L|K/uL|M/uL|10\^9/L|10\^12/L|mEq/L|U/L|fL|mg/L|%)?"#,
        options: [.caseInsensitive]
    )

    public static func parse(
        rawText: String,
        database: BiomarkerDatabase = .shared
    ) -> [ParsedLabDraft] {
        let lines = rawText
            .components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }

        var drafts: [ParsedLabDraft] = []
        var seenBiomarkers = Set<String>()

        for line in lines {
            guard let match = database.matchDetailInLine(line),
                  !seenBiomarkers.contains(match.biomarker.id) else {
                continue
            }

            let biomarker = match.biomarker
            guard let (numericValue, unit) = extractValueAndUnit(from: line, for: biomarker) else {
                continue
            }

            // Require an explicit unit when matching ultra-short codes (e.g. Na, K, Ca, Fe, Cr)
            // to prevent false positives in prose, headers, or phone/billing lines.
            if match.alias.count <= 2 && unit.isEmpty {
                continue
            }

            let canonicalValue = normalizeToConventional(
                value: numericValue,
                unit: unit,
                biomarker: biomarker
            )

            guard isPhysiologicallyPlausible(value: canonicalValue, unit: unit, for: biomarker) else {
                continue
            }

            seenBiomarkers.insert(biomarker.id)
            drafts.append(
                ParsedLabDraft(
                    biomarkerID: biomarker.id,
                    rawLine: line,
                    value: canonicalValue,
                    detectedUnit: unit.isEmpty ? biomarker.conventionalUnit : unit,
                    isSelected: true
                )
            )
        }

        return drafts
    }

    private static func extractValueAndUnit(
        from line: String,
        for biomarker: Biomarker
    ) -> (Double, String)? {
        let sanitized = line
            .replacingOccurrences(of: "µ", with: "u")
            .replacingOccurrences(of: "μ", with: "u")
            // Strip parenthetical reference ranges like "(70-99)" or "[4.0 - 11.0]" to avoid picking bounds
            .replacingOccurrences(
                of: #"\s*[\(\[]\s*\d+(?:[.,]\d+)?\s*[-–]\s*\d+(?:[.,]\d+)?[^\)\]]*[\)\]]"#,
                with: "",
                options: .regularExpression
            )
            // Also strip standalone trailing "70 - 99" reference ranges when preceded by whitespace
            .replacingOccurrences(
                of: #"\s+\d+(?:[.,]\d+)?\s*[-–]\s*\d+(?:[.,]\d+)?\s*$"#,
                with: "",
                options: .regularExpression
            )

        // Mask out digits belonging to biomarker names like "B12", "T4", "25-OH", "A1c"
        let masked = maskKnownNameTokens(in: sanitized, biomarker: biomarker)

        let nsRange = NSRange(masked.startIndex..<masked.endIndex, in: masked)
        let matches = numberUnitPattern.matches(in: masked, options: [], range: nsRange)

        for match in matches {
            guard let numRange = Range(match.range(at: 1), in: masked) else { continue }
            let rawNum = String(masked[numRange])
                .replacingOccurrences(of: "<", with: "")
                .replacingOccurrences(of: ">", with: "")
                .replacingOccurrences(of: "≤", with: "")
                .replacingOccurrences(of: "≥", with: "")
                .replacingOccurrences(of: ",", with: ".")
                .trimmingCharacters(in: .whitespaces)

            guard let value = Double(rawNum), value >= 0, value < 5000 else {
                continue
            }

            var unit = ""
            if match.numberOfRanges > 2, let unitRange = Range(match.range(at: 2), in: masked) {
                unit = String(masked[unitRange]).trimmingCharacters(in: .whitespaces)
            }

            return (value, unit)
        }

        return nil
    }

    private static func maskKnownNameTokens(in text: String, biomarker: Biomarker) -> String {
        var result = text
        let tokensToMask = [
            "25-oh", "25-hydroxy", "vitamin b12", "b12", "b9", "free t4", "t4", "hba1c", "a1c", "hb a1c"
        ]
        for token in tokensToMask {
            result = result.replacingOccurrences(
                of: token,
                with: String(repeating: " ", count: token.count),
                options: [.caseInsensitive]
            )
        }
        // Only mask the matched biomarker name itself when it ends cleanly
        let namePattern = biomarker.shortName
        if namePattern.rangeOfCharacter(from: .decimalDigits) != nil {
            result = result.replacingOccurrences(
                of: namePattern,
                with: String(repeating: " ", count: namePattern.count),
                options: [.caseInsensitive]
            )
        }
        return result
    }

    private static func isPhysiologicallyPlausible(
        value: Double,
        unit: String,
        for biomarker: Biomarker
    ) -> Bool {
        // Reject calendar years (e.g. 2026) when no explicit lab unit is attached.
        if unit.isEmpty && value >= 1900 && value <= 2099 && value.rounded() == value {
            return false
        }

        // Guard against impossible outliers (e.g. patient IDs or phone numbers)
        // while keeping room for genuinely critical high lab values (e.g. ALT > 500 U/L).
        if let high = biomarker.rangeGeneral.high, value > high * 20 {
            return false
        }
        return value > 0 && value < 5000
    }

    private static func normalizeToConventional(
        value: Double,
        unit: String,
        biomarker: Biomarker
    ) -> Double {
        let lowerUnit = unit.lowercased()
            .replacingOccurrences(of: "µ", with: "u")
            .replacingOccurrences(of: "μ", with: "u")
        let lowerSI = biomarker.siUnit.lowercased()
            .replacingOccurrences(of: "µ", with: "u")
            .replacingOccurrences(of: "μ", with: "u")
        let lowerConv = biomarker.conventionalUnit.lowercased()

        if !lowerUnit.isEmpty && lowerUnit == lowerSI && lowerSI != lowerConv {
            return biomarker.convert(value: value, from: .si, to: .conventional)
        }
        return value
    }
}

import CoreGraphics
import Foundation

/// One piece of recognized text with its normalized Vision box (origin at the bottom left).
public struct OCRTextPiece: Sendable {
    public let text: String
    public let box: CGRect
    /// Rise over run of the text baseline, in normalized coordinates.
    public let slope: Double

    public init(text: String, box: CGRect, slope: Double = 0) {
        self.text = text
        self.box = box
        self.slope = slope
    }
}

/// Parses raw OCR or PDF text lines into structured biomarker draft entries.
public enum LabReportParser {
    private static let unitPattern =
        #"mL/min(?:/1\.73\s*m(?:2|²))?|mmol/mol|mmol/L|nmol/L|pmol/L|umol/L|mg/dL|mg/L|g/dL|g/L|ng/mL|ng/dL|ng/L|pg/mL|ug/dL|ug/L|uIU/mL|mIU/L|IU/L|U/L|K/uL|M/uL|x?\s?10\^(?:9|12)/L|x?\s?10\^[36]/uL|mEq/L|L/L|fL|pg|%"#

    private static let numberUnitPattern = try! NSRegularExpression(
        pattern: #"(?<![A-Za-z0-9\-/.,^])([<>≤≥]?\s*\d{1,4}(?:[.,]\d{1,3})?)(?![\d^])\s*("# + unitPattern + #")?(?![A-Za-z/])"#,
        options: [.caseInsensitive]
    )

    private static let standaloneUnitPattern = try! NSRegularExpression(
        pattern: #"(?<![A-Za-z/^])("# + unitPattern + #")(?![A-Za-z/])"#,
        options: [.caseInsensitive]
    )

    /// Rows that name a supported marker but report a different test.
    private static let otherTestPattern = try! NSRegularExpression(
        pattern: #"\bratio\b|\bnon[- ]?hdl\b|hdl\s*/|/\s*hdl|(?:\b(?:in)?direct\b|\b(?:un)?conjugated\b).*bilirubin|bilirubin.*(?:\b(?:in)?direct\b|\b(?:un)?conjugated\b)|average glucose|\beag\b|binding capacity|\b[tu]ibc\b|saturation|mean corpuscular ha?emoglobin|\bmchc?\b|\burin(?:e|ary)\b|clearance|\bioni[sz]ed\b|\bglobulin\b"#,
        options: [.caseInsensitive]
    )

    /// Vision returns each table cell separately. Rejoin cells that share a row, left to right.
    public static func assembleRows(from pieces: [OCRTextPiece]) -> String {
        let slope = pageSlope(of: pieces)
        func level(_ piece: OCRTextPiece) -> Double { piece.box.midY - slope * piece.box.midX }

        var rows: [[OCRTextPiece]] = []
        for piece in pieces.sorted(by: { level($0) > level($1) }) {
            if let row = rows.last {
                let rowLevel = row.map(level).reduce(0, +) / Double(row.count)
                let height = min(row.map(\.box.height).min() ?? 0, piece.box.height)
                if abs(rowLevel - level(piece)) < height * 0.5 {
                    rows[rows.count - 1].append(piece)
                    continue
                }
            }
            rows.append([piece])
        }
        return rows
            .map { $0.sorted { $0.box.minX < $1.box.minX }.map(\.text).joined(separator: "  ") }
            .joined(separator: "\n")
    }

    /// Estimates how much a photographed page is tilted, so a value never joins the row above or below.
    /// Wide text gives a first estimate; the alignment of all cells then refines it.
    private static func pageSlope(of pieces: [OCRTextPiece]) -> Double {
        let wide = pieces
            .filter { $0.slope != 0 }
            .sorted { $0.box.width > $1.box.width }
            .prefix(5)
            .map(\.slope)
            .sorted()
        let estimate = wide.isEmpty ? 0 : wide[wide.count / 2]

        func alignment(_ slope: Double) -> Double {
            var score = 0.0
            for (index, a) in pieces.enumerated() {
                for b in pieces[(index + 1)...] {
                    let reach = min(a.box.height, b.box.height) * 0.5
                    let gap = abs((a.box.midY - b.box.midY) - slope * (a.box.midX - b.box.midX))
                    if gap < reach { score += 1 - gap / reach }
                }
            }
            return score
        }

        var best = estimate
        var bestScore = alignment(estimate)
        for step in 1...12 {
            for candidate in [estimate - Double(step) * 0.001, estimate + Double(step) * 0.001] {
                let score = alignment(candidate)
                if score > bestScore {
                    best = candidate
                    bestScore = score
                }
            }
        }
        return best
    }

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
            let fullRange = NSRange(line.startIndex..., in: line)
            guard otherTestPattern.firstMatch(in: line, range: fullRange) == nil else { continue }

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

            // A unit this marker does not use means the value cannot be trusted, so leave it out.
            guard let canonicalValue = normalizeToConventional(
                value: numericValue,
                unit: unit,
                biomarker: biomarker
            ) else {
                continue
            }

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
                .trimmingCharacters(in: CharacterSet(charactersIn: "<>≤≥ \t"))

            var unit = ""
            if let unitRange = Range(match.range(at: 2), in: masked) {
                unit = String(masked[unitRange])
            } else if let other = standaloneUnitPattern.firstMatch(in: masked, range: nsRange),
                      let unitRange = Range(other.range(at: 1), in: masked) {
                // Some reports print the unit in a later column.
                unit = String(masked[unitRange])
            }

            guard let value = number(from: rawNum, unit: unit, biomarker: biomarker) else { continue }
            return (value, unit)
        }

        return nil
    }

    /// "1,200" is a thousands separator when that value is plausible, otherwise a decimal comma.
    private static func number(from text: String, unit: String, biomarker: Biomarker) -> Double? {
        if text.range(of: #"^[1-9]\d{0,2},\d{3}$"#, options: .regularExpression) != nil,
           let grouped = Double(text.replacingOccurrences(of: ",", with: "")),
           let canonical = normalizeToConventional(value: grouped, unit: unit, biomarker: biomarker),
           isPhysiologicallyPlausible(value: canonical, unit: unit, for: biomarker) {
            return grouped
        }
        guard let value = Double(text.replacingOccurrences(of: ",", with: ".")), value >= 0, value < 5000 else {
            return nil
        }
        return value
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

        if biomarker.id == "hba1c" {
            return value >= 3 && value <= 20
        }

        // Without a unit, a value far below the range was probably reported in SI units.
        if unit.isEmpty, abs(biomarker.siConversionFactor - 1) > 0.001,
           let reference = biomarker.rangeGeneral.low ?? biomarker.rangeGeneral.high,
           reference > 1, value < reference / 10 {
            return false
        }

        // Guard against impossible outliers (e.g. patient IDs or phone numbers)
        // while keeping room for genuinely critical high lab values (e.g. ALT > 500 U/L).
        if let high = biomarker.rangeGeneral.high, value > high * 20 {
            return false
        }
        return value > 0 && value < 5000
    }

    /// Returns nil when the unit is known but does not belong to this marker.
    private static func normalizeToConventional(
        value: Double,
        unit: String,
        biomarker: Biomarker
    ) -> Double? {
        guard !unit.isEmpty else { return value }
        let found = canonicalUnit(unit)
        if found == canonicalUnit(biomarker.conventionalUnit) {
            return value
        }
        if found == canonicalUnit(biomarker.siUnit) {
            return biomarker.convert(value: value, from: .si, to: .conventional)
        }
        if biomarker.id == "crp" && found == "mg/dl" {
            return value * 10
        }
        return nil
    }

    /// Lowercases a unit and maps equivalent spellings to one form.
    private static func canonicalUnit(_ unit: String) -> String {
        let key = unit.lowercased()
            .replacingOccurrences(of: "µ", with: "u")
            .replacingOccurrences(of: "μ", with: "u")
            .replacingOccurrences(of: "²", with: "2")
            .replacingOccurrences(of: " ", with: "")
            .replacingOccurrences(of: "x10", with: "10")
        switch key {
        case "10^9/l", "10^3/ul": return "k/ul"
        case "10^12/l", "10^6/ul": return "m/ul"
        case "miu/l": return "uiu/ml"
        case "iu/l": return "u/l"
        case "ng/l": return "pg/ml"
        case "ug/l": return "ng/ml"
        case "ml/min": return "ml/min/1.73m2"
        default: return key
        }
    }
}

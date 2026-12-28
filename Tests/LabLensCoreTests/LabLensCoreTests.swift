import CoreGraphics
import XCTest
@testable import LabLensCore

final class LabLensCoreTests: XCTestCase {
    // MARK: - Database Integrity

    func testDatabaseLoadsCoreBiomarkersWithCitations() {
        let db = BiomarkerDatabase.shared
        XCTAssertGreaterThanOrEqual(db.all.count, 30, "Expected at least 30 core biomarkers")

        var seenIDs = Set<String>()
        for marker in db.all {
            XCTAssertTrue(seenIDs.insert(marker.id).inserted, "Duplicate biomarker ID: \(marker.id)")
            XCTAssertFalse(marker.name.isEmpty)
            XCTAssertFalse(marker.shortName.isEmpty)
            XCTAssertFalse(marker.conventionalUnit.isEmpty)
            XCTAssertFalse(marker.siUnit.isEmpty)
            XCTAssertFalse(marker.plainSummary.isEmpty)
            XCTAssertFalse(marker.citations.isEmpty, "Marker \(marker.id) must have at least one clinical citation")
            XCTAssertGreaterThan(marker.siConversionFactor, 0)

            for citation in marker.citations {
                let url = URL(string: citation.url)
                XCTAssertEqual(url?.scheme, "https", "Citation URL must use HTTPS for \(marker.id): \(citation.url)")
            }

            for range in [marker.rangeGeneral, marker.rangeMale, marker.rangeFemale].compactMap({ $0 }) {
                if let low = range.low, let high = range.high {
                    XCTAssertLessThan(low, high, "Inverted range for \(marker.id): \(low) >= \(high)")
                }
            }
        }
    }

    // MARK: - Unit Conversions

    func testUnitConversionRoundTripAcrossMultiplePanels() throws {
        let db = BiomarkerDatabase.shared
        let cases: [(id: String, conventional: Double, expectedSI: Double, accuracy: Double)] = [
            ("glucose_fasting", 100, 5.55, 0.05),
            ("hemoglobin", 14.0, 140.0, 0.5),
            ("creatinine", 1.0, 88.4, 0.5),
            ("ldl", 100, 2.586, 0.02),
            ("triglycerides", 150, 1.69, 0.02),
            ("vitamin_d", 30, 74.88, 0.5),
            ("calcium", 10.0, 2.5, 0.02)
        ]

        for item in cases {
            let marker = try XCTUnwrap(db.biomarker(id: item.id), "Missing \(item.id)")
            let si = marker.convert(value: item.conventional, from: .conventional, to: .si)
            XCTAssertEqual(si, item.expectedSI, accuracy: item.accuracy, "SI conversion failed for \(item.id)")

            let back = marker.convert(value: si, from: .si, to: .conventional)
            XCTAssertEqual(back, item.conventional, accuracy: 0.2, "Round-trip failed for \(item.id)")
        }
    }

    // MARK: - Range Evaluation & Boundary Precision

    func testSexSpecificRangeEvaluation() throws {
        let db = BiomarkerDatabase.shared
        let hgb = try XCTUnwrap(db.biomarker(id: "hemoglobin"))

        let maleEval = RangeEvaluator.evaluate(value: 12.8, for: hgb, sex: .male)
        let femaleEval = RangeEvaluator.evaluate(value: 12.8, for: hgb, sex: .female)

        XCTAssertTrue(maleEval.status.isFlagged)
        XCTAssertEqual(femaleEval.status, .normal)
    }

    func testExactBoundaryAndBorderlineClassification() throws {
        let db = BiomarkerDatabase.shared
        let glucose = try XCTUnwrap(db.biomarker(id: "glucose_fasting"))

        XCTAssertEqual(RangeEvaluator.evaluate(value: 70, for: glucose, sex: .unspecified).status, .normal)
        XCTAssertEqual(RangeEvaluator.evaluate(value: 99, for: glucose, sex: .unspecified).status, .normal)
        XCTAssertEqual(RangeEvaluator.evaluate(value: 103, for: glucose, sex: .unspecified).status, .borderlineHigh)
        XCTAssertEqual(RangeEvaluator.evaluate(value: 130, for: glucose, sex: .unspecified).status, .high)
        XCTAssertEqual(RangeEvaluator.evaluate(value: 66, for: glucose, sex: .unspecified).status, .borderlineLow)
        XCTAssertEqual(RangeEvaluator.evaluate(value: 52, for: glucose, sex: .unspecified).status, .low)
    }

    func testSingleSidedRangesEvaluateCorrectly() throws {
        let db = BiomarkerDatabase.shared
        let ldl = try XCTUnwrap(db.biomarker(id: "ldl"))
        XCTAssertEqual(RangeEvaluator.evaluate(value: 85, for: ldl, sex: .unspecified).status, .normal)
        XCTAssertEqual(RangeEvaluator.evaluate(value: 105, for: ldl, sex: .unspecified).status, .borderlineHigh)
        XCTAssertEqual(RangeEvaluator.evaluate(value: 155, for: ldl, sex: .unspecified).status, .high)

        let egfr = try XCTUnwrap(db.biomarker(id: "egfr"))
        XCTAssertEqual(RangeEvaluator.evaluate(value: 92, for: egfr, sex: .unspecified).status, .normal)
        XCTAssertEqual(RangeEvaluator.evaluate(value: 58, for: egfr, sex: .unspecified).status, .borderlineLow)
        XCTAssertEqual(RangeEvaluator.evaluate(value: 40, for: egfr, sex: .unspecified).status, .low)
    }

    // MARK: - Parser Accuracy & False-Positive Protection

    func testParserHandlesNamesWithNumbersAndStripsRanges() {
        let sampleOCR = """
        Hemoglobin 14.1 g/dL (13.5-17.5)
        WBC 6.4 K/uL [4.0 - 11.0]
        HbA1c 5.6 %
        Vitamin D (25-OH) 24.5 ng/mL
        Vitamin B12 410 pg/mL
        Free T4 1.2 ng/dL
        Fasting Glucose 5.5 mmol/L
        TSH 2.3 uIU/mL
        LDL Cholesterol 128 mg/dL
        """

        let drafts = LabReportParser.parse(rawText: sampleOCR)
        let byID = Dictionary(uniqueKeysWithValues: drafts.map { ($0.biomarkerID, $0) })

        XCTAssertEqual(byID["hemoglobin"]?.value ?? 0, 14.1, accuracy: 0.01)
        XCTAssertEqual(byID["wbc"]?.value ?? 0, 6.4, accuracy: 0.01)
        XCTAssertEqual(byID["hba1c"]?.value ?? 0, 5.6, accuracy: 0.01)
        XCTAssertEqual(byID["vitamin_d"]?.value ?? 0, 24.5, accuracy: 0.01)
        XCTAssertEqual(byID["vitamin_b12"]?.value ?? 0, 410, accuracy: 0.5)
        XCTAssertEqual(byID["free_t4"]?.value ?? 0, 1.2, accuracy: 0.01)
        XCTAssertEqual(byID["glucose_fasting"]?.value ?? 0, 99.1, accuracy: 0.5)
        XCTAssertEqual(byID["tsh"]?.value ?? 0, 2.3, accuracy: 0.01)
        XCTAssertEqual(byID["ldl"]?.value ?? 0, 128, accuracy: 0.5)
    }

    func testParserRejectsFalsePositiveHeaderAndNoiseLines() {
        let noisyLines = """
        Patient Name: John Doe
        Report Date: 2026-12-28
        Collected: 08:45 AM
        Account ID: 123456789
        Phone: 555-0199
        Normal clinical laboratory findings
        Fasting sample recommended for accuracy
        Alternative follow-up if needed
        Created by Lab Systems Inc.
        Page 1 of 2
        """

        let drafts = LabReportParser.parse(rawText: noisyLines)
        XCTAssertTrue(
            drafts.isEmpty,
            "Expected zero false positives on header/noise text, but got: \(drafts.map { "\($0.biomarkerID)=\($0.value) from '\($0.rawLine)'" })"
        )
    }

    func testParserHandlesFlagsDecimalCommasAndRefPrefixes() {
        let trickyOCR = """
        Glucose 128 H mg/dL Ref: 70-99
        Vitamin D 18,5 ng/mL (30-100)
        TSH 5.2* uIU/mL 0.4 - 4.0
        Creatinine 97 umol/L (62 - 115)
        LDL Cholesterol 3.2 mmol/L
        Potassium 4.2 mEq/L
        Sodium 140 mEq/L
        """

        let drafts = LabReportParser.parse(rawText: trickyOCR)
        let byID = Dictionary(uniqueKeysWithValues: drafts.map { ($0.biomarkerID, $0) })

        XCTAssertEqual(byID["glucose_fasting"]?.value ?? 0, 128, accuracy: 0.5)
        XCTAssertEqual(byID["vitamin_d"]?.value ?? 0, 18.5, accuracy: 0.1)
        XCTAssertEqual(byID["tsh"]?.value ?? 0, 5.2, accuracy: 0.05)
        // 97 umol/L creatinine ≈ 1.10 mg/dL
        XCTAssertEqual(byID["creatinine"]?.value ?? 0, 1.10, accuracy: 0.05)
        // 3.2 mmol/L LDL ≈ 123.7 mg/dL
        XCTAssertEqual(byID["ldl"]?.value ?? 0, 123.7, accuracy: 1.0)
        XCTAssertEqual(byID["potassium"]?.value ?? 0, 4.2, accuracy: 0.05)
        XCTAssertEqual(byID["sodium"]?.value ?? 0, 140, accuracy: 0.5)
    }

    func testParserIgnoresShortBiomarkerCodesInProseWithoutUnits() {
        let proseLines = """
        Keep 2 copies of this report
        Call Na line 10 for billing
        Vitamin K 100 mcg discussed
        Ca 2026 review note
        """

        let drafts = LabReportParser.parse(rawText: proseLines)
        XCTAssertTrue(
            drafts.isEmpty,
            "Short aliases like K/Na/Ca should not match random prose/years, got: \(drafts.map { "\($0.biomarkerID)=\($0.value) from '\($0.rawLine)'" })"
        )
    }

    func testVisitSummaryIncludesFlaggedMarkersAndDisclaimer() {
        let report = LabPanelReport(
            title: "Checkup",
            date: Date(),
            entries: [
                LabEntry(biomarkerID: "vitamin_d", value: 19.0),
                LabEntry(biomarkerID: "sodium", value: 140.0)
            ]
        )

        let summary = VisitSummaryExporter.buildTextSummary(
            report: report,
            sex: .unspecified,
            unitSystem: .conventional
        )

        XCTAssertTrue(summary.contains("FLAGGED RESULTS (1)"))
        XCTAssertTrue(summary.contains("Vitamin D"))
        XCTAssertTrue(summary.contains("not a medical diagnosis"))
    }

    // MARK: - Regressions

    private func parsedValue(_ line: String, _ id: String) -> Double? {
        LabReportParser.parse(rawText: line).first { $0.biomarkerID == id }?.value
    }

    func testHbA1cUsesOffsetConversion() throws {
        let a1c = try XCTUnwrap(BiomarkerDatabase.shared.biomarker(id: "hba1c"))
        XCTAssertEqual(a1c.convert(value: 5.5, from: .conventional, to: .si), 37, accuracy: 0.5)
        XCTAssertEqual(a1c.convert(value: 6.5, from: .conventional, to: .si), 48, accuracy: 0.5)
        XCTAssertEqual(a1c.convert(value: 48, from: .si, to: .conventional), 6.5, accuracy: 0.05)
        XCTAssertEqual(parsedValue("HbA1c 37 mmol/mol", "hba1c") ?? 0, 5.5, accuracy: 0.05)
    }

    func testParserConvertsSIUnitsAndRejectsForeignUnits() {
        XCTAssertEqual(parsedValue("Vitamin D 60 nmol/L", "vitamin_d") ?? 0, 24.0, accuracy: 0.1)
        XCTAssertEqual(parsedValue("Hematocrit 0.42 L/L", "hematocrit") ?? 0, 42, accuracy: 0.1)
        XCTAssertEqual(parsedValue("CRP 1.2 mg/dL", "crp") ?? 0, 12, accuracy: 0.01)
        XCTAssertEqual(parsedValue("WBC 6.4 x10^9/L", "wbc") ?? 0, 6.4, accuracy: 0.01)
        XCTAssertEqual(parsedValue("Glucose 5.5 3.9-5.5 mmol/L", "glucose_fasting") ?? 0, 99.1, accuracy: 0.5)
        XCTAssertNil(parsedValue("Vitamin D 60 mg/dL", "vitamin_d"))
        XCTAssertNil(parsedValue("LDL Cholesterol 3.2", "ldl"))
    }

    func testParserHandlesThousandsSeparators() {
        XCTAssertEqual(parsedValue("Vitamin B12 1,200 pg/mL", "vitamin_b12") ?? 0, 1200, accuracy: 0.1)
        XCTAssertEqual(parsedValue("TSH 2,345 uIU/mL", "tsh") ?? 0, 2.345, accuracy: 0.001)
    }

    func testParserSkipsDifferentTestsWithSimilarNames() {
        let lines = [
            "Non-HDL Cholesterol 136 mg/dL", "Cholesterol/HDL Ratio 3.3", "Direct Bilirubin 0.1 mg/dL",
            "Total Iron Binding Capacity 320 ug/dL", "Mean Corpuscular Hemoglobin 29.5 pg", "Urine Glucose 15 mg/dL"
        ]
        for line in lines {
            XCTAssertTrue(LabReportParser.parse(rawText: line).isEmpty, "Wrongly matched: \(line)")
        }
    }

    func testTableCellsAreRejoinedIntoRows() {
        func piece(_ text: String, x: Double, y: Double) -> OCRTextPiece {
            OCRTextPiece(text: text, box: CGRect(x: x, y: y, width: 0.1, height: 0.02))
        }
        let text = LabReportParser.assembleRows(from: [
            piece("Hemoglobin", x: 0.1, y: 0.80), piece("Glucose", x: 0.1, y: 0.75),
            piece("14.2", x: 0.4, y: 0.803), piece("96", x: 0.4, y: 0.748),
            piece("g/dL", x: 0.6, y: 0.799), piece("mg/dL", x: 0.6, y: 0.751)
        ])
        XCTAssertEqual(text, "Hemoglobin  14.2  g/dL\nGlucose  96  mg/dL")
        XCTAssertEqual(LabReportParser.parse(rawText: text).map(\.value), [14.2, 96])
    }

    func testDifferenceTextFollowsSelectedUnits() throws {
        let vitD = try XCTUnwrap(BiomarkerDatabase.shared.biomarker(id: "vitamin_d"))
        let eval = RangeEvaluator.evaluate(value: 20, for: vitD, sex: .unspecified, unitSystem: .si)
        XCTAssertEqual(eval.deltaDescription, "25.0 nmol/L below lower limit")
    }

    func testTiltedDenseTableKeepsValuesInTheirOwnRows() {
        for tilt in [-0.04, -0.02, 0.02, 0.04] {
            var pieces: [OCRTextPiece] = []
            for row in 0..<40 {
                for (x, width, text) in [(0.05, 0.3, "Name\(row)"), (0.55, 0.04, "V\(row)"), (0.7, 0.05, "U\(row)")] {
                    let midY = 0.9 - Double(row) * 0.02 + tilt * (x + width / 2)
                    pieces.append(OCRTextPiece(
                        text: text,
                        box: CGRect(x: x, y: midY - 0.007, width: width, height: 0.014),
                        // Vision reports short cells as perfectly level.
                        slope: width > 0.1 ? tilt * 0.9 : 0
                    ))
                }
            }
            let expected = (0..<40).map { "Name\($0)  V\($0)  U\($0)" }.joined(separator: "\n")
            XCTAssertEqual(LabReportParser.assembleRows(from: pieces), expected, "tilt \(tilt)")
        }
    }

    func testParserKeepsDirectLDLAndMicroSignUnits() {
        XCTAssertEqual(parsedValue("LDL Direct 110 mg/dL", "ldl") ?? 0, 110, accuracy: 0.1)
        XCTAssertEqual(parsedValue("Creatinine 97 \u{00B5}mol/L", "creatinine") ?? 0, 1.10, accuracy: 0.01)
        XCTAssertEqual(parsedValue("Ferritin 62 \u{03BC}g/L", "ferritin") ?? 0, 62, accuracy: 0.1)
        XCTAssertEqual(parsedValue("WBC 6.2 10^3/\u{00B5}L", "wbc") ?? 0, 6.2, accuracy: 0.01)
        XCTAssertNil(parsedValue("Estimated Average Glucose 108 mg/dL", "glucose_fasting"))
        XCTAssertNil(parsedValue("Bilirubin, Direct 0.1 mg/dL", "bilirubin_total"))
    }
}

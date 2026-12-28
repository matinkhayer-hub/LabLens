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
}

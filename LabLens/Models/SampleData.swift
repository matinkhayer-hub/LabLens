import Foundation

public enum SampleData {
    public static let labName = "Sample Lab"

    public static func sampleReports(referenceDate: Date = Date()) -> [LabPanelReport] {
        let cal = Calendar.current
        let dateLatest = cal.date(byAdding: .day, value: -14, to: referenceDate) ?? referenceDate
        let dateMid = cal.date(byAdding: .month, value: -6, to: dateLatest) ?? referenceDate
        let dateOld = cal.date(byAdding: .month, value: -12, to: dateLatest) ?? referenceDate

        let latest = LabPanelReport(
            title: "Annual Wellness Panel",
            date: dateLatest,
            labName: labName,
            entries: [
                LabEntry(biomarkerID: "hemoglobin", value: 14.2),
                LabEntry(biomarkerID: "wbc", value: 6.4),
                LabEntry(biomarkerID: "platelets", value: 248),
                LabEntry(biomarkerID: "mcv", value: 89.5),
                LabEntry(biomarkerID: "total_cholesterol", value: 194),
                LabEntry(biomarkerID: "ldl", value: 112),
                LabEntry(biomarkerID: "hdl", value: 58),
                LabEntry(biomarkerID: "triglycerides", value: 118),
                LabEntry(biomarkerID: "glucose_fasting", value: 96),
                LabEntry(biomarkerID: "hba1c", value: 5.5),
                LabEntry(biomarkerID: "tsh", value: 2.1),
                LabEntry(biomarkerID: "vitamin_d", value: 28.0),
                LabEntry(biomarkerID: "ferritin", value: 74),
                LabEntry(biomarkerID: "vitamin_b12", value: 465),
                LabEntry(biomarkerID: "creatinine", value: 0.92),
                LabEntry(biomarkerID: "alt", value: 22),
                LabEntry(biomarkerID: "ast", value: 20),
                LabEntry(biomarkerID: "sodium", value: 140),
                LabEntry(biomarkerID: "potassium", value: 4.2)
            ]
        )

        let mid = LabPanelReport(
            title: "6-Month Follow-Up",
            date: dateMid,
            labName: labName,
            entries: [
                LabEntry(biomarkerID: "hemoglobin", value: 13.8),
                LabEntry(biomarkerID: "wbc", value: 6.9),
                LabEntry(biomarkerID: "total_cholesterol", value: 208),
                LabEntry(biomarkerID: "ldl", value: 126),
                LabEntry(biomarkerID: "hdl", value: 53),
                LabEntry(biomarkerID: "triglycerides", value: 142),
                LabEntry(biomarkerID: "glucose_fasting", value: 101),
                LabEntry(biomarkerID: "hba1c", value: 5.7),
                LabEntry(biomarkerID: "tsh", value: 2.4),
                LabEntry(biomarkerID: "vitamin_d", value: 21.0),
                LabEntry(biomarkerID: "ferritin", value: 58),
                LabEntry(biomarkerID: "creatinine", value: 0.94),
                LabEntry(biomarkerID: "alt", value: 26)
            ]
        )

        let old = LabPanelReport(
            title: "Baseline Bloodwork",
            date: dateOld,
            labName: labName,
            entries: [
                LabEntry(biomarkerID: "total_cholesterol", value: 222),
                LabEntry(biomarkerID: "ldl", value: 138),
                LabEntry(biomarkerID: "hdl", value: 49),
                LabEntry(biomarkerID: "triglycerides", value: 165),
                LabEntry(biomarkerID: "glucose_fasting", value: 104),
                LabEntry(biomarkerID: "hba1c", value: 5.8),
                LabEntry(biomarkerID: "vitamin_d", value: 17.5),
                LabEntry(biomarkerID: "tsh", value: 2.6)
            ]
        )

        return [latest, mid, old]
    }
}

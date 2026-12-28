import SwiftUI

struct ReviewImportedResultsView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(LabStore.self) private var store
    @Binding var drafts: [ParsedLabDraft]

    @State private var reportTitle = "Imported Lab Panel"
    @State private var labName = ""
    @State private var reportDate = Date()

    let onSaved: () -> Void

    var body: some View {
        NavigationStack {
            Form {
                Section("Report Details") {
                    TextField("Title", text: $reportTitle)
                    TextField("Lab Name (Optional)", text: $labName)
                    DatePicker("Test Date", selection: $reportDate, displayedComponents: .date)
                }

                Section("Detected Markers (\(selectedCount) selected)") {
                    ForEach($drafts) { $draft in
                        if let marker = store.database.biomarker(id: draft.biomarkerID) {
                            let eval = RangeEvaluator.evaluate(
                                value: draft.value,
                                for: marker,
                                sex: store.biologicalSex
                            )
                            HStack(spacing: 12) {
                                Toggle("", isOn: $draft.isSelected)
                                    .labelsHidden()
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(marker.name)
                                        .font(.subheadline.weight(.semibold))
                                    Text(draft.rawLine)
                                        .font(.caption2)
                                        .foregroundStyle(.secondary)
                                        .lineLimit(1)
                                }
                                Spacer()
                                VStack(alignment: .trailing, spacing: 3) {
                                    Text("\(marker.format(value: draft.value, in: .conventional)) \(marker.conventionalUnit)")
                                        .font(.subheadline.weight(.bold).monospacedDigit())
                                    StatusBadge(status: eval.status)
                                }
                            }
                        }
                    }
                }
            }
            .navigationTitle("Review Results")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save (\(selectedCount))") {
                        saveSelected()
                    }
                    .disabled(selectedCount == 0)
                }
            }
        }
    }

    private var selectedCount: Int {
        drafts.filter(\.isSelected).count
    }

    private func saveSelected() {
        let entries = drafts
            .filter(\.isSelected)
            .map { LabEntry(biomarkerID: $0.biomarkerID, value: $0.value) }

        let report = LabPanelReport(
            title: reportTitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "Imported Lab Panel" : reportTitle,
            date: reportDate,
            labName: labName.trimmingCharacters(in: .whitespacesAndNewlines),
            entries: entries
        )
        store.addReport(report)
        dismiss()
        onSaved()
    }
}

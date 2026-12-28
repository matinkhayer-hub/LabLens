import SwiftUI

struct ManualEntryView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(LabStore.self) private var store

    @State private var selectedBiomarkerID = "vitamin_d"
    @State private var valueText = ""
    @State private var date = Date()
    @State private var reportTitle = "Manual Entry"
    @State private var note = ""

    let onSaved: () -> Void

    private var selectedBiomarker: Biomarker? {
        store.database.biomarker(id: selectedBiomarkerID)
    }

    private var parsedValue: Double? {
        Double(valueText.replacingOccurrences(of: ",", with: "."))
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Biomarker") {
                    Picker("Marker", selection: $selectedBiomarkerID) {
                        ForEach(store.database.all) { marker in
                            Text("\(marker.name) (\(marker.unit(for: store.unitSystem)))")
                                .tag(marker.id)
                        }
                    }

                    if let marker = selectedBiomarker {
                        HStack {
                            Text("Value")
                            TextField("Enter value", text: $valueText)
                                .keyboardType(.decimalPad)
                                .multilineTextAlignment(.trailing)
                            Text(marker.unit(for: store.unitSystem))
                                .foregroundStyle(.secondary)
                        }

                        Text("Reference range: \(marker.formattedRange(for: store.biologicalSex, in: store.unitSystem))")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }

                if let marker = selectedBiomarker, let val = parsedValue {
                    let canonical = marker.convert(value: val, from: store.unitSystem, to: .conventional)
                    let eval = RangeEvaluator.evaluate(value: canonical, for: marker, sex: store.biologicalSex, unitSystem: store.unitSystem)
                    Section("Live Preview") {
                        HStack {
                            StatusBadge(status: eval.status)
                            Spacer()
                            Text(eval.deltaDescription)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        RangeGaugeBar(evaluation: eval, height: 10)
                    }
                }

                Section("Report Details") {
                    DatePicker("Date", selection: $date, displayedComponents: .date)
                    TextField("Report Title", text: $reportTitle)
                    TextField("Note (optional)", text: $note)
                }
            }
            .navigationTitle("Add Result")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        guard let val = parsedValue else { return }
                        store.addOrAppendEntry(
                            biomarkerID: selectedBiomarkerID,
                            valueInCurrentUnit: val,
                            date: date,
                            reportTitle: reportTitle.isEmpty ? "Manual Entry" : reportTitle,
                            note: note
                        )
                        dismiss()
                        onSaved()
                    }
                    .disabled(parsedValue == nil)
                }
            }
        }
    }
}

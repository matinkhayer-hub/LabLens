import SwiftUI

struct SettingsView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(LabStore.self) private var store
    @State private var confirmClear = false

    var body: some View {
        @Bindable var store = store

        NavigationStack {
            Form {
                Section("Reference Preferences") {
                    Picker("Unit System", selection: $store.unitSystem) {
                        ForEach(UnitSystem.allCases) { unit in
                            Text(unit.rawValue).tag(unit)
                        }
                    }

                    Picker("Reference Profile", selection: $store.biologicalSex) {
                        ForEach(BiologicalSex.allCases) { sex in
                            Text(sex.rawValue).tag(sex)
                        }
                    }
                }

                Section("Data") {
                    Button("Load Sample Reports") {
                        store.loadSampleData()
                    }
                    .disabled(store.hasOwnReports)
                    Button("Clear All Lab Reports", role: .destructive) {
                        confirmClear = true
                    }
                    .confirmationDialog(
                        "Delete all lab reports from this device?",
                        isPresented: $confirmClear,
                        titleVisibility: .visible
                    ) {
                        Button("Delete All", role: .destructive) { store.clearAllData() }
                    } message: {
                        Text("This cannot be undone.")
                    }
                }

                Section("Privacy & Disclaimer") {
                    Text("All reports are stored locally on your device with iOS file protection. LabLens never uploads lab data to any server.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                    Text("LabLens is an educational tool and does not provide medical advice or diagnoses. Reference ranges vary by laboratory — always compare with the range printed on your lab report and consult a qualified clinician.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }
}

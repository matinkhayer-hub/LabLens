import SwiftUI

struct LibraryView: View {
    @Environment(LabStore.self) private var store
    @State private var query = ""

    var body: some View {
        NavigationStack {
            List {
                let results = store.database.search(query)
                ForEach(BiomarkerCategory.allCases) { category in
                    let markers = results.filter { $0.category == category }
                    if !markers.isEmpty {
                        Section {
                            ForEach(markers) { marker in
                                NavigationLink {
                                    MarkerDetailView(biomarker: marker)
                                } label: {
                                    VStack(alignment: .leading, spacing: 3) {
                                        Text(marker.name)
                                            .font(.subheadline.weight(.semibold))
                                        Text("Ref: \(marker.formattedRange(for: store.biologicalSex, in: store.unitSystem))")
                                            .font(.caption)
                                            .foregroundStyle(.secondary)
                                    }
                                    .padding(.vertical, 2)
                                }
                            }
                        } header: {
                            Label(category.rawValue, systemImage: category.symbolName)
                        }
                    }
                }
            }
            .navigationTitle("Library")
            .searchable(text: $query, prompt: "Search biomarkers (e.g. TSH, A1c, B12)")
        }
    }
}

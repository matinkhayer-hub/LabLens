import SwiftUI

struct DashboardView: View {
    @Environment(LabStore.self) private var store
    @State private var showSettings = false
    @State private var selectedCategory: BiomarkerCategory?
    let switchToImport: () -> Void

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    DisclaimerBanner()

                    if let report = store.latestReport {
                        latestReportCard(report)
                        flaggedSection(report)
                        categoryFilterBar
                        resultsSection(report)
                    } else {
                        emptyStateCard
                    }
                }
                .padding(.horizontal)
                .padding(.vertical, 12)
            }
            .background(AppTheme.screenBackground)
            .navigationTitle("LabLens")
            .toolbar {
                if let report = store.latestReport {
                    ToolbarItem(placement: .topBarTrailing) {
                        ShareLink(
                            item: VisitSummaryExporter.buildTextSummary(
                                report: report,
                                sex: store.biologicalSex,
                                unitSystem: store.unitSystem,
                                database: store.database
                            ),
                            subject: Text("LabLens Visit Prep Summary")
                        ) {
                            Image(systemName: "square.and.arrow.up")
                        }
                    }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        showSettings = true
                    } label: {
                        Image(systemName: "slider.horizontal.3")
                    }
                }
            }
            .sheet(isPresented: $showSettings) {
                SettingsView()
            }
        }
    }

    private func latestReportCard(_ report: LabPanelReport) -> some View {
        let evaluated = evaluateEntries(in: report)
        let flaggedCount = evaluated.filter { $0.evaluation.status.isFlagged }.count
        let inRangeCount = evaluated.count - flaggedCount

        return VStack(alignment: .leading, spacing: 14) {
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text(report.title)
                        .font(.title3.weight(.bold))
                    Text(report.date.formatted(date: .abbreviated, time: .omitted))
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                    if report.isSample {
                        Text("Sample data")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(AppTheme.accent)
                    }
                }
                Spacer()
                Menu {
                    Button {
                        store.unitSystem = store.unitSystem == .conventional ? .si : .conventional
                    } label: {
                        Label(
                            "Switch to \(store.unitSystem == .conventional ? "SI" : "US") Units",
                            systemImage: "arrow.left.arrow.right"
                        )
                    }
                    Button(role: .destructive) {
                        store.deleteReport(id: report.id)
                    } label: {
                        Label("Delete Latest Report", systemImage: "trash")
                    }
                } label: {
                    Text(store.unitSystem == .conventional ? "US Units" : "SI Units")
                        .font(.caption.weight(.semibold))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(AppTheme.accent.opacity(0.12), in: Capsule())
                        .foregroundStyle(AppTheme.accent)
                }
            }

            HStack(spacing: 12) {
                summaryMetric(title: "Markers", value: "\(evaluated.count)", color: AppTheme.accent)
                summaryMetric(title: "In Range", value: "\(inRangeCount)", color: RangeStatus.normal.color)
                summaryMetric(
                    title: "Flagged",
                    value: "\(flaggedCount)",
                    color: flaggedCount > 0 ? RangeStatus.borderlineHigh.color : RangeStatus.normal.color
                )
            }
        }
        .padding(16)
        .background(AppTheme.cardBackground, in: RoundedRectangle(cornerRadius: 16))
    }

    private func summaryMetric(title: String, value: String, color: Color) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(value)
                .font(.title2.weight(.bold).monospacedDigit())
                .foregroundStyle(color)
            Text(title)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .background(color.opacity(0.08), in: RoundedRectangle(cornerRadius: 12))
    }

    @ViewBuilder
    private func flaggedSection(_ report: LabPanelReport) -> some View {
        let flagged = evaluateEntries(in: report)
            .filter { $0.evaluation.status.isFlagged }
            .sorted { $0.evaluation.status.priority < $1.evaluation.status.priority }

        if !flagged.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                Text("Worth Discussing")
                    .font(.headline)
                    .padding(.horizontal, 4)

                ForEach(flagged, id: \.entry.id) { item in
                    NavigationLink {
                        MarkerDetailView(biomarker: item.biomarker, latestValue: item.entry.value)
                    } label: {
                        markerRow(item)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private var categoryFilterBar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                filterChip(title: "All", isSelected: selectedCategory == nil) {
                    selectedCategory = nil
                }
                ForEach(BiomarkerCategory.allCases) { category in
                    filterChip(title: category.shortTitle, isSelected: selectedCategory == category) {
                        selectedCategory = (selectedCategory == category) ? nil : category
                    }
                }
            }
            .padding(.horizontal, 2)
        }
    }

    private func filterChip(title: String, isSelected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.subheadline.weight(.medium))
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
                .background(
                    isSelected ? AppTheme.accent : AppTheme.cardBackground,
                    in: Capsule()
                )
                .foregroundStyle(isSelected ? .white : .primary)
        }
    }

    private func resultsSection(_ report: LabPanelReport) -> some View {
        let filtered = evaluateEntries(in: report).filter { item in
            guard let selectedCategory else { return true }
            return item.biomarker.category == selectedCategory
        }

        return VStack(alignment: .leading, spacing: 10) {
            Text(selectedCategory?.rawValue ?? "All Biomarkers")
                .font(.headline)
                .padding(.horizontal, 4)

            if filtered.isEmpty {
                Text("No markers in this category for the latest report.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .padding(16)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(AppTheme.cardBackground, in: RoundedRectangle(cornerRadius: 14))
            } else {
                ForEach(filtered, id: \.entry.id) { item in
                    NavigationLink {
                        MarkerDetailView(biomarker: item.biomarker, latestValue: item.entry.value)
                    } label: {
                        markerRow(item)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private func markerRow(_ item: EvaluatedEntry) -> some View {
        let displayVal = item.biomarker.convert(
            value: item.entry.value,
            from: .conventional,
            to: store.unitSystem
        )

        return VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(item.biomarker.name)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.primary)
                    Text("Ref: \(item.biomarker.formattedRange(for: store.biologicalSex, in: store.unitSystem))")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 4) {
                    Text("\(item.biomarker.format(value: displayVal, in: store.unitSystem)) \(item.biomarker.unit(for: store.unitSystem))")
                        .font(.subheadline.weight(.bold).monospacedDigit())
                        .foregroundStyle(.primary)
                    StatusBadge(status: item.evaluation.status)
                }
            }
            RangeGaugeBar(evaluation: item.evaluation, height: 8)
        }
        .padding(14)
        .background(AppTheme.cardBackground, in: RoundedRectangle(cornerRadius: 14))
    }

    private var emptyStateCard: some View {
        VStack(spacing: 14) {
            Image(systemName: "doc.text.magnifyingglass")
                .font(.system(size: 44))
                .foregroundStyle(AppTheme.accent)
            Text("No Lab Reports Yet")
                .font(.title3.weight(.bold))
            Text("Scan a paper lab report, import a PDF, or enter values manually. Everything stays privately on your device.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)

            HStack(spacing: 12) {
                Button("Import Labs") {
                    switchToImport()
                }
                .buttonStyle(.borderedProminent)

                Button("Load Sample") {
                    store.loadSampleData()
                }
                .buttonStyle(.bordered)
            }
        }
        .padding(24)
        .frame(maxWidth: .infinity)
        .background(AppTheme.cardBackground, in: RoundedRectangle(cornerRadius: 16))
    }

    private struct EvaluatedEntry {
        let entry: LabEntry
        let biomarker: Biomarker
        let evaluation: RangeEvaluator.Evaluation
    }

    private func evaluateEntries(in report: LabPanelReport) -> [EvaluatedEntry] {
        report.entries.compactMap { entry in
            guard let biomarker = store.database.biomarker(id: entry.biomarkerID) else { return nil }
            let evaluation = RangeEvaluator.evaluate(
                value: entry.value,
                for: biomarker,
                sex: store.biologicalSex
            )
            return EvaluatedEntry(entry: entry, biomarker: biomarker, evaluation: evaluation)
        }
    }
}

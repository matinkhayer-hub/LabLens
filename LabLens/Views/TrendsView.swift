import Charts
import SwiftUI

struct TrendsView: View {
    @Environment(LabStore.self) private var store
    @State private var selectedBiomarkerID: String = "vitamin_d"

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    let tracked = store.trackedBiomarkers()
                    if tracked.isEmpty {
                        ContentUnavailableView(
                            "No Trends Yet",
                            systemImage: "chart.xyaxis.line",
                            description: Text("Add at least two lab reports to visualize how your biomarkers change over time.")
                        )
                        .padding(.top, 40)
                    } else {
                        let activeMarker = tracked.first(where: { $0.id == selectedBiomarkerID }) ?? tracked[0]
                        let history = store.history(for: activeMarker.id)

                        markerPicker(tracked: tracked, activeID: activeMarker.id)
                        chartCard(marker: activeMarker, history: history)
                        historyList(marker: activeMarker, history: history)
                    }
                }
                .padding()
            }
            .background(AppTheme.screenBackground)
            .navigationTitle("Trends")
            .navigationDestination(for: String.self) { markerID in
                // The value comes from the store, so an open page never shows outdated data.
                if let marker = store.database.biomarker(id: markerID) {
                    MarkerDetailView(biomarker: marker)
                }
            }
        }
    }

    private func markerPicker(tracked: [Biomarker], activeID: String) -> some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(tracked) { marker in
                        let isSelected = marker.id == activeID
                        Button {
                            selectedBiomarkerID = marker.id
                        } label: {
                            Text(marker.shortName)
                                .font(.subheadline.weight(.medium))
                                .padding(.horizontal, 12)
                                .padding(.vertical, 8)
                                .background(isSelected ? AppTheme.accent : AppTheme.cardBackground, in: Capsule())
                                .foregroundStyle(isSelected ? .white : .primary)
                        }
                        .id(marker.id)
                    }
                }
            }
            .onAppear { proxy.scrollTo(activeID, anchor: .center) }
            .onChange(of: activeID) { _, newID in
                withAnimation { proxy.scrollTo(newID, anchor: .center) }
            }
        }
    }

    private func chartCard(
        marker: Biomarker,
        history: [(date: Date, value: Double, reportTitle: String)]
    ) -> some View {
        let range = marker.referenceRange(for: store.biologicalSex)
        let refLow = range.low.map { marker.convert(value: $0, from: .conventional, to: store.unitSystem) }
        let refHigh = range.high.map { marker.convert(value: $0, from: .conventional, to: store.unitSystem) }

        return VStack(alignment: .leading, spacing: 12) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(marker.name)
                        .font(.headline)
                    Text("Ref: \(marker.formattedRange(for: store.biologicalSex, in: store.unitSystem))")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                NavigationLink(value: marker.id) {
                    Text("Details")
                        .font(.caption.weight(.semibold))
                }
            }

            Chart {
                if let low = refLow, let high = refHigh {
                    RectangleMark(
                        yStart: .value("Low", low),
                        yEnd: .value("High", high)
                    )
                    .foregroundStyle(RangeStatus.normal.color.opacity(0.12))
                } else if let high = refHigh {
                    RuleMark(y: .value("Upper Limit", high))
                        .foregroundStyle(RangeStatus.normal.color.opacity(0.7))
                        .lineStyle(StrokeStyle(lineWidth: 1.5, dash: [4, 4]))
                } else if let low = refLow {
                    RuleMark(y: .value("Lower Limit", low))
                        .foregroundStyle(RangeStatus.normal.color.opacity(0.7))
                        .lineStyle(StrokeStyle(lineWidth: 1.5, dash: [4, 4]))
                }

                ForEach(Array(history.enumerated()), id: \.offset) { _, point in
                    let displayVal = marker.convert(value: point.value, from: .conventional, to: store.unitSystem)
                    LineMark(
                        x: .value("Date", point.date),
                        y: .value(marker.shortName, displayVal)
                    )
                    .foregroundStyle(AppTheme.accent)
                    .lineStyle(StrokeStyle(lineWidth: 2.5))

                    PointMark(
                        x: .value("Date", point.date),
                        y: .value(marker.shortName, displayVal)
                    )
                    .foregroundStyle(
                        RangeEvaluator.evaluate(value: point.value, for: marker, sex: store.biologicalSex).status.color
                    )
                    .symbolSize(80)
                }
            }
            .frame(height: 220)
        }
        .padding(16)
        .background(AppTheme.cardBackground, in: RoundedRectangle(cornerRadius: 16))
    }

    private func historyList(
        marker: Biomarker,
        history: [(date: Date, value: Double, reportTitle: String)]
    ) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Recorded Measurements")
                .font(.headline)
                .padding(.horizontal, 4)

            ForEach(Array(history.reversed().enumerated()), id: \.offset) { _, item in
                let eval = RangeEvaluator.evaluate(value: item.value, for: marker, sex: store.biologicalSex)
                let displayVal = marker.convert(value: item.value, from: .conventional, to: store.unitSystem)

                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(item.date.formatted(date: .abbreviated, time: .omitted))
                            .font(.subheadline.weight(.semibold))
                        Text(item.reportTitle)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    VStack(alignment: .trailing, spacing: 4) {
                        Text("\(marker.format(value: displayVal, in: store.unitSystem)) \(marker.unit(for: store.unitSystem))")
                            .font(.subheadline.weight(.bold).monospacedDigit())
                        StatusBadge(status: eval.status)
                    }
                }
                .padding(14)
                .background(AppTheme.cardBackground, in: RoundedRectangle(cornerRadius: 12))
            }
        }
    }
}

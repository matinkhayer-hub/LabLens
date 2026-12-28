import Charts
import SwiftUI

struct MarkerDetailView: View {
    @Environment(LabStore.self) private var store
    let biomarker: Biomarker
    var latestValue: Double?

    var body: some View {
        let history = store.history(for: biomarker.id)
        let currentValue = latestValue ?? history.last?.value

        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                headerCard(value: currentValue)

                if history.count >= 2 {
                    trendChartCard(history: history)
                }

                infoCard(title: "What It Measures", body: biomarker.plainSummary, icon: "text.book.closed.fill")
                infoCard(title: "Why It Is Tested", body: biomarker.whyTested, icon: "stethoscope")

                if let currentValue {
                    let status = RangeEvaluator.evaluate(value: currentValue, for: biomarker, sex: store.biologicalSex).status
                    if status == .low || status == .borderlineLow {
                        infoCard(title: "Common Reasons for Lower Values", body: biomarker.lowNotes, icon: "arrow.down.circle.fill")
                    } else if status == .high || status == .borderlineHigh {
                        infoCard(title: "Common Reasons for Higher Values", body: biomarker.highNotes, icon: "arrow.up.circle.fill")
                    } else {
                        infoCard(title: "If Low", body: biomarker.lowNotes, icon: "arrow.down.circle")
                        infoCard(title: "If High", body: biomarker.highNotes, icon: "arrow.up.circle")
                    }
                } else {
                    infoCard(title: "If Low", body: biomarker.lowNotes, icon: "arrow.down.circle")
                    infoCard(title: "If High", body: biomarker.highNotes, icon: "arrow.up.circle")
                }

                if !biomarker.questionsForDoctor.isEmpty {
                    VStack(alignment: .leading, spacing: 10) {
                        Label("Questions for Your Doctor", systemImage: "bubble.left.and.text.bubble.right.fill")
                            .font(.headline)
                            .foregroundStyle(AppTheme.accent)
                        ForEach(biomarker.questionsForDoctor, id: \.self) { question in
                            HStack(alignment: .top, spacing: 8) {
                                Text("•").bold()
                                Text(question)
                                    .font(.subheadline)
                            }
                        }
                    }
                    .padding(16)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(AppTheme.cardBackground, in: RoundedRectangle(cornerRadius: 14))
                }

                sourcesCard
                DisclaimerBanner()
            }
            .padding()
        }
        .background(AppTheme.screenBackground)
        .navigationTitle(biomarker.shortName)
        .navigationBarTitleDisplayMode(.inline)
    }

    private func headerCard(value: Double?) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Label(biomarker.category.rawValue, systemImage: biomarker.category.symbolName)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(AppTheme.accent)
                Spacer()
                Button {
                    store.unitSystem = store.unitSystem == .conventional ? .si : .conventional
                } label: {
                    Text(biomarker.unit(for: store.unitSystem))
                        .font(.caption.weight(.semibold))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(AppTheme.accent.opacity(0.12), in: Capsule())
                        .foregroundStyle(AppTheme.accent)
                }
            }

            Text(biomarker.name)
                .font(.title2.weight(.bold))

            if let value {
                let eval = RangeEvaluator.evaluate(
                    value: value,
                    for: biomarker,
                    sex: store.biologicalSex,
                    unitSystem: store.unitSystem
                )
                let displayValue = biomarker.convert(value: value, from: .conventional, to: store.unitSystem)

                HStack(alignment: .firstTextBaseline) {
                    Text(biomarker.format(value: displayValue, in: store.unitSystem))
                        .font(.system(size: 36, weight: .bold).monospacedDigit())
                    Text(biomarker.unit(for: store.unitSystem))
                        .font(.headline)
                        .foregroundStyle(.secondary)
                    Spacer()
                    StatusBadge(status: eval.status)
                }

                RangeGaugeBar(evaluation: eval, height: 12)

                Text(eval.deltaDescription)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Text("Reference (\(store.biologicalSex.rawValue)): \(biomarker.formattedRange(for: store.biologicalSex, in: store.unitSystem))")
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
        .padding(16)
        .background(AppTheme.cardBackground, in: RoundedRectangle(cornerRadius: 16))
    }

    private func trendChartCard(history: [(date: Date, value: Double, reportTitle: String)]) -> some View {
        let range = biomarker.referenceRange(for: store.biologicalSex)
        let refLow = range.low.map { biomarker.convert(value: $0, from: .conventional, to: store.unitSystem) }
        let refHigh = range.high.map { biomarker.convert(value: $0, from: .conventional, to: store.unitSystem) }

        return VStack(alignment: .leading, spacing: 10) {
            Text("Trend Over Time")
                .font(.headline)

            Chart {
                if let low = refLow, let high = refHigh {
                    RectangleMark(
                        yStart: .value("Low", low),
                        yEnd: .value("High", high)
                    )
                    .foregroundStyle(RangeStatus.normal.color.opacity(0.12))
                } else if let limit = refHigh ?? refLow {
                    RuleMark(y: .value("Limit", limit))
                        .foregroundStyle(RangeStatus.normal.color.opacity(0.7))
                        .lineStyle(StrokeStyle(lineWidth: 1.5, dash: [4, 4]))
                }

                ForEach(Array(history.enumerated()), id: \.offset) { _, point in
                    let yVal = biomarker.convert(value: point.value, from: .conventional, to: store.unitSystem)
                    LineMark(
                        x: .value("Date", point.date),
                        y: .value("Value", yVal)
                    )
                    .foregroundStyle(AppTheme.accent)
                    .lineStyle(StrokeStyle(lineWidth: 2.5))

                    PointMark(
                        x: .value("Date", point.date),
                        y: .value("Value", yVal)
                    )
                    .foregroundStyle(AppTheme.accent)
                }
            }
            .frame(height: 180)
        }
        .padding(16)
        .background(AppTheme.cardBackground, in: RoundedRectangle(cornerRadius: 14))
    }

    private func infoCard(title: String, body: String, icon: String) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Label(title, systemImage: icon)
                .font(.headline)
                .foregroundStyle(.primary)
            Text(body)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(AppTheme.cardBackground, in: RoundedRectangle(cornerRadius: 14))
    }

    private var sourcesCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label("Clinical Sources", systemImage: "checkmark.shield.fill")
                .font(.headline)
                .foregroundStyle(AppTheme.accent)

            ForEach(biomarker.citations) { citation in
                if let url = URL(string: citation.url) {
                    Link(destination: url) {
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(citation.title)
                                    .font(.subheadline.weight(.medium))
                                    .foregroundStyle(.primary)
                                Text(citation.source)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                            Image(systemName: "arrow.up.right.square")
                                .foregroundStyle(AppTheme.accent)
                        }
                    }
                }
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(AppTheme.cardBackground, in: RoundedRectangle(cornerRadius: 14))
    }
}

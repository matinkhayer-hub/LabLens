import PhotosUI
import SwiftUI
import UniformTypeIdentifiers

struct ImportView: View {
    @Environment(LabStore.self) private var store
    @State private var selectedPhotoItem: PhotosPickerItem?
    @State private var showPDFPicker = false
    @State private var showManualEntry = false
    @State private var pastedText = ""
    @State private var isProcessing = false
    @State private var errorMessage: String?
    @State private var parsedDrafts: [ParsedLabDraft] = []
    @State private var showReviewSheet = false

    let onSaved: () -> Void

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    privacyCard

                    VStack(spacing: 12) {
                        PhotosPicker(selection: $selectedPhotoItem, matching: .images) {
                            ImportActionRow(
                                icon: "photo.on.rectangle.angled",
                                title: "Scan Lab Photo",
                                subtitle: "On-device Vision OCR reads printed lab sheets."
                            )
                        }
                        .buttonStyle(.plain)

                        Button {
                            showPDFPicker = true
                        } label: {
                            ImportActionRow(
                                icon: "doc.fill",
                                title: "Import PDF Report",
                                subtitle: "Works with digital and scanned PDFs offline."
                            )
                        }
                        .buttonStyle(.plain)

                        Button {
                            showManualEntry = true
                        } label: {
                            ImportActionRow(
                                icon: "square.and.pencil",
                                title: "Manual Entry",
                                subtitle: "Enter a single marker or quick panel values."
                            )
                        }
                        .buttonStyle(.plain)
                    }

                    pasteTextCard

                    if isProcessing {
                        HStack(spacing: 10) {
                            ProgressView()
                            Text("Reading lab values on-device...")
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                        }
                        .padding()
                    }

                    if let errorMessage {
                        Text(errorMessage)
                            .font(.subheadline)
                            .foregroundStyle(RangeStatus.high.color)
                            .padding(12)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(RangeStatus.high.backgroundColor, in: RoundedRectangle(cornerRadius: 12))
                    }
                }
                .padding()
            }
            .background(AppTheme.screenBackground)
            .navigationTitle("Import")
            .onChange(of: selectedPhotoItem) { _, newItem in
                guard let newItem else { return }
                Task { await handlePhotoSelection(newItem) }
            }
            .fileImporter(
                isPresented: $showPDFPicker,
                allowedContentTypes: [.pdf],
                allowsMultipleSelection: false
            ) { result in
                switch result {
                case .success(let urls):
                    if let url = urls.first {
                        Task { await handlePDFSelection(url) }
                    }
                case .failure(let error):
                    errorMessage = error.localizedDescription
                }
            }
            .sheet(isPresented: $showManualEntry) {
                ManualEntryView(onSaved: onSaved)
            }
            .sheet(isPresented: $showReviewSheet) {
                ReviewImportedResultsView(drafts: $parsedDrafts) {
                    onSaved()
                }
            }
        }
    }

    private var privacyCard: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: "lock.shield.fill")
                .font(.title2)
                .foregroundStyle(RangeStatus.normal.color)
            VStack(alignment: .leading, spacing: 3) {
                Text("100% On-Device Processing")
                    .font(.subheadline.weight(.semibold))
                Text("Photos and PDFs are parsed locally with Apple Vision & PDFKit. Nothing is uploaded to any server.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RangeStatus.normal.color.opacity(0.08), in: RoundedRectangle(cornerRadius: 14))
    }

    private struct ImportActionRow: View {
        let icon: String
        let title: String
        let subtitle: String

        var body: some View {
            HStack(spacing: 14) {
                Image(systemName: icon)
                    .font(.title2)
                    .foregroundStyle(AppTheme.accent)
                    .frame(width: 44, height: 44)
                    .background(AppTheme.accent.opacity(0.12), in: RoundedRectangle(cornerRadius: 12))

                VStack(alignment: .leading, spacing: 3) {
                    Text(title)
                        .font(.headline)
                        .foregroundStyle(.primary)
                    Text(subtitle)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.tertiary)
            }
            .padding(14)
            .background(AppTheme.cardBackground, in: RoundedRectangle(cornerRadius: 14))
        }
    }

    private var pasteTextCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Or Paste Lab Text")
                .font(.headline)
            Text("Paste lines copied from a patient portal (e.g. \"LDL 118 mg/dL\").")
                .font(.caption)
                .foregroundStyle(.secondary)

            TextEditor(text: $pastedText)
                .frame(minHeight: 110)
                .padding(8)
                .background(Color(.systemBackground), in: RoundedRectangle(cornerRadius: 10))
                .overlay(
                    RoundedRectangle(cornerRadius: 10)
                        .stroke(Color.secondary.opacity(0.2))
                )

            HStack {
                Button("Parse Text") {
                    parseRawText(pastedText)
                }
                .buttonStyle(.borderedProminent)
                .disabled(pastedText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)

                Button("Try Example") {
                    pastedText = """
                    Hemoglobin 14.1 g/dL (13.5-17.5)
                    WBC 6.2 K/uL
                    LDL Cholesterol 128 mg/dL
                    HDL Cholesterol 54 mg/dL
                    Triglycerides 145 mg/dL
                    Fasting Glucose 98 mg/dL
                    HbA1c 5.6 %
                    TSH 2.3 uIU/mL
                    Vitamin D 24 ng/mL
                    Ferritin 62 ng/mL
                    """
                }
                .buttonStyle(.bordered)
            }
        }
        .padding(14)
        .background(AppTheme.cardBackground, in: RoundedRectangle(cornerRadius: 14))
    }

    private func handlePhotoSelection(_ item: PhotosPickerItem) async {
        isProcessing = true
        errorMessage = nil
        defer {
            isProcessing = false
            selectedPhotoItem = nil
        }

        do {
            guard let data = try await item.loadTransferable(type: Data.self),
                  let image = UIImage(data: data) else {
                errorMessage = "Could not read the selected image."
                return
            }
            let text = try await DocumentImportService.recognizeText(in: image)
            parseRawText(text)
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func handlePDFSelection(_ url: URL) async {
        isProcessing = true
        errorMessage = nil
        defer { isProcessing = false }

        do {
            let text = try await DocumentImportService.extractText(fromPDF: url)
            parseRawText(text)
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func parseRawText(_ text: String) {
        let drafts = LabReportParser.parse(rawText: text, database: store.database)
        if drafts.isEmpty {
            errorMessage = "No supported biomarkers were detected. Try a clearer image or use Manual Entry."
        } else {
            errorMessage = nil
            parsedDrafts = drafts
            showReviewSheet = true
        }
    }
}

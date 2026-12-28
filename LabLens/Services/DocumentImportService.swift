import Foundation

#if os(iOS)
import ImageIO
import PDFKit
import UIKit
import Vision

public enum DocumentImportError: LocalizedError {
    case unreadableDocument
    case noTextFound

    public var errorDescription: String? {
        switch self {
        case .unreadableDocument:
            return "Could not open the selected file. Please try another PDF or photo."
        case .noTextFound:
            return "No readable text was found. Make sure the lab sheet is well-lit and flat."
        }
    }
}

public enum DocumentImportService {
    /// Extracts text from a PDF on-device. Falls back to Vision OCR if the PDF is scanned images.
    public static func extractText(fromPDF url: URL) async throws -> String {
        let accessed = url.startAccessingSecurityScopedResource()
        defer {
            if accessed { url.stopAccessingSecurityScopedResource() }
        }

        guard let document = PDFDocument(url: url) else {
            throw DocumentImportError.unreadableDocument
        }

        var collected = ""
        for index in 0..<document.pageCount {
            guard let page = document.page(at: index) else { continue }
            if let text = page.string?.trimmingCharacters(in: .whitespacesAndNewlines), !text.isEmpty {
                collected += text + "\n"
            }
        }

        if !collected.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return collected
        }

        // Scanned PDF fallback: render each page to an image and run Vision OCR.
        var ocrText = ""
        for index in 0..<min(document.pageCount, 8) {
            guard let page = document.page(at: index) else { continue }
            let bounds = page.bounds(for: .mediaBox)
            let scale: CGFloat = 2.0
            let size = CGSize(width: bounds.width * scale, height: bounds.height * scale)
            let renderer = UIGraphicsImageRenderer(size: size)
            let image = renderer.image { ctx in
                UIColor.white.set()
                ctx.fill(CGRect(origin: .zero, size: size))
                ctx.cgContext.translateBy(x: 0, y: size.height)
                ctx.cgContext.scaleBy(x: scale, y: -scale)
                page.draw(with: .mediaBox, to: ctx.cgContext)
            }
            let pageText = try await recognizeText(in: image)
            ocrText += pageText + "\n"
        }

        guard !ocrText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw DocumentImportError.noTextFound
        }
        return ocrText
    }

    /// Runs on-device Vision OCR on a photo or scanned image.
    public static func recognizeText(in image: UIImage) async throws -> String {
        guard let cgImage = image.cgImage else {
            throw DocumentImportError.unreadableDocument
        }

        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.usesLanguageCorrection = false

        let handler = VNImageRequestHandler(
            cgImage: cgImage,
            orientation: CGImagePropertyOrientation(image.imageOrientation),
            options: [:]
        )
        try handler.perform([request])

        let pieces = (request.results ?? []).compactMap { observation -> OCRTextPiece? in
            guard let text = observation.topCandidates(1).first?.string else { return nil }
            let run = observation.topRight.x - observation.topLeft.x
            let slope = run > 0 ? (observation.topRight.y - observation.topLeft.y) / run : 0
            return OCRTextPiece(text: text, box: observation.boundingBox, slope: slope)
        }
        return LabReportParser.assembleRows(from: pieces)
    }
}

private extension CGImagePropertyOrientation {
    init(_ orientation: UIImage.Orientation) {
        switch orientation {
        case .up: self = .up
        case .down: self = .down
        case .left: self = .left
        case .right: self = .right
        case .upMirrored: self = .upMirrored
        case .downMirrored: self = .downMirrored
        case .leftMirrored: self = .leftMirrored
        case .rightMirrored: self = .rightMirrored
        @unknown default: self = .up
        }
    }
}
#endif

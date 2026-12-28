<p align="center">
  <img src="assets/banner.png" alt="LabLens Banner" width="100%" />
</p>

# LabLens

**LabLens** is a privacy-first, offline iOS app (SwiftUI) that helps you understand your blood test results with visual reference ranges, plain-language explanations, clinical citations, and longitudinal trends.

<p>
  <img src="https://img.shields.io/badge/Platform-iOS%2017%2B-0E869C?style=flat-square&logo=apple" alt="iOS 17+" />
  <img src="https://img.shields.io/badge/Swift-6.0-F05138?style=flat-square&logo=swift&logoColor=white" alt="Swift 6" />
  <img src="https://img.shields.io/badge/Privacy-100%25%20On--Device-149E6B?style=flat-square" alt="100% On-Device" />
  <img src="https://img.shields.io/badge/License-MIT-lightgrey?style=flat-square" alt="MIT License" />
</p>

> **Disclaimer:** LabLens is an educational tool and does **not** provide medical advice or diagnoses. Always compare values with the reference range printed on your laboratory report and discuss results with a qualified clinician.

## Features

- **100% On-Device Import:**
  - Scan paper lab photos using **Apple Vision** OCR (`VNRecognizeTextRequest`).
  - Import digital or scanned **PDF reports** using **PDFKit** with automatic OCR fallback.
  - **Paste text** copied from patient portals, with a built-in example.
  - **Manual entry** with live range status preview.
- **Visual Range Gauges:** Color-coded bars showing *Low*, *Borderline*, *In Range*, and *High* status relative to sex-aware reference ranges.
- **US ↔ SI Unit Conversion:** Toggle between conventional (US) and SI (International) units instantly across reports, charts, and the library.
- **Longitudinal Trends (`Swift Charts`):** Track any biomarker across multiple lab dates with shaded reference bands.
- **Evidence-Based Library:** 32 core biomarkers across 8 panels (CBC, Lipid Panel, Metabolic & Glucose, Thyroid, Liver, Kidney, Electrolytes, Iron & Vitamins) with plain-language summaries, questions for your doctor, and links to **MedlinePlus / NIH / NIDDK / ODS**.
- **Visit Prep Summary:** One-tap shareable summary of flagged markers and suggested questions for your next appointment.
- **Private by Design:** All reports stay locally on your device with iOS file protection—zero cloud uploads or analytics.

## Project Structure

```text
LabLens/
├── LabLens.xcodeproj/          # Xcode iOS app project (iOS 17+, Swift 6)
├── Package.swift               # SwiftPM package for LabLensCore & unit tests
├── LabLens/
│   ├── LabLensApp.swift        # App entry point
│   ├── Models/                 # Biomarker, LabPanelReport, SampleData
│   ├── Resources/
│   │   └── biomarkers.json     # 32 curated biomarkers with clinical citations
│   ├── Services/               # BiomarkerDatabase, RangeEvaluator, LabReportParser,
│   │                           # DocumentImportService (Vision/PDFKit), LabStore, VisitSummaryExporter
│   ├── Views/                  # Dashboard, MarkerDetail, Trends, Import, Review,
│   │                           # ManualEntry, Library, Settings + UI components
│   └── Helpers/                # Theme & status colors
└── Tests/LabLensCoreTests/     # Unit tests for database, conversions, ranges, parser & exporter
```

## Running Tests & Building

### 1. Run Core Unit Tests (SwiftPM)
```bash
swift test
```

### 2. Open in Xcode
Open `LabLens.xcodeproj` in Xcode 16+ (or newer), select an iOS 17+ Simulator or device, and press **Run** (`⌘R`).

### 3. Build for iOS Simulator via CLI
```bash
xcodebuild -project LabLens.xcodeproj -scheme LabLens -destination 'generic/platform=iOS Simulator' build
```

## License

MIT

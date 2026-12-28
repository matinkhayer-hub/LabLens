import Foundation

public final class BiomarkerDatabase: @unchecked Sendable {
    public static let shared = BiomarkerDatabase()

    public let all: [Biomarker]
    private let byID: [String: Biomarker]
    private let aliasEntries: [(alias: String, biomarker: Biomarker)]

    public init(bundle: Bundle? = nil) {
        let resolvedURL: URL? = {
            if let bundle, let url = bundle.url(forResource: "biomarkers", withExtension: "json") {
                return url
            }
            if let mainURL = Bundle.main.url(forResource: "biomarkers", withExtension: "json") {
                return mainURL
            }
            #if SWIFT_PACKAGE
            return Bundle.module.url(forResource: "biomarkers", withExtension: "json")
            #else
            return nil
            #endif
        }()

        guard let url = resolvedURL,
              let data = try? Data(contentsOf: url),
              let decoded = try? JSONDecoder().decode([Biomarker].self, from: data) else {
            self.all = []
            self.byID = [:]
            self.aliasEntries = []
            return
        }

        self.all = decoded
        self.byID = Dictionary(uniqueKeysWithValues: decoded.map { ($0.id, $0) })

        var pairs: [(String, Biomarker)] = []
        for marker in decoded {
            var seen = Set<String>()
            let candidates = [marker.name, marker.shortName] + marker.aliases
            for raw in candidates {
                let normalized = Self.normalizeAlias(raw)
                if !normalized.isEmpty && seen.insert(normalized).inserted {
                    pairs.append((normalized, marker))
                }
            }
        }
        // Longer aliases first so "free t4" matches before "t4", "hemoglobin a1c" before "hemoglobin".
        self.aliasEntries = pairs.sorted { $0.0.count > $1.0.count }
    }

    public func biomarker(id: String) -> Biomarker? {
        byID[id]
    }

    public func biomarkers(in category: BiomarkerCategory) -> [Biomarker] {
        all.filter { $0.category == category }
    }

    public func search(_ query: String) -> [Biomarker] {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !trimmed.isEmpty else { return all }
        return all.filter { marker in
            marker.name.lowercased().contains(trimmed)
                || marker.shortName.lowercased().contains(trimmed)
                || marker.category.rawValue.lowercased().contains(trimmed)
                || marker.aliases.contains(where: { $0.lowercased().contains(trimmed) })
        }
    }

    /// Finds the best-matching biomarker alias inside a line of text using word-boundary awareness.
    public func matchInLine(_ line: String) -> Biomarker? {
        matchDetailInLine(line)?.biomarker
    }

    /// Finds the best-matching biomarker and the normalized alias phrase that matched.
    public func matchDetailInLine(_ line: String) -> (biomarker: Biomarker, alias: String)? {
        let lower = Self.normalizeAlias(line)
        guard !lower.isEmpty else { return nil }
        for (alias, marker) in aliasEntries {
            if Self.containsWholePhrase(lower, phrase: alias) {
                // Prevent "Vitamin K" from falsely matching Potassium ("k").
                if marker.id == "potassium" && alias == "k" && lower.contains("vitamin k") {
                    continue
                }
                return (marker, alias)
            }
        }
        return nil
    }

    static func normalizeAlias(_ text: String) -> String {
        text.lowercased()
            .replacingOccurrences(of: "µ", with: "u")
            .replacingOccurrences(of: "μ", with: "u")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func containsWholePhrase(_ text: String, phrase: String) -> Bool {
        var searchStart = text.startIndex
        while let range = text.range(of: phrase, range: searchStart..<text.endIndex) {
            let beforeOK: Bool
            if range.lowerBound == text.startIndex {
                beforeOK = true
            } else {
                let prev = text[text.index(before: range.lowerBound)]
                beforeOK = !prev.isLetter && !prev.isNumber
            }

            let afterOK: Bool
            if range.upperBound == text.endIndex {
                afterOK = true
            } else {
                let next = text[range.upperBound]
                afterOK = !next.isLetter && !next.isNumber
            }

            if beforeOK && afterOK {
                return true
            }
            searchStart = range.upperBound
        }
        return false
    }
}

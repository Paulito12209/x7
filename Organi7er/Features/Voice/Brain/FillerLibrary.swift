import Foundation

/// Ebene eines Füllsatzes (siehe PLAN-VOICE.md, Abschnitt 3).
enum FillerTier: String, Sendable, CaseIterable, Codable {
    case ack        // sofort nach Sprechpause (~0,3 s)
    case thinking   // LLM braucht > ~1,2 s
    case long       // Wartezeit > ~4 s
}

struct Filler: Sendable, Identifiable, Hashable {
    /// Stabil: "de.thinking.zusammenfassen.3"
    let id: String
    let tier: FillerTier
    let category: String
    let language: String      // "de" | "en"
    let template: String      // enthält evtl. {name}

    var usesName: Bool { template.contains("{name}") }

    /// Setzt den Namen ein. Ohne Namen entfällt der Platzhalter samt Satzzeichen davor.
    func text(name: String?) -> String {
        let n = name?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        if !n.isEmpty { return template.replacingOccurrences(of: "{name}", with: n) }
        var s = template.replacingOccurrences(of: ", {name}", with: "")
        s = s.replacingOccurrences(of: " {name}", with: "")
        s = s.replacingOccurrences(of: "{name}", with: "")
        return s
    }
}

/// Lädt `fillers.json` aus dem Bundle. Unveränderlich, damit `Sendable`.
struct FillerLibrary: Sendable {
    private let all: [Filler]

    init(fillers: [Filler]) { self.all = fillers }

    init(data: Data) throws {
        // Aufbau: sprache → ebene → kategorie → [text]
        let raw = try JSONDecoder().decode([String: [String: [String: [String]]]].self, from: data)
        var out: [Filler] = []
        for lang in raw.keys.sorted() {
            for (tierKey, cats) in raw[lang]! {
                guard let tier = FillerTier(rawValue: tierKey) else { continue }
                for cat in cats.keys.sorted() {
                    for (i, t) in cats[cat]!.enumerated() {
                        out.append(Filler(id: "\(lang).\(tierKey).\(cat).\(i)", tier: tier,
                                          category: cat, language: lang, template: t))
                    }
                }
            }
        }
        self.all = out
    }

    static func bundled(bundle: Bundle = .main) throws -> FillerLibrary {
        guard let url = bundle.url(forResource: "fillers", withExtension: "json") else {
            throw CocoaError(.fileNoSuchFile)
        }
        return try FillerLibrary(data: Data(contentsOf: url))
    }

    var count: Int { all.count }

    func fillers(language: String, tier: FillerTier, categories: Set<String>? = nil) -> [Filler] {
        all.filter {
            $0.language == language && $0.tier == tier
                && (categories == nil || categories!.contains($0.category))
        }
    }

    /// Kategorien je Sprache (z. B. "zusammenfassen" / "summarize") – für kontextabhängige Auswahl.
    func categories(language: String, tier: FillerTier) -> [String] {
        Array(Set(fillers(language: language, tier: tier).map(\.category))).sorted()
    }
}

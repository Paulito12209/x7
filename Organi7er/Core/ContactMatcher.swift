import Foundation

/// Findet im Composer-Text einen Kontakt („Günter besuchen“ → Günther, „Mamas Geburtstag“ → Mama).
/// Vergleich ohne Groß-/Kleinschreibung und Akzente, „th“ = „t“, Genitiv-s wird ignoriert,
/// ab 5 Buchstaben ist ein Tippfehler erlaubt.
enum ContactMatcher {
    static func match(in text: String, contacts: [Contact]) -> Contact? {
        let words = tokens(text)
        guard !words.isEmpty else { return nil }
        var best: (contact: Contact, score: Int)?
        for c in contacts where !c.name.trimmingCharacters(in: .whitespaces).isEmpty {
            for name in [c.name] + c.aliases {
                guard let score = score(name: name, in: words), score > (best?.score ?? 0) else { continue }
                best = (c, score)
            }
        }
        return best?.contact
    }

    /// Kommt „Geburtstag“ im Text vor? (dann wird der Geburtstag des Kontakts als Datum vorgeschlagen)
    static func mentionsBirthday(_ text: String) -> Bool {
        tokens(text).contains { $0.hasPrefix("geburtstag") || $0 == "bday" }
    }

    // MARK: - Intern

    /// Punktzahl: exakter Treffer > ohne Genitiv-s > mit Tippfehler; mehrteilige Namen zählen mehr.
    private static func score(name: String, in words: [String]) -> Int? {
        let parts = tokens(name)
        guard !parts.isEmpty else { return nil }
        // Ganzer Name als Wortfolge („Onkel G“, „Maria Schmidt“).
        if parts.count > 1, contains(words, sequence: parts) { return 100 + parts.count }
        // Einzelnes Wort: Vorname bzw. erstes Wort des Namens.
        let first = parts[0]
        guard first.count >= 2 else { return nil }
        var best: Int?
        for w in words {
            let s: Int?
            if w == first { s = 50 }
            else if w.hasSuffix("s"), String(w.dropLast()) == first { s = 40 }
            else if first.count >= 5, distance(w, first) <= 1 { s = 20 }
            else { s = nil }
            if let s, s > (best ?? 0) { best = s }
        }
        return best
    }

    private static func contains(_ words: [String], sequence: [String]) -> Bool {
        guard words.count >= sequence.count else { return false }
        for i in 0...(words.count - sequence.count) where Array(words[i..<(i + sequence.count)]) == sequence { return true }
        return false
    }

    /// Kleinbuchstaben, ohne Akzente (ü → u), „th“ → „t“, nur Buchstaben/Ziffern.
    static func tokens(_ s: String) -> [String] {
        s.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: Locale(identifier: "de_DE"))
            .replacingOccurrences(of: "th", with: "t")
            .components(separatedBy: CharacterSet.alphanumerics.inverted)
            .filter { !$0.isEmpty }
    }

    /// Levenshtein-Abstand (kurze Wörter, daher einfache Tabelle).
    private static func distance(_ a: String, _ b: String) -> Int {
        let a = Array(a), b = Array(b)
        if abs(a.count - b.count) > 1 { return 2 }
        var prev = Array(0...b.count)
        for i in 1...max(a.count, 1) where !a.isEmpty {
            var cur = [i] + Array(repeating: 0, count: b.count)
            for j in 1...max(b.count, 1) where !b.isEmpty {
                cur[j] = min(prev[j] + 1, cur[j - 1] + 1, prev[j - 1] + (a[i - 1] == b[j - 1] ? 0 : 1))
            }
            prev = cur
        }
        return prev[b.count]
    }
}

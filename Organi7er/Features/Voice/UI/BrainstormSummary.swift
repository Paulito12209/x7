import Foundation

/// Einfache lokale Heuristik für Titel, Zusammenfassung und Vorschläge.
/// Später kann das LLM-Paket das ersetzen; die Struktur bleibt gleich.
struct BrainstormSuggestion: Identifiable {
    enum Kind { case task, event }
    let id = UUID()
    var kind: Kind
    var title: String
    var date: Date? = nil
    var include = true
}

struct BrainstormSummary {
    var title: String
    var body: String
    var suggestions: [BrainstormSuggestion]

    static func make(from turns: [ChatTurn]) -> BrainstormSummary {
        let user = turns.filter { $0.role == .user }.map(\.text)
        let first = user.first ?? "Brainstorm"
        let words = first.split(separator: " ").prefix(6).joined(separator: " ")
        let title = words.isEmpty ? "Brainstorm" : words
        let body = user.map { "• \($0)" }.joined(separator: "\n")

        var suggestions: [BrainstormSuggestion] = []
        for line in user {
            let l = line.lowercased()
            if l.contains("termin") || l.contains("um ") && l.contains("uhr") || l.contains("morgen") {
                suggestions.append(.init(kind: .event, title: line))
            } else if l.contains("muss") || l.contains("soll") || l.contains("aufgabe") || l.contains("erledigen") {
                suggestions.append(.init(kind: .task, title: line))
            }
        }
        return BrainstormSummary(title: title, body: body, suggestions: suggestions)
    }
}

extension BrainstormSummary {
    /// Mapping der Guided-Generation-Zusammenfassung.
    init(generated g: GeneratedBrainstormSummary) {
        var suggestions: [BrainstormSuggestion] = []
        for t in g.tasks where !t.title.isEmpty {
            suggestions.append(.init(kind: .task, title: t.title, date: VoiceToolDates.parse(t.dueDate)))
        }
        for e in g.events where !e.title.isEmpty {
            suggestions.append(.init(kind: .event, title: e.title, date: VoiceToolDates.parse(e.start)))
        }
        self.init(title: g.title, body: g.summary, suggestions: suggestions)
    }

    /// Erst Foundation Models, sonst Heuristik.
    static func generate(from turns: [ChatTurn], userName: String?) async -> BrainstormSummary {
        if FoundationModelsLLM.unavailabilityReason() == nil,
           let g = try? await FoundationModelsLLM().summarize(history: turns, userName: userName) {
            return BrainstormSummary(generated: g)
        }
        return make(from: turns)
    }
}

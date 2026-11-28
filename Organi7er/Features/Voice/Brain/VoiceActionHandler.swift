import Foundation
import FoundationModels

// Schnittstelle für Aktionen, die der Assistent im Gespräch auslösen darf.
// Die Implementierung (SwiftData) kommt später; hier nur Protokoll + Datenformen.

struct VoiceNoteDraft: Sendable {
    let title: String
    let body: String
}

struct VoiceTaskDraft: Sendable {
    let title: String
    let dueDate: Date?
}

struct VoiceEventDraft: Sendable {
    let title: String
    let start: Date
    let end: Date?
}

protocol VoiceActionHandler: Sendable {
    /// Gibt eine kurze Bestätigung zurück, die der Assistent dem Modell als Tool-Ergebnis sieht.
    func createNote(_ draft: VoiceNoteDraft) async throws -> String
    func createTask(_ draft: VoiceTaskDraft) async throws -> String
    func createEvent(_ draft: VoiceEventDraft) async throws -> String
}

// MARK: - Guided Generation: Zusammenfassung am Ende des Brainstormings

@Generable
struct GeneratedBrainstormSummary: Sendable {
    @Guide(description: "Kurzer, treffender Titel für die Notiz, höchstens sechs Wörter")
    var title: String
    @Guide(description: "Zusammenfassung der wichtigsten Gedanken in drei bis sechs Sätzen, in der Sprache des Nutzers")
    var summary: String
    @Guide(description: "Aufgaben, die der Nutzer erledigen möchte. Leer, wenn keine genannt wurden.")
    var tasks: [SuggestedTask]
    @Guide(description: "Termine, die der Nutzer genannt hat. Leer, wenn keine genannt wurden.")
    var events: [SuggestedEvent]
}

@Generable
struct SuggestedTask: Sendable {
    @Guide(description: "Aufgabe als kurzer Imperativ")
    var title: String
    @Guide(description: "Fälligkeit im Format yyyy-MM-dd, nur wenn der Nutzer ein Datum genannt hat")
    var dueDate: String?
}

@Generable
struct SuggestedEvent: Sendable {
    @Guide(description: "Titel des Termins")
    var title: String
    @Guide(description: "Beginn im Format yyyy-MM-dd'T'HH:mm (lokale Zeit)")
    var start: String
    @Guide(description: "Ende im Format yyyy-MM-dd'T'HH:mm, nur wenn genannt")
    var end: String?
}

// MARK: - Tools für LanguageModelSession

enum VoiceToolDates {
    static func parse(_ s: String?) -> Date? {
        guard let s, !s.isEmpty else { return nil }
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        for fmt in ["yyyy-MM-dd'T'HH:mm", "yyyy-MM-dd"] {
            f.dateFormat = fmt
            if let d = f.date(from: s) { return d }
        }
        return nil
    }
}

struct CreateNoteTool: Tool {
    let handler: any VoiceActionHandler
    let name = "createNote"
    let description = "Legt eine Notiz an, wenn der Nutzer ausdrücklich darum bittet, etwas festzuhalten."

    @Generable
    struct Arguments {
        @Guide(description: "Kurzer Titel")
        var title: String
        @Guide(description: "Inhalt der Notiz")
        var body: String
    }

    func call(arguments: Arguments) async throws -> String {
        try await handler.createNote(VoiceNoteDraft(title: arguments.title, body: arguments.body))
    }
}

struct CreateTaskTool: Tool {
    let handler: any VoiceActionHandler
    let name = "createTask"
    let description = "Legt eine Aufgabe an, wenn der Nutzer ausdrücklich darum bittet."

    @Generable
    struct Arguments {
        @Guide(description: "Aufgabe als kurzer Imperativ")
        var title: String
        @Guide(description: "Fälligkeit yyyy-MM-dd, nur wenn genannt")
        var dueDate: String?
    }

    func call(arguments: Arguments) async throws -> String {
        try await handler.createTask(VoiceTaskDraft(title: arguments.title,
                                                    dueDate: VoiceToolDates.parse(arguments.dueDate)))
    }
}

struct CreateEventTool: Tool {
    let handler: any VoiceActionHandler
    let name = "createEvent"
    let description = "Legt einen Termin an, wenn der Nutzer ausdrücklich darum bittet."

    @Generable
    struct Arguments {
        @Guide(description: "Titel des Termins")
        var title: String
        @Guide(description: "Beginn yyyy-MM-dd'T'HH:mm (lokale Zeit)")
        var start: String
        @Guide(description: "Ende yyyy-MM-dd'T'HH:mm, nur wenn genannt")
        var end: String?
    }

    func call(arguments: Arguments) async throws -> String {
        guard let start = VoiceToolDates.parse(arguments.start) else {
            return "Der Beginn war unklar. Frag den Nutzer nach Datum und Uhrzeit."
        }
        return try await handler.createEvent(VoiceEventDraft(title: arguments.title, start: start,
                                                             end: VoiceToolDates.parse(arguments.end)))
    }
}

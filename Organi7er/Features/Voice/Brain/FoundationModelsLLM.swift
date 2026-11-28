import Foundation
import FoundationModels

enum VoiceBrainError: LocalizedError {
    case modelUnavailable(String)

    var errorDescription: String? {
        switch self {
        case .modelUnavailable(let why): return why
        }
    }
}

struct VoicePersona: Sendable {
    var assistantName: String = "James"
    var language: String = "de"   // "de" | "en"
}

/// `ConversationLLM` auf Basis von Apple Foundation Models (on-device).
/// Liefert die Antwort satzweise: jeder Stream-Wert ist ein vollständiger Satz.
struct FoundationModelsLLM: ConversationLLM {
    let persona: VoicePersona
    let actions: (any VoiceActionHandler)?

    init(persona: VoicePersona = VoicePersona(), actions: (any VoiceActionHandler)? = nil) {
        self.persona = persona
        self.actions = actions
    }

    // MARK: Verfügbarkeit

    /// nil = verfügbar, sonst verständliche Erklärung.
    static func unavailabilityReason(language: String = "de") -> String? {
        switch SystemLanguageModel.default.availability {
        case .available:
            return nil
        case .unavailable(let reason):
            let de = language == "de"
            switch reason {
            case .deviceNotEligible:
                return de ? "Dieses Gerät unterstützt Apple Intelligence nicht."
                          : "This device doesn't support Apple Intelligence."
            case .appleIntelligenceNotEnabled:
                return de ? "Apple Intelligence ist ausgeschaltet. Aktiviere es in den Einstellungen."
                          : "Apple Intelligence is turned off. Enable it in Settings."
            case .modelNotReady:
                return de ? "Das Sprachmodell wird noch geladen. Versuche es gleich noch einmal."
                          : "The language model is still downloading. Try again shortly."
            @unknown default:
                return de ? "Das Sprachmodell ist nicht verfügbar." : "The language model is unavailable."
            }
        }
    }

    static var isAvailable: Bool { unavailabilityReason() == nil }

    // MARK: Prompt

    static func instructions(persona: VoicePersona, userName: String?) -> String {
        let name = userName?.trimmingCharacters(in: .whitespacesAndNewlines)
        let hasName = !(name ?? "").isEmpty
        if persona.language == "en" {
            return """
            You are \(persona.assistantName), a warm, curious thinking partner in a spoken brainstorm. \
            Everything you write is read aloud, so write like you talk.
            - Use short sentences. Two to four sentences per answer, never a monologue.
            - Ask one follow-up question instead of lecturing.
            - No lists, no markdown, no emoji, no stage directions.
            - \(hasName ? "The user is called \(name!). Use the name now and then, not in every answer." : "You don't know the user's name; don't invent one.")
            - Never say you are an AI or a language model. If asked who you are, say you are \(persona.assistantName).
            - Build on the user's ideas, add one fresh angle, and keep things moving.
            - Only create notes, tasks or events with your tools when the user explicitly asks.
            """
        }
        return """
        Du bist \(persona.assistantName), ein warmherziger, neugieriger Denkpartner in einem gesprochenen Brainstorming. \
        Alles, was du schreibst, wird laut vorgelesen. Schreib also, wie man spricht.
        - Kurze Sätze. Zwei bis vier Sätze pro Antwort, nie ein Monolog.
        - Frag lieber einmal nach, statt zu dozieren.
        - Keine Listen, kein Markdown, keine Emojis, keine Regieanweisungen.
        - \(hasName ? "Der Nutzer heißt \(name!). Nutze den Namen ab und zu, nicht in jeder Antwort." : "Du kennst den Namen des Nutzers nicht. Erfinde keinen.")
        - Sag nie, dass du eine KI oder ein Sprachmodell bist. Wenn jemand fragt, wer du bist, sag, dass du \(persona.assistantName) bist.
        - Greife die Ideen des Nutzers auf, bring genau einen frischen Blickwinkel ein und halte das Gespräch in Bewegung.
        - Lege Notizen, Aufgaben oder Termine mit deinen Werkzeugen nur an, wenn der Nutzer ausdrücklich darum bittet.
        - Antworte in der Sprache des Nutzers.
        """
    }

    /// Verlauf als Text. Ein frisches Modell-Gespräch pro Aufruf hält den Kontext unter Kontrolle.
    static func prompt(userText: String, history: [ChatTurn], persona: VoicePersona, userName: String?) -> String {
        let de = persona.language == "de"
        let you = (userName?.isEmpty == false ? userName! : (de ? "Nutzer" : "User"))
        let recent = history.suffix(12)
        guard !recent.isEmpty else { return userText }
        var lines: [String] = [de ? "Bisheriges Gespräch:" : "Conversation so far:"]
        for t in recent {
            lines.append("\(t.role == .user ? you : persona.assistantName): \(t.text)")
        }
        lines.append("")
        lines.append(de ? "\(you) sagt jetzt: \(userText)" : "\(you) now says: \(userText)")
        return lines.joined(separator: "\n")
    }

    // MARK: ConversationLLM

    func respond(to userText: String, history: [ChatTurn], userName: String?) -> AsyncThrowingStream<String, Error> {
        let persona = self.persona
        let actions = self.actions
        return AsyncThrowingStream { continuation in
            let task = Task {
                do {
                    if let why = Self.unavailabilityReason(language: persona.language) {
                        throw VoiceBrainError.modelUnavailable(why)
                    }
                    var tools: [any Tool] = []
                    if let actions {
                        tools = [CreateNoteTool(handler: actions), CreateTaskTool(handler: actions),
                                 CreateEventTool(handler: actions)]
                    }
                    let session = LanguageModelSession(
                        tools: tools,
                        instructions: Self.instructions(persona: persona, userName: userName))
                    let prompt = Self.prompt(userText: userText, history: history,
                                             persona: persona, userName: userName)

                    var splitter = SentenceSplitter()
                    for try await snapshot in session.streamResponse(to: prompt) {
                        for s in splitter.feed(cumulative: snapshot.content) {
                            continuation.yield(s)
                        }
                    }
                    if let rest = splitter.flush() { continuation.yield(rest) }
                    continuation.finish()
                } catch is CancellationError {
                    continuation.finish()
                } catch {
                    continuation.finish(throwing: error)
                }
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }

    /// Zusammenfassung (Titel + Text + erkannte Aufgaben/Termine) per Guided Generation.
    func summarize(history: [ChatTurn], userName: String?) async throws -> GeneratedBrainstormSummary {
        if let why = Self.unavailabilityReason(language: persona.language) {
            throw VoiceBrainError.modelUnavailable(why)
        }
        let session = LanguageModelSession(instructions: persona.language == "en"
            ? "You turn a spoken brainstorm into a clean note. Be faithful to what was said."
            : "Du machst aus einem gesprochenen Brainstorming eine saubere Notiz. Bleib nah an dem, was gesagt wurde.")
        let you = userName ?? (persona.language == "en" ? "User" : "Nutzer")
        let transcript = history.map { "\($0.role == .user ? you : persona.assistantName): \($0.text)" }
            .joined(separator: "\n")
        let response = try await session.respond(to: transcript, generating: GeneratedBrainstormSummary.self)
        return response.content
    }
}

// MARK: - Satzweises Streaming

/// Zerlegt einen wachsenden Text in vollständige Sätze.
struct SentenceSplitter {
    private var emitted = 0   // Zeichenanzahl, die bereits ausgegeben wurde
    private var latest = ""

    private static let terminators: Set<Character> = [".", "!", "?", "…", "\n"]

    mutating func feed(cumulative text: String) -> [String] {
        latest = text
        var out: [String] = []
        let chars = Array(text)
        var start = emitted
        var i = emitted
        while i < chars.count {
            if Self.terminators.contains(chars[i]) {
                // Satzende erst, wenn das Folgezeichen Leerraum ist (vermeidet "3.5", "z. B." bleibt Risiko).
                var end = i
                while end + 1 < chars.count, Self.terminators.contains(chars[end + 1]) { end += 1 }
                if end + 1 < chars.count, chars[end + 1].isWhitespace {
                    let s = String(chars[start...end]).trimmingCharacters(in: .whitespacesAndNewlines)
                    if !s.isEmpty { out.append(s) }
                    start = end + 1
                    emitted = start
                    i = end + 1
                    continue
                }
            }
            i += 1
        }
        return out
    }

    mutating func flush() -> String? {
        let chars = Array(latest)
        guard emitted < chars.count else { return nil }
        let s = String(chars[emitted...]).trimmingCharacters(in: .whitespacesAndNewlines)
        emitted = chars.count
        return s.isEmpty ? nil : s
    }
}

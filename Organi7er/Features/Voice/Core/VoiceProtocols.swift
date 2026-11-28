import Foundation

// Gemeinsame Verträge des Voice-Brainstorms (siehe PLAN-VOICE.md).
// Diese Datei gehört dem Koordinator; Pakete implementieren die Protokolle in eigenen Dateien.

enum VoiceState: Sendable { case idle, listening, thinking, speaking }

struct TranscriptUpdate: Sendable {
    let text: String      // bisheriger Text der laufenden Äußerung
    let isFinal: Bool     // Äußerung abgeschlossen (Sprechpause erkannt)
}

struct ChatTurn: Sendable, Identifiable {
    enum Role: Sendable { case user, assistant }
    let id = UUID()
    let role: Role
    let text: String
}

struct VoiceOption: Sendable, Identifiable, Hashable {
    let id: String        // z. B. AVSpeechSynthesisVoice.identifier
    let name: String
    let language: String  // "de-DE", "en-US", …
    let isFemale: Bool?
    let isEnhanced: Bool
}

/// Mikrofon → Text. Liefert fortlaufende Updates, bis `stop()` gerufen wird.
protocol Transcriber: Sendable {
    func start(locale: Locale) async throws -> AsyncStream<TranscriptUpdate>
    func stop() async
}

/// Text → Stimme. `speak` kehrt zurück, wenn fertig gesprochen oder per `stop()` unterbrochen.
protocol Speaker: Sendable {
    var availableVoices: [VoiceOption] { get }
    func speak(_ text: String, voiceID: String?) async
    func stop() async
}

/// Antwortet satzweise gestreamt (Teilstrings), damit TTS früh beginnen kann.
protocol ConversationLLM: Sendable {
    func respond(to userText: String, history: [ChatTurn], userName: String?) -> AsyncThrowingStream<String, Error>
}

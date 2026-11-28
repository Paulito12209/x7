import SwiftUI
import Observation

/// Steuert den Brainstorm: Transcriber → LLM → Speaker, mit Zustand für die UI.
@MainActor @Observable
final class BrainstormViewModel {
    private(set) var state: VoiceState = .idle
    private(set) var turns: [ChatTurn] = []
    /// Laufende Äußerung des Nutzers (Live-Transkript).
    private(set) var liveText = ""
    /// Satz, den der Assistent gerade spricht.
    private(set) var speakingText = ""
    private(set) var errorMessage: String?

    private let transcriber: any Transcriber
    private let speaker: any Speaker
    private let llm: any ConversationLLM
    private var listenTask: Task<Void, Never>?
    private var responseTask: Task<Void, Never>?
    private var started = false

    init(transcriber: any Transcriber = MockTranscriber(),
         speaker: any Speaker = MockSpeaker(),
         llm: any ConversationLLM = MockLLM()) {
        self.transcriber = transcriber
        self.speaker = speaker
        self.llm = llm
    }

    private var userName: String? {
        let n = (UserDefaults.standard.string(forKey: VoiceSettings.userName) ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        return n.isEmpty ? nil : n
    }
    private var assistantName: String {
        let n = (UserDefaults.standard.string(forKey: VoiceSettings.assistantName) ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        return n.isEmpty ? VoiceSettings.defaultAssistantName : n
    }
    private var voiceID: String? {
        let v = UserDefaults.standard.string(forKey: VoiceSettings.voiceID) ?? ""
        return v.isEmpty ? nil : v
    }

    var greeting: String {
        if let name = userName { return "Hey \(name), wie geht's?" }
        return "Hi, ich bin \(assistantName)."
    }

    // MARK: - Ablauf

    func start() {
        guard !started else { return }
        started = true
        errorMessage = nil
        // Begrüßung sprechen, danach zuhören.
        responseTask = Task { [weak self] in
            guard let self else { return }
            let text = self.greeting
            self.turns.append(ChatTurn(role: .assistant, text: text))
            await self.say(text)
            if !Task.isCancelled { self.state = .listening }
        }
        listenTask = Task { [weak self] in await self?.listen() }
    }

    private func listen() async {
        do {
            let stream = try await transcriber.start(locale: Locale(identifier: "de-DE"))
            if state == .idle { state = .listening }
            for await update in stream {
                if Task.isCancelled { break }
                handle(update)
            }
        } catch {
            errorMessage = "Spracherkennung nicht verfügbar: \(error.localizedDescription)"
            state = .idle
        }
    }

    private func handle(_ update: TranscriptUpdate) {
        let text = update.text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        // Barge-in: Nutzer spricht, während der Assistent denkt/redet.
        if state == .speaking || state == .thinking { interrupt() }
        if update.isFinal {
            liveText = ""
            turns.append(ChatTurn(role: .user, text: text))
            respond(to: text)
        } else {
            liveText = text
            state = .listening
        }
    }

    private func respond(to text: String) {
        responseTask?.cancel()
        state = .thinking
        let history = turns
        responseTask = Task { [weak self] in
            guard let self else { return }
            var reply = ""
            do {
                for try await sentence in self.llm.respond(to: text, history: history, userName: self.userName) {
                    if Task.isCancelled { return }
                    reply += (reply.isEmpty ? "" : " ") + sentence
                    self.upsertAssistant(reply)
                    await self.say(sentence)
                }
            } catch {
                if !Task.isCancelled { self.errorMessage = "Antwort fehlgeschlagen: \(error.localizedDescription)" }
            }
            if !Task.isCancelled { self.speakingText = ""; self.state = .listening }
        }
    }

    private var currentAssistantID: UUID?
    private func upsertAssistant(_ text: String) {
        if let id = currentAssistantID, let i = turns.firstIndex(where: { $0.id == id }) {
            let turn = ChatTurn(role: .assistant, text: text)   // id ist `let`: Turn ersetzen
            turns[i] = turn
            currentAssistantID = turn.id
        } else {
            let turn = ChatTurn(role: .assistant, text: text)
            currentAssistantID = turn.id
            turns.append(turn)
        }
    }

    private func say(_ text: String) async {
        speakingText = text
        state = .speaking
        await speaker.speak(text, voiceID: voiceID)
    }

    /// Unterbricht die Sprachausgabe/Antwort (Barge-in oder Tipp auf den Orb).
    func interrupt() {
        responseTask?.cancel()
        currentAssistantID = nil
        speakingText = ""
        Task { await speaker.stop() }
        if state != .idle { state = .listening }
    }

    func finish() async {
        listenTask?.cancel()
        responseTask?.cancel()
        await transcriber.stop()
        await speaker.stop()
        liveText = ""
        speakingText = ""
        state = .idle
    }

    /// Nur Nutzeräußerungen und Antworten – ohne Begrüßung leerer Gespräche.
    var hasContent: Bool { turns.contains { $0.role == .user } }
}

import SwiftUI
import Observation
import SwiftData

/// Ein Eintrag im Chat-Verlauf der Anzeige. `id` bleibt stabil, `text` darf während
/// einer Antwort wachsen (ChatTurn.id ist `let`, ein Ersetzen würde SwiftUI stören).
struct DisplayTurn: Identifiable {
    let id = UUID()
    let role: ChatTurn.Role
    var text: String
}

/// Steuert den Brainstorm: Transcriber → LLM → Speaker, mit Zustand für die UI.
@MainActor @Observable
final class BrainstormViewModel {
    private(set) var state: VoiceState = .idle
    private(set) var turns: [DisplayTurn] = []
    /// Laufende Äußerung des Nutzers (Live-Transkript).
    private(set) var liveText = ""
    /// Satz, den der Assistent gerade spricht.
    private(set) var speakingText = ""
    private(set) var errorMessage: String?
    /// Dauerhafter Hinweis (z. B. Sprachmodell nicht verfügbar); der Screen bleibt nutzbar.
    private(set) var notice: String?

    private let transcriber: any Transcriber
    private let speaker: any Speaker
    private var llm: (any ConversationLLM)?
    private let usesDefaultLLM: Bool
    private var fillerTask: Task<Void, Never>?
    private let fillerScheduler: FillerScheduler? = {
        guard let lib = try? FillerLibrary.bundled() else { return nil }
        return FillerScheduler(library: lib, timing: FillerTiming(ack: 1.2, thinking: 2.6, long: 5.0))
    }()
    private var listenTask: Task<Void, Never>?
    private var responseTask: Task<Void, Never>?
    private var started = false

    init(transcriber: any Transcriber = MockTranscriber(),
         speaker: any Speaker = MockSpeaker(),
         llm: (any ConversationLLM)? = nil) {
        self.transcriber = transcriber
        self.speaker = speaker
        self.llm = llm
        self.usesDefaultLLM = llm == nil
    }

    /// Verlauf als ChatTurn für LLM und Zusammenfassung.
    var chatTurns: [ChatTurn] { turns.map { ChatTurn(role: $0.role, text: $0.text) } }

    private func addNotice(_ text: String) {
        notice = [notice, text].compactMap { $0 }.joined(separator: "\n")
    }

    private var fillersEnabled: Bool {
        UserDefaults.standard.object(forKey: VoiceSettings.fillersEnabled) as? Bool ?? true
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

    func start(container: ModelContainer? = nil) {
        guard !started else { return }
        started = true
        errorMessage = nil
        if usesDefaultLLM {
            if let why = FoundationModelsLLM.unavailabilityReason() {
                addNotice("\(why) Ich höre trotzdem zu und schreibe mit, antworten kann ich gerade nicht.")
                llm = nil
            } else {
                let handler = container.map { SwiftDataVoiceActionHandler(container: $0) }
                llm = FoundationModelsLLM(persona: VoicePersona(assistantName: assistantName), actions: handler)
            }
        }
        // Begrüßung sprechen, danach zuhören.
        responseTask = Task { [weak self] in
            guard let self else { return }
            let text = self.greeting
            self.turns.append(DisplayTurn(role: .assistant, text: text))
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
            addNotice("Das Mikrofon oder die Spracherkennung ist gerade nicht verfügbar (im Simulator normal). Prüfe die Berechtigungen in den iOS-Einstellungen.")
            if state == .idle { state = .idle }
        }
    }

    private func handle(_ update: TranscriptUpdate) {
        let text = update.text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        // Barge-in: Nutzer spricht, während der Assistent denkt/redet.
        if state == .speaking || state == .thinking { interrupt() }
        if update.isFinal {
            liveText = ""
            turns.append(DisplayTurn(role: .user, text: text))   // Nutzer zuerst anhängen
            respond(to: text)
        } else {
            liveText = text
            state = .listening
        }
    }

    private func respond(to text: String) {
        responseTask?.cancel()
        stopFillers()
        guard let llm else { state = .listening; return }
        state = .thinking
        let history = chatTurns
        startFillers(wordCount: text.split(separator: " ").count)
        responseTask = Task { [weak self] in
            guard let self else { return }
            var reply = ""
            // Eigene ID pro Antwort: nil am Anfang, Eintrag erst beim ersten Satz.
            var assistantID: UUID?
            do {
                for try await sentence in llm.respond(to: text, history: history, userName: self.userName) {
                    if Task.isCancelled { return }
                    await self.cancelFillers()
                    if Task.isCancelled { return }
                    reply += (reply.isEmpty ? "" : " ") + sentence
                    assistantID = self.showAssistant(reply, id: assistantID)
                    await self.say(sentence)
                }
            } catch {
                if !Task.isCancelled { self.addNotice("Antwort fehlgeschlagen: \(error.localizedDescription)") }
            }
            await self.cancelFillers()
            if !Task.isCancelled { self.speakingText = ""; self.state = .listening }
        }
    }

    // MARK: - Füllsätze

    private func startFillers(wordCount: Int) {
        guard fillersEnabled, let scheduler = fillerScheduler else { return }
        let context = FillerContext(language: "de", userName: userName, userWordCount: wordCount)
        let speaker = self.speaker, voice = voiceID
        fillerTask = Task { [weak self] in
            for await pick in scheduler.stream(context: context) {
                if Task.isCancelled { break }
                self?.speakingText = pick.text
                self?.state = .speaking
                await speaker.speak(pick.text, voiceID: voice)
                if Task.isCancelled { break }
                self?.state = .thinking
            }
        }
    }

    private func stopFillers() {
        fillerTask?.cancel()
        fillerTask = nil
    }

    /// Bricht einen laufenden Füllsatz ab, bevor die echte Antwort beginnt.
    private func cancelFillers() async {
        guard let task = fillerTask else { return }
        fillerTask = nil
        task.cancel()
        await speaker.stop()
        await task.value
    }

    /// Schreibt den bisherigen Antworttext in denselben Eintrag; legt ihn beim ersten Mal an.
    private func showAssistant(_ text: String, id: UUID?) -> UUID {
        if let id, let i = turns.firstIndex(where: { $0.id == id }) {
            turns[i].text = text
            return id
        }
        let turn = DisplayTurn(role: .assistant, text: text)
        turns.append(turn)
        return turn.id
    }

    private func say(_ text: String) async {
        speakingText = text
        state = .speaking
        await speaker.speak(text, voiceID: voiceID)
    }

    /// Unterbricht die Sprachausgabe/Antwort (Barge-in oder Tipp auf den Orb).
    func interrupt() {
        stopFillers()
        responseTask?.cancel()
        speakingText = ""
        Task { await speaker.stop() }
        if state != .idle { state = .listening }
    }

    func finish() async {
        listenTask?.cancel()
        responseTask?.cancel()
        stopFillers()
        await transcriber.stop()
        await speaker.stop()
        liveText = ""
        speakingText = ""
        state = .idle
    }

    /// Nur Nutzeräußerungen und Antworten – ohne Begrüßung leerer Gespräche.
    var hasContent: Bool { turns.contains { $0.role == .user } }
}

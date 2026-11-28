import Foundation

/// Mock-Implementierungen, damit der Brainstorm-Screen ohne echte Engines lebt (Preview/Simulator).

/// Liefert Beispiel-Äußerungen wort für wort, mit Pause dazwischen.
struct MockTranscriber: Transcriber {
    var utterances: [String] = [
        "Ich möchte nächste Woche den Launch von X7 planen",
        "Ich muss noch die Texte für den App Store schreiben",
        "Am Freitag um 10 Uhr Termin mit dem Designer"
    ]
    var gapSeconds: Double = 14

    func start(locale: Locale) async throws -> AsyncStream<TranscriptUpdate> {
        let utterances = utterances, gap = gapSeconds
        return AsyncStream { continuation in
            let task = Task {
                try? await Task.sleep(for: .seconds(6))
                for sentence in utterances {
                    var shown = ""
                    for word in sentence.split(separator: " ") {
                        if Task.isCancelled { break }
                        shown += (shown.isEmpty ? "" : " ") + word
                        continuation.yield(TranscriptUpdate(text: shown, isFinal: false))
                        try? await Task.sleep(for: .milliseconds(280))
                    }
                    if Task.isCancelled { break }
                    continuation.yield(TranscriptUpdate(text: shown, isFinal: true))
                    try? await Task.sleep(for: .seconds(gap))
                }
                continuation.finish()
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }

    func stop() async {}
}

/// „Spricht“, indem es proportional zur Textlänge wartet. Abbruch über Task-Cancellation.
struct MockSpeaker: Speaker {
    var availableVoices: [VoiceOption] {
        [VoiceOption(id: "mock.de", name: "Mock (Deutsch)", language: "de-DE", isFemale: nil, isEnhanced: false)]
    }

    func speak(_ text: String, voiceID: String?) async {
        let seconds = max(0.6, Double(text.count) * 0.055)
        try? await Task.sleep(for: .seconds(seconds))
    }

    func stop() async {}
}

/// Antwortet mit festen Sätzen, satzweise gestreamt.
struct MockLLM: ConversationLLM {
    func respond(to userText: String, history: [ChatTurn], userName: String?) -> AsyncThrowingStream<String, Error> {
        let sentences = [
            "Mhm, verstehe.",
            "Das klingt nach einem guten Plan.",
            "Was ist dabei der wichtigste nächste Schritt?"
        ]
        return AsyncThrowingStream { continuation in
            let task = Task {
                try? await Task.sleep(for: .milliseconds(900))
                for s in sentences {
                    if Task.isCancelled { break }
                    continuation.yield(s)
                    try? await Task.sleep(for: .milliseconds(250))
                }
                continuation.finish()
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }
}

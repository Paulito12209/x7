import Foundation
import AVFoundation

/// Speaker auf Basis von AVSpeechSynthesizer.
/// Setzt KEINE AudioSession-Kategorie (macht das Audio-Fundament).
/// Delegate-Callbacks kommen nicht auf dem Main-Thread → alles `nonisolated`, State hinter Lock.
final class AVSpeechSpeaker: NSObject, Speaker, AVSpeechSynthesizerDelegate, @unchecked Sendable {
    private let synthesizer = AVSpeechSynthesizer()
    private let lock = NSLock()
    private var continuation: CheckedContinuation<Void, Never>?

    override init() {
        super.init()
        synthesizer.delegate = self
        // Eigene Audio-Session nicht anfassen (sonst Konflikt mit .playAndRecord/.voiceChat).
        synthesizer.usesApplicationAudioSession = true
    }

    // MARK: Speaker

    var availableVoices: [VoiceOption] { AVSpeechSpeaker.listVoices() }

    func speak(_ text: String, voiceID: String?) async {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        await withCheckedContinuation { (cont: CheckedContinuation<Void, Never>) in
            lock.lock()
            // Laufende Äußerung beenden und ihren Wartenden freigeben.
            let previous = continuation
            continuation = cont
            lock.unlock()
            previous?.resume()

            let utterance = AVSpeechUtterance(string: trimmed)
            if let voiceID, let voice = AVSpeechSynthesisVoice(identifier: voiceID) {
                utterance.voice = voice
            } else {
                utterance.voice = AVSpeechSynthesisVoice(language: "de-DE")
            }
            utterance.rate = AVSpeechUtteranceDefaultSpeechRate
            // stopSpeaking ist synchron-ish; danach neue Äußerung.
            if synthesizer.isSpeaking { synthesizer.stopSpeaking(at: .immediate) }
            synthesizer.speak(utterance)
        }
    }

    func stop() async {
        synthesizer.stopSpeaking(at: .immediate)
        finish()
    }

    // MARK: Delegate (nonisolated, beliebiger Thread)

    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
        finish()
    }

    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didCancel utterance: AVSpeechUtterance) {
        finish()
    }

    private nonisolated func finish() {
        lock.lock()
        let cont = continuation
        continuation = nil
        lock.unlock()
        cont?.resume()
    }

    // MARK: Stimmen

    static func listVoices() -> [VoiceOption] {
        let voices = AVSpeechSynthesisVoice.speechVoices().filter { v in
            v.language.hasPrefix("de") || v.language == "en-US" || v.language == "en-GB"
        }
        return voices.map { v in
            VoiceOption(
                id: v.identifier,
                name: v.name,
                language: v.language,
                isFemale: guessFemale(name: v.name),
                isEnhanced: v.quality != .default
            )
        }
        .sorted {
            if $0.language != $1.language { return $0.language < $1.language }
            if $0.isEnhanced != $1.isEnhanced { return $0.isEnhanced }
            return $0.name < $1.name
        }
    }

    private static let femaleNames: Set<String> = [
        "anna", "petra", "marlene", "helena", "linda", "sandy", "shelley", "flo", "grandma",
        "samantha", "karen", "moira", "tessa", "fiona", "serena", "kate", "martha", "stephanie",
        "allison", "ava", "susan", "nicky", "victoria", "zoe", "joelle", "kathy", "sara", "emma"
    ]
    private static let maleNames: Set<String> = [
        "markus", "yannick", "viktor", "reed", "rocko", "eddy", "grandpa", "daniel", "oliver",
        "arthur", "fred", "tom", "alex", "aaron", "evan", "gordon", "nathan", "ralph", "albert", "bruce", "lee", "jacques"
    ]

    static func guessFemale(name: String) -> Bool? {
        // Namen können Zusätze tragen: "Anna (Enhanced)", "Eddy (Deutsch (Deutschland))".
        let first = name.split(whereSeparator: { " (".contains($0) }).first.map { $0.lowercased() } ?? name.lowercased()
        if femaleNames.contains(first) { return true }
        if maleNames.contains(first) { return false }
        return nil
    }
}

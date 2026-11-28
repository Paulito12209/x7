import AVFoundation
import Speech

/// Audio-Session und Berechtigungen. Bewusst `nonisolated`: Callbacks laufen auf Hintergrund-Threads.
enum AudioSessionController {
    enum AudioError: LocalizedError {
        case micDenied, speechDenied, unsupportedLocale, noSupportedLocales, noFormat
        var errorDescription: String? {
            switch self {
            case .micDenied: "Kein Mikrofonzugriff. Bitte in den iOS-Einstellungen erlauben."
            case .speechDenied: "Spracherkennung wurde nicht erlaubt."
            case .unsupportedLocale: "Diese Sprache wird von der Spracherkennung auf diesem Gerät nicht unterstützt."
            case .noSupportedLocales: "Die Spracherkennung ist auf diesem Gerät nicht verfügbar (keine Sprachmodelle vorhanden, z. B. im Simulator)."
            case .noFormat: "Kein passendes Audioformat für die Spracherkennung gefunden."
            }
        }
    }

    /// `.playAndRecord` + `.voiceChat` (Echo-Cancel), Lautsprecher und Bluetooth erlaubt.
    nonisolated static func activate() throws {
        let s = AVAudioSession.sharedInstance()
        try s.setCategory(.playAndRecord, mode: .voiceChat,
                          options: [.defaultToSpeaker, .allowBluetoothHFP])
        try s.setActive(true)
    }

    nonisolated static func deactivate() {
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }

    nonisolated static func requestMicrophone() async -> Bool {
        await withCheckedContinuation { (c: CheckedContinuation<Bool, Never>) in
            AVAudioApplication.requestRecordPermission { c.resume(returning: $0) }
        }
    }

    nonisolated static func requestSpeech() async -> Bool {
        await withCheckedContinuation { (c: CheckedContinuation<Bool, Never>) in
            SFSpeechRecognizer.requestAuthorization { c.resume(returning: $0 == .authorized) }
        }
    }

    nonisolated static func requestAll() async throws {
        guard await requestMicrophone() else { throw AudioError.micDenied }
        // SpeechTranscriber/SpeechAnalyzer braucht nur das Mikrofon, keine SFSpeechRecognizer-Freigabe.
    }
}

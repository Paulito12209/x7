import AVFoundation
import Speech

/// Audio-Session und Berechtigungen. Bewusst `nonisolated`: Callbacks laufen auf Hintergrund-Threads.
enum AudioSessionController {
    enum AudioError: Error { case micDenied, speechDenied, unsupportedLocale, noFormat }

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
        guard await requestSpeech() else { throw AudioError.speechDenied }
    }
}

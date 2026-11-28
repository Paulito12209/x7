import SwiftUI

/// Schlüssel der Voice-Einstellungen (@AppStorage). Andere Pakete lesen dieselben Schlüssel.
enum VoiceSettings {
    static let userName = "voice.userName"
    static let assistantName = "voice.assistantName"
    static let fillersEnabled = "voice.fillersEnabled"
    static let voiceID = "voice.voiceID"
    static let defaultAssistantName = "James"
}

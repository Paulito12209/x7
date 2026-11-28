import SwiftUI
import AVFoundation

/// Einstellungsbereich „Stimme“ auf der Einstellungsseite: nur EINE Zeile, die zur Stimmauswahl führt.
/// Untertitel zeigt aktuelle Stimme und Assistentenname, z. B. „Anna · James“.
struct VoiceSettingsSection: View {
    @AppStorage(VoiceSettings.voiceID) private var voiceID = ""
    @AppStorage(VoiceSettings.assistantName) private var assistantName = VoiceSettings.defaultAssistantName

    var body: some View {
        Section("Stimme") {
            NavigationLink {
                VoiceSettingsScreen()
            } label: {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Stimme & Assistent")
                    Text(subtitle)
                        .font(.subheadline)
                        .foregroundStyle(Theme.textSoft)
                }
            }
        }
    }

    private var subtitle: String {
        let voiceName = voiceID.isEmpty ? nil : AVSpeechSynthesisVoice(identifier: voiceID)?.name
        return "\(voiceName ?? "Automatisch") · \(assistantName)"
    }
}

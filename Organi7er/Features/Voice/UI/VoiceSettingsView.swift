import SwiftUI

/// Abschnitt „Voice“ für die Einstellungen (Form-Sektion).
struct VoiceSettingsSection: View {
    @AppStorage(VoiceSettings.userName) private var userName = ""
    @AppStorage(VoiceSettings.assistantName) private var assistantName = VoiceSettings.defaultAssistantName
    @AppStorage(VoiceSettings.fillersEnabled) private var fillers = true

    var body: some View {
        Section {
            TextField("Dein Name", text: $userName)
                .textContentType(.givenName)
            TextField("Name des Assistenten", text: $assistantName)
            Toggle("Füllsätze", isOn: $fillers)
            // Platz für die Stimmenauswahl (kommt vom Speaker-Paket).
        } header: {
            Text("Voice")
        } footer: {
            Text("Der Assistent begrüßt dich im Brainstorm mit deinem Namen. Füllsätze überbrücken Denkpausen.")
        }
    }
}

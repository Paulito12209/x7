import SwiftUI

/// Unterseite „Persönlich“ der Stimmeinstellungen: Dein Name, Name des Assistenten, Füllsätze.
/// Benutzt dieselben `@AppStorage`-Schlüssel wie der Brainstorm.
struct VoicePersonalScreen: View {
    @AppStorage(VoiceSettings.userName) private var userName = ""
    @AppStorage(VoiceSettings.assistantName) private var assistantName = VoiceSettings.defaultAssistantName
    @AppStorage(VoiceSettings.fillersEnabled) private var fillers = true

    var body: some View {
        Form {
            Section {
                TextField(themed: "Dein Name", text: $userName)
                    .textContentType(.givenName)
                TextField(themed: "Name des Assistenten", text: $assistantName)
            } footer: {
                Text("Der Assistent begrüßt dich im Brainstorm mit deinem Namen.")
            }

            Section {
                Toggle("Füllsätze", isOn: $fillers)
            } footer: {
                Text("Füllsätze überbrücken Denkpausen.")
            }
        }
        .scrollContentBackground(.hidden)
        .background(Theme.bg)
        .listRowBackground(Theme.surface)
        .tint(Theme.tint)
        .navigationTitle("Persönlich")
        .navigationBarTitleDisplayMode(.inline)
    }
}

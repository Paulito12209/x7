import SwiftUI
import AVFoundation

/// Einstellungsbereich „Stimme“: Auswahl nach Sprache/Geschlecht gruppiert, Vorhören.
/// Als `Section`-Inhalt für eine Form gedacht.
struct VoiceSettingsSection: View {
    @AppStorage("voice.voiceID") private var voiceID: String = ""
    @State private var voices: [VoiceOption] = []
    @State private var previewing: String?
    private let speaker = AVSpeechSpeaker()

    private struct VoiceGroup: Identifiable {
        let id: String
        let title: String
        let items: [VoiceOption]
    }

    private var groups: [VoiceGroup] {
        var result: [VoiceGroup] = []
        for (lang, langTitle) in [("de", "Deutsch"), ("en", "Englisch")] {
            let inLang = voices.filter { $0.language.hasPrefix(lang) }
            for (female, genderTitle) in [(true as Bool?, "weiblich"), (false, "männlich"), (nil, "Weitere")] {
                let items = inLang.filter { $0.isFemale == female }
                if !items.isEmpty {
                    result.append(VoiceGroup(id: "\(lang)-\(genderTitle)", title: "\(langTitle) · \(genderTitle)", items: items))
                }
            }
        }
        return result
    }

    var body: some View {
        Group {
            Section {
                Button {
                    voiceID = ""
                } label: {
                    HStack {
                        Text("Automatisch (Deutsch)")
                        Spacer()
                        if voiceID.isEmpty { Image(systemName: "checkmark").foregroundStyle(.tint) }
                    }
                }
                .foregroundStyle(.primary)
            } header: { Text("Stimme") }

            ForEach(groups) { group in
                Section(group.title) {
                    ForEach(group.items) { voice in row(voice) }
                }
            }

            Section {
            } footer: {
                Text("Bessere Stimmen: iOS-Einstellungen → Bedienungshilfen → Gesprochene Inhalte → Stimmen")
            }
        }
        .task { voices = speaker.availableVoices }
    }

    private func row(_ voice: VoiceOption) -> some View {
        HStack {
            Button {
                voiceID = voice.id
            } label: {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(voice.name)
                        Text(voice.language + (voice.isEnhanced ? " · Enhanced" : ""))
                            .font(.caption).foregroundStyle(.secondary)
                    }
                    Spacer()
                    if voiceID == voice.id { Image(systemName: "checkmark").foregroundStyle(.tint) }
                }
            }
            .foregroundStyle(.primary)
            Button {
                preview(voice)
            } label: {
                Image(systemName: previewing == voice.id ? "stop.circle" : "play.circle")
                    .font(.title3)
            }
            .buttonStyle(.borderless)
        }
    }

    private func preview(_ voice: VoiceOption) {
        if previewing == voice.id {
            previewing = nil
            Task { await speaker.stop() }
            return
        }
        previewing = voice.id
        let sentence = voice.language.hasPrefix("de")
            ? "Hallo, ich bin dein Assistent. So klinge ich."
            : "Hi, I'm your assistant. This is how I sound."
        Task {
            await speaker.speak(sentence, voiceID: voice.id)
            if previewing == voice.id { previewing = nil }
        }
    }
}

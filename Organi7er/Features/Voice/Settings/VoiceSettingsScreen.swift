import SwiftUI
import AVFoundation

/// Sprache der Stimmauswahl (Segment „Deutsch | English“).
enum VoiceLanguageChoice: String, CaseIterable, Identifiable {
    case de, en

    var id: String { rawValue }
    var title: String { self == .de ? "Deutsch" : "English" }

    static func of(_ language: String) -> VoiceLanguageChoice {
        language.hasPrefix("en") ? .en : .de
    }
}

/// Stimmtyp der Stimmauswahl (Segment „Weiblich | Männlich“).
/// Stimmen ohne bekanntes Geschlecht zählen als weiblich.
enum VoiceGenderChoice: String, CaseIterable, Identifiable {
    case female, male

    var id: String { rawValue }
    var title: String { self == .female ? "Weiblich" : "Männlich" }

    static func of(_ voice: VoiceOption) -> VoiceGenderChoice {
        voice.isFemale == false ? .male : .female
    }
}

/// Stimmauswahl: aktuelle Stimme, Filter nach Sprache und Stimmtyp, flache Liste, Hinweis, Unterseite „Persönlich“.
/// Schreibt nur `VoiceSettings.voiceID`; Name und Füllsätze liegen auf der Unterseite.
struct VoiceSettingsScreen: View {
    @AppStorage(VoiceSettings.voiceID) private var voiceID = ""
    @AppStorage(VoiceSettings.assistantName) private var assistantName = VoiceSettings.defaultAssistantName

    @State private var speaker = AVSpeechSpeaker()
    @State private var voices: [VoiceOption]
    @State private var language: VoiceLanguageChoice
    @State private var gender: VoiceGenderChoice
    @State private var speaking = false
    @State private var playID = 0

    init() {
        let all = AVSpeechSpeaker.listVoices()
        let id = UserDefaults.standard.string(forKey: VoiceSettings.voiceID) ?? ""
        let current = all.first { $0.id == id }
        _voices = State(initialValue: all)
        _language = State(initialValue: current.map { VoiceLanguageChoice.of($0.language) } ?? .de)
        _gender = State(initialValue: current.map { VoiceGenderChoice.of($0) } ?? .female)
    }

    private var currentVoice: VoiceOption? {
        voices.first { $0.id == voiceID }
    }

    /// Nur Stimmen, die zu beiden Pickern passen.
    private var filtered: [VoiceOption] {
        voices.filter { voice in
            VoiceLanguageChoice.of(voice.language) == language && VoiceGenderChoice.of(voice) == gender
        }
    }

    private var currentDetail: String {
        guard let voice = currentVoice else { return "Deutsch · Standard von iOS" }
        let enhanced = voice.isEnhanced ? " · Enhanced" : ""
        return "\(VoiceLanguageChoice.of(voice.language).title) · \(VoiceGenderChoice.of(voice).title)\(enhanced)"
    }

    var body: some View {
        Form {
            Section("Aktuelle Stimme") {
                HStack(spacing: 12) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(currentVoice?.name ?? "Automatisch")
                            .font(.headline)
                        Text(currentDetail)
                            .font(.subheadline)
                            .foregroundStyle(Theme.textSoft)
                    }
                    Spacer()
                    Button {
                        if speaking { stop() } else { play(currentVoice) }
                    } label: {
                        Label(speaking ? "Stopp" : "Vorhören", systemImage: speaking ? "stop.fill" : "play.fill")
                    }
                    .buttonStyle(.bordered)
                    .tint(Theme.textAccent) // Schrift auf 15-%-Fläche ≥ 4,5 : 1
                }
            }

            Section {
                Picker("Sprache", selection: $language) {
                    ForEach(VoiceLanguageChoice.allCases) { Text($0.title).tag($0) }
                }
                .pickerStyle(.segmented)
                .labelsHidden()

                Picker("Stimmtyp", selection: $gender) {
                    ForEach(VoiceGenderChoice.allCases) { Text($0.title).tag($0) }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
            }

            Section {
                Button {
                    select(nil)
                } label: {
                    optionLabel(title: "Automatisch", detail: "Deutsch, Standard von iOS", selected: voiceID.isEmpty)
                }
                .foregroundStyle(Theme.text)

                ForEach(filtered) { voice in
                    Button {
                        select(voice)
                    } label: {
                        optionLabel(title: voice.name, detail: voiceDetail(voice), selected: voiceID == voice.id)
                    }
                    .foregroundStyle(Theme.text)
                }

                if filtered.isEmpty {
                    Text("Für diese Auswahl ist keine Stimme installiert.")
                        .foregroundStyle(Theme.textSoft)
                }
            } header: {
                Text("Stimmen")
            } footer: {
                Text("Bessere Stimmen laden: iOS-Einstellungen → Bedienungshilfen → Gesprochene Inhalte → Stimmen. Danach erscheinen sie hier.")
            }

            Section {
                NavigationLink {
                    VoicePersonalScreen()
                } label: {
                    LabeledContent("Persönlich", value: "Assistent \(assistantName)")
                }
            }
        }
        .scrollContentBackground(.hidden)
        .background(Theme.bg)
        .listRowBackground(Theme.surface)
        .tint(Theme.tint)
        .navigationTitle("Stimme & Assistent")
        .navigationBarTitleDisplayMode(.inline)
        .onDisappear { if speaking { stop() } }
    }

    private func voiceDetail(_ voice: VoiceOption) -> String {
        voice.language + (voice.isEnhanced ? " · Enhanced" : "")
    }

    private func optionLabel(title: String, detail: String, selected: Bool) -> some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                Text(detail)
                    .font(.caption)
                    .foregroundStyle(Theme.textSoft)
            }
            Spacer()
            if selected {
                Image(systemName: "checkmark").foregroundStyle(Theme.textAccent)
            }
        }
    }

    /// Tippen wählt die Stimme aus und spielt kurz vor. `nil` = Automatisch.
    private func select(_ voice: VoiceOption?) {
        voiceID = voice?.id ?? ""
        play(voice)
    }

    private func play(_ voice: VoiceOption?) {
        playID += 1
        let token = playID
        speaking = true
        let english = voice.map { $0.language.hasPrefix("en") } ?? false
        let sentence = english
            ? "Hi, I'm your assistant. This is how I sound."
            : "Hallo, ich bin dein Assistent. So klinge ich."
        Task {
            await speaker.speak(sentence, voiceID: voice?.id)
            if playID == token { speaking = false }
        }
    }

    private func stop() {
        playID += 1
        speaking = false
        Task { await speaker.stop() }
    }
}

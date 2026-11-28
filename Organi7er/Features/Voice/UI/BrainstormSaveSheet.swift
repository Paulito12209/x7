import SwiftUI
import SwiftData

/// Abschluss: Notiz mit Titel und Zusammenfassung speichern, Vorschläge als Aufgaben/Termine übernehmen.
struct BrainstormSaveSheet: View {
    let turns: [ChatTurn]
    var onDone: () -> Void

    @Environment(\.modelContext) private var context
    @State private var summary: BrainstormSummary
    @State private var saveNote = true
    @State private var loading = true
    @AppStorage(VoiceSettings.userName) private var userName = ""

    init(turns: [ChatTurn], onDone: @escaping () -> Void) {
        self.turns = turns
        self.onDone = onDone
        _summary = State(initialValue: BrainstormSummary.make(from: turns))
    }

    var body: some View {
        NavigationStack {
            Form {
                if loading {
                    Section { HStack { ProgressView(); Text("Fasse zusammen …").foregroundStyle(Theme.textMuted) } }
                }
                Section {
                    Toggle("Als Notiz speichern", isOn: $saveNote)
                    if saveNote {
                        TextField("Titel", text: $summary.title)
                        TextField("Zusammenfassung", text: $summary.body, axis: .vertical)
                            .lineLimit(4...14)
                    }
                }
                if !summary.suggestions.isEmpty {
                    Section("Vorschläge") {
                        ForEach($summary.suggestions) { $s in
                            HStack(alignment: .top, spacing: 10) {
                                Toggle("", isOn: $s.include).labelsHidden()
                                VStack(alignment: .leading, spacing: 4) {
                                    Label(s.kind == .task ? "Aufgabe" : "Termin",
                                          systemImage: s.kind == .task ? "checkmark.circle" : "calendar")
                                        .font(.caption).foregroundStyle(Theme.textSoft)
                                    TextField("Titel", text: $s.title, axis: .vertical)
                                }
                            }
                        }
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .background(Theme.bg)
            .listRowBackground(Theme.surface)
            .tint(Theme.tint)
            .task {
                let name = userName.trimmingCharacters(in: .whitespacesAndNewlines)
                summary = await BrainstormSummary.generate(from: turns, userName: name.isEmpty ? nil : name)
                loading = false
            }
            .navigationTitle("Brainstorm sichern")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Verwerfen", role: .destructive) { onDone() }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Speichern") { save() }.fontWeight(.semibold).disabled(loading)
                }
            }
        }
        .presentationDetents([.large])
        .interactiveDismissDisabled()
    }

    private func save() {
        if saveNote {
            let t = summary.title.trimmingCharacters(in: .whitespacesAndNewlines)
            context.insert(Note(title: t.isEmpty ? "Brainstorm" : t, body: summary.body))
        }
        for s in summary.suggestions where s.include {
            let title = s.title.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !title.isEmpty else { continue }
            switch s.kind {
            case .task: context.insert(TaskItem(title: title, dueAt: s.date))
            case .event: context.insert(Event(title: title, start: s.date, status: s.date == nil ? .draft : .active))
            }
        }
        try? context.save()
        onDone()
    }
}

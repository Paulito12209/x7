import SwiftUI
import SwiftData

/// Suche über Termine, Aufgaben und Notizen, portiert aus Android feature/search/Search.kt.
/// Sheet-tauglich: eigener Fertig-Knopf. Treffer werden nur angezeigt, Tippen öffnet nichts Neues.
struct SearchScreen: View {
    @Environment(\.dismiss) private var dismiss
    @Query private var events: [Event]
    @Query private var tasks: [TaskItem]
    @Query private var notes: [Note]
    @State private var query = ""
    @FocusState private var focused: Bool

    private var term: String {
        query.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private func hit(_ fields: String...) -> Bool {
        fields.contains { $0.localizedStandardContains(term) }
    }

    private var eventHits: [StHit] {
        guard !term.isEmpty else { return [] }
        return events
            .filter { hit($0.title, $0.location, $0.note) }
            .sorted { ($0.start ?? .distantFuture) < ($1.start ?? .distantFuture) }
            .map { e in
                StHit(
                    icon: EntryType.event.icon,
                    color: Theme.calendarInk(e.calendarName),
                    title: e.title,
                    subtitle: [stWhen(e), e.location].filter { !$0.isEmpty }.joined(separator: " · ")
                )
            }
    }

    private var taskHits: [StHit] {
        guard !term.isEmpty else { return [] }
        return tasks
            .filter { hit($0.title, $0.note, $0.listName) }
            .sorted { ($0.dueAt ?? .distantFuture) < ($1.dueAt ?? .distantFuture) }
            .map { t in
                let due = t.dueAt.map { "Fällig " + $0.formatted(.dateTime.day().month(.abbreviated).locale(stLocale)) } ?? "Ohne Datum"
                return StHit(
                    icon: EntryType.task.icon,
                    color: EntryType.task.ink,
                    title: t.title,
                    subtitle: [due, t.listName].filter { !$0.isEmpty }.joined(separator: " · ")
                )
            }
    }

    private var noteHits: [StHit] {
        guard !term.isEmpty else { return [] }
        return notes
            .filter { hit($0.title, $0.body) }
            .map { n in
                StHit(
                    icon: EntryType.note.icon,
                    color: EntryType.note.ink,
                    title: n.title.isEmpty ? "Ohne Titel" : n.title,
                    subtitle: String(n.body.prefix(90))
                )
            }
    }

    private var total: Int {
        eventHits.count + taskHits.count + noteHits.count
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    searchField
                    results
                }
                .padding(.horizontal, Theme.margin)
                .padding(.top, 12)
                .padding(.bottom, 24)
            }
            .scrollIndicators(.hidden)
            .background(Theme.bg)
            .navigationTitle("Suche")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Fertig") { dismiss() }.fontWeight(.semibold)
                }
            }
            .onAppear { focused = true }
        }
    }

    private var searchField: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass").foregroundStyle(Theme.textSoft)
            TextField("Suchen", text: $query, prompt: Text("Suchen").foregroundStyle(Theme.textSoft))
                .foregroundStyle(Theme.text)
                .submitLabel(.search)
                .focused($focused)
            if !query.isEmpty {
                Button { query = "" } label: {
                    Image(systemName: "xmark.circle.fill").foregroundStyle(Theme.textSoft)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Suche leeren")
            }
        }
        .padding(.horizontal, 14)
        .frame(height: 48)
        .glassEffect(.regular, in: .capsule)
    }

    @ViewBuilder
    private var results: some View {
        if term.isEmpty {
            Text("Termine, Aufgaben und Notizen durchsuchen.")
                .font(.subheadline)
                .foregroundStyle(Theme.textSoft)
        } else if total == 0 {
            Text("Nichts gefunden für „\(term)“.")
                .font(.subheadline)
                .foregroundStyle(Theme.textSoft)
        } else {
            if !eventHits.isEmpty { StSection(title: "Termine", hits: eventHits) }
            if !taskHits.isEmpty { StSection(title: "Aufgaben", hits: taskHits) }
            if !noteHits.isEmpty { StSection(title: "Notizen", hits: noteHits) }
        }
    }
}

// MARK: - Hilfen

private let stLocale = Locale(identifier: "de_DE")

private func stWhen(_ e: Event) -> String {
    guard let start = e.start else { return "Ohne Zeit" }
    let day = start.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated).locale(stLocale))
    return e.allDay ? "\(day), ganztägig" : "\(day), \(start.timeText)"
}

struct StHit: Identifiable {
    let id = UUID()
    let icon: String
    let color: Color
    let title: String
    let subtitle: String
}

private struct StSection: View {
    let title: String
    let hits: [StHit]

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("\(title) · \(hits.count)")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(Theme.textSoft)
            ForEach(hits) { hit in
                StRow(hit: hit)
            }
        }
    }
}

private struct StRow: View {
    let hit: StHit

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: hit.icon)
                .font(.system(size: 15, weight: .medium))
                .foregroundStyle(hit.color)
                .frame(width: 22)
                .padding(.top, 2)
            VStack(alignment: .leading, spacing: 3) {
                Text(hit.title)
                    .font(.body.weight(.semibold))
                    .foregroundStyle(Theme.text)
                    .lineLimit(1)
                if !hit.subtitle.isEmpty {
                    Text(hit.subtitle)
                        .font(.subheadline)
                        .foregroundStyle(Theme.textMuted)
                        .lineLimit(2)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.surface, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }
}

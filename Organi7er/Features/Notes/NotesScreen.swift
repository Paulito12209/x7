import SwiftUI
import SwiftData
import PhotosUI
import UIKit

/// Notizen-Reiter, portiert aus Android feature/notes/Notes.kt (Segment, Suche, Filter, Feed nach Tagen).
/// Anlegen läuft über den Composer, deshalb hier kein eigener Neu-Knopf.
struct NotesScreen: View {
    /// Ändert sich bei erneutem Tipp auf den aktiven Reiter: nach oben scrollen.
    var scrollToTopTick = 0
    var openSearch: () -> Void = {}
    var openSettings: () -> Void = {}

    @Query(sort: \Note.createdAt, order: .reverse) private var notes: [Note]
    @State private var segment: NtSegment = .active
    @State private var filter: NtFilter = .all
    @State private var search = ""
    @State private var newestFirst = true
    @State private var selected: Note?

    var body: some View {
        VStack(spacing: 12) {
            ScreenHeader(title: "Notizen", openSearch: openSearch, openSettings: openSettings)
            Picker("Ansicht", selection: $segment) {
                ForEach(NtSegment.allCases) { Text($0.label).tag($0) }
            }
            .pickerStyle(.segmented)
            .padding(.horizontal, Theme.margin)

            switch segment {
            case .draft:
                draftList
            case .active:
                searchRow
                filterTiles
                feed
            case .done:
                searchRow
                hint("Abgeschlossene Notizen bleiben durchsuchbar.")
                feed
            }
        }
        .sheet(item: $selected) { note in NtNoteDetail(note: note).appAppearance() }
    }

    // MARK: - Daten

    private var drafts: [Note] {
        notes.filter { $0.status == .draft }
    }

    private var inSegment: [Note] {
        notes.filter { $0.status == segment.status }
    }

    private var searched: [Note] {
        let q = search.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return inSegment }
        return inSegment.filter { $0.title.localizedStandardContains(q) || $0.body.localizedStandardContains(q) }
    }

    private func count(for f: NtFilter) -> Int {
        searched.filter { f.matches($0) }.count
    }

    /// Sichtbare Notizen; `notes` ist bereits neueste zuerst.
    private var visible: [Note] {
        let list = searched.filter { filter.matches($0) }
        return newestFirst ? list : Array(list.reversed())
    }

    private var groups: [NtDayGroup] {
        let cal = Calendar.current
        let byDay = Dictionary(grouping: visible) { cal.startOfDay(for: $0.createdAt) }
        let days = byDay.keys.sorted { newestFirst ? $0 > $1 : $0 < $1 }
        return days.map { NtDayGroup(day: $0, notes: byDay[$0] ?? []) }
    }

    private func dayLabel(_ day: Date) -> String {
        let cal = Calendar.current
        if cal.isDateInToday(day) { return "Heute" }
        if cal.isDateInYesterday(day) { return "Gestern" }
        return day.dayTitle
    }

    // MARK: - Bausteine

    private func hint(_ text: String) -> some View {
        Text(text)
            .font(.subheadline)
            .foregroundStyle(Theme.textSoft)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, Theme.margin)
    }

    private var draftList: some View {
        VStack(alignment: .leading, spacing: 12) {
            hint("Schnelle Gedanken, noch ohne Titel oder Ordnung.")
            ScrollView {
                if drafts.isEmpty {
                    hint("Keine Entwürfe.").padding(.top, 20)
                } else {
                    rowList(drafts, draft: true)
                        .padding(.horizontal, Theme.margin)
                }
            }
            .scrollIndicators(.hidden)
            .pullToSearch()
            .scrollsToTop(on: scrollToTopTick)
        }
    }

    private var searchRow: some View {
        HStack(spacing: 10) {
            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass").foregroundStyle(Theme.textSoft)
                TextField("Notiz oder Bild suchen", text: $search, prompt: Text("Notiz oder Bild suchen").foregroundStyle(Theme.textSoft))
                    .foregroundStyle(Theme.text)
                    .submitLabel(.search)
                if !search.isEmpty {
                    Button { search = "" } label: {
                        Image(systemName: "xmark.circle.fill").foregroundStyle(Theme.textSoft)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Suche leeren")
                }
            }
            .padding(.horizontal, 14)
            .frame(height: 44)
            .glassEffect(.regular, in: .capsule)

            Menu {
                Picker("Sortierung", selection: $newestFirst) {
                    Text("Neueste zuerst").tag(true)
                    Text("Älteste zuerst").tag(false)
                }
            } label: {
                Image(systemName: "arrow.up.arrow.down")
                    .foregroundStyle(Theme.text)
                    .frame(width: 44, height: 44)
                    .glassEffect(.regular, in: .circle)
            }
            .accessibilityLabel("Sortierung")
        }
        .padding(.horizontal, Theme.margin)
    }

    private var filterTiles: some View {
        HStack(spacing: 8) {
            ForEach(NtFilter.allCases) { f in
                Button { filter = f } label: {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(f.label)
                            .font(.subheadline.weight(.medium))
                        Text("\(count(for: f))")
                            .font(.title3.weight(.semibold))
                            .monospacedDigit()
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(12)
                    .tokenFill(filter == f ? .accent : .surface, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, Theme.margin)
    }

    private var feed: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 18) {
                ForEach(groups) { group in
                    VStack(alignment: .leading, spacing: 8) {
                        Text(dayLabel(group.day))
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(Theme.textSoft)
                            .padding(.horizontal, Theme.margin)
                        rowList(group.notes, draft: false)
                            .padding(.horizontal, Theme.margin)
                    }
                }
                if groups.isEmpty {
                    hint(search.isEmpty ? "Noch keine Notizen." : "Nichts gefunden.")
                        .padding(.top, 40)
                }
            }
            .padding(.bottom, 16)
        }
        .scrollIndicators(.hidden)
        .pullToSearch()
        .scrollsToTop(on: scrollToTopTick)
    }

    /// Karten mit gemeinsamer Kontur: oben und unten rund, dazwischen schmale Fugen.
    private func rowList(_ list: [Note], draft: Bool) -> some View {
        VStack(spacing: 2) {
            ForEach(Array(list.enumerated()), id: \.element.persistentModelID) { index, note in
                let first = index == 0
                let last = index == list.count - 1
                let shape = UnevenRoundedRectangle(
                    topLeadingRadius: first ? 16 : 4,
                    bottomLeadingRadius: last ? 16 : 4,
                    bottomTrailingRadius: last ? 16 : 4,
                    topTrailingRadius: first ? 16 : 4,
                    style: .continuous
                )
                Button { selected = note } label: {
                    NtNoteRow(note: note, shape: shape, draft: draft)
                }
                .buttonStyle(.plain)
            }
        }
    }
}

// MARK: - Typen

enum NtSegment: String, CaseIterable, Identifiable {
    case draft, active, done
    var id: String { rawValue }
    var label: String { switch self { case .draft: "Entwürfe"; case .active: "Aktiv"; case .done: "Erledigt" } }
    var status: Status { switch self { case .draft: .draft; case .active: .active; case .done: .done } }
}

enum NtFilter: String, CaseIterable, Identifiable {
    case all, withImage, textOnly
    var id: String { rawValue }
    var label: String { switch self { case .all: "Alle"; case .withImage: "Mit Bild"; case .textOnly: "Nur Text" } }
    func matches(_ note: Note) -> Bool {
        switch self {
        case .all: true
        case .withImage: !note.imageData.isEmpty
        case .textOnly: note.imageData.isEmpty
        }
    }
}

struct NtDayGroup: Identifiable {
    let day: Date
    let notes: [Note]
    var id: Date { day }
}

/// Relative Zeitangabe für Entwürfe, wie in der Android-App („vor 3 Tagen“).
private func ntAgo(_ date: Date, now: Date = Date()) -> String {
    let cal = Calendar.current
    let days = cal.dateComponents([.day], from: cal.startOfDay(for: date), to: cal.startOfDay(for: now)).day ?? 0
    switch days {
    case ..<1: return "heute, \(date.timeText)"
    case 1: return "gestern"
    case 2..<7: return "vor \(days) Tagen"
    case 7..<14: return "vor 1 Woche"
    case 14..<31: return "vor \(days / 7) Wochen"
    default: return date.formatted(.dateTime.day().month().year().locale(Locale(identifier: "de_DE")))
    }
}

// MARK: - Zeile

struct NtNoteRow: View {
    let note: Note
    let shape: UnevenRoundedRectangle
    var draft = false
    /// Verknüpfter Kontakt mit Bild → Bild als Hintergrund, Schrift `onMedia` (in beiden Modi gleich).
    private var onImage: Bool { note.contact?.cardImageData != nil }

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    Text(note.title.isEmpty ? "Ohne Titel" : note.title)
                        .font(.body.weight(.semibold))
                        .foregroundStyle(onImage ? Theme.onMedia : Theme.text)
                        .lineLimit(1)
                    if note.focused {
                        Image(systemName: "flag.fill")
                            .font(.caption)
                            .foregroundStyle(Theme.iconNote)
                    }
                    if !note.imageData.isEmpty {
                        Image(systemName: "photo")
                            .font(.caption)
                            .foregroundStyle(onImage ? Theme.onMedia.opacity(0.8) : Theme.textSoft)
                    }
                }
                if !note.body.isEmpty {
                    Text(note.body)
                        .font(.subheadline)
                        .foregroundStyle(onImage ? Theme.onMedia.opacity(0.85) : Theme.textMuted)
                        .lineLimit(2)
                }
            }
            Spacer(minLength: 8)
            VStack(alignment: .trailing, spacing: 6) {
                Text(draft ? ntAgo(note.createdAt) : note.createdAt.timeText)
                    .font(.caption)
                    .foregroundStyle(onImage ? Theme.onMedia.opacity(0.8) : Theme.textSoft)
                    .monospacedDigit()
                if let c = note.contact {
                    ContactAvatar(contact: c, size: 26)
                        .overlay(Circle().stroke(Theme.onMedia.opacity(onImage ? 0.7 : 0), lineWidth: 1.5))
                }
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background {
            if let data = note.contact?.cardImageData { ContactBackdrop(data: data) } else { Theme.surface }
        }
        .clipShape(shape)
        .contentShape(shape)
    }
}

// MARK: - Detail auf liniertem Papier (NoteDetail.kt)

/// Notizpapier: hell cremefarben mit Navy-Schrift, dunkel warmes Dunkelbraun mit heller Schrift (Theme.paper / onPaper).
private let ntPaper = Theme.paper

struct NtLinedPaper: View {
    static let step: CGFloat = 24
    /// Abhängigkeit vom Modus, damit der Canvas beim Umschalten neu zeichnet.
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let _ = scheme
        Canvas { gc, size in
            var path = Path()
            var y = NtLinedPaper.step
            while y < size.height {
                path.move(to: CGPoint(x: 0, y: y))
                path.addLine(to: CGPoint(x: size.width, y: y))
                y += NtLinedPaper.step
            }
            gc.stroke(path, with: .color(Theme.paperLine), lineWidth: 1)
        }
    }
}

/// Auswahl eines Bildes für die Vollansicht.
struct NtImageRef: Identifiable {
    let id: Int
}

struct NtNoteDetail: View {
    @Bindable var note: Note
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @State private var confirmDelete = false
    @State private var viewing: NtImageRef?
    @State private var pickerItems: [PhotosPickerItem] = []

    private static let textSize: CGFloat = 17
    /// Zusätzlicher Zeilenabstand, damit der Zeilenabstand 24 pt beträgt.
    private static let extraLineSpacing: CGFloat = max(0, NtLinedPaper.step - UIFont.systemFont(ofSize: textSize).lineHeight)

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    imageStrip
                    TextField("Titel", text: $note.title, prompt: Text("Titel").foregroundStyle(Theme.onPaperMuted), axis: .vertical)
                        .font(.system(size: 22, weight: .semibold))
                        .foregroundStyle(Theme.onPaper)
                    TextEditor(text: $note.body)
                        .font(.system(size: Self.textSize))
                        .lineSpacing(Self.extraLineSpacing)
                        .foregroundStyle(Theme.onPaper)
                        .scrollContentBackground(.hidden)
                        .frame(minHeight: 320)
                        .background { NtLinedPaper() }
                    statusPicker
                    reminderSection
                }
                .padding(20)
            }
            .background(ntPaper)
            .navigationTitle("Notiz")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button(role: .destructive) { confirmDelete = true } label: {
                        Image(systemName: "trash")
                    }
                    .accessibilityLabel("Notiz löschen")
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button { note.focused.toggle() } label: {
                        Image(systemName: note.focused ? "flag.fill" : "flag")
                    }
                    .accessibilityLabel(note.focused ? "Nicht mehr fokussieren" : "Fokussieren")
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Fertig") { dismiss() }.fontWeight(.semibold)
                }
            }
            .toolbarBackground(ntPaper, for: .navigationBar)
            .toolbarBackground(.visible, for: .navigationBar)
            .tint(Theme.tint)
            .confirmationDialog("Diese Notiz löschen?", isPresented: $confirmDelete, titleVisibility: .visible) {
                Button("Löschen", role: .destructive) {
                    context.delete(note)
                    dismiss()
                }
                Button("Abbrechen", role: .cancel) {}
            } message: {
                Text("Die Notiz und ihre Bilder werden endgültig entfernt.")
            }
            .fullScreenCover(item: $viewing) { ref in
                NtImageViewer(note: note, index: ref.id).appAppearance()
            }
        }
        .onAppear { note.openedAt = Date() }
    }

    // MARK: - Bausteine

    /// Bilder als horizontaler Stapel, am Ende der Knopf zum Hinzufügen aus der Galerie.
    private var imageStrip: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 8) {
                ForEach(Array(note.imageData.enumerated()), id: \.offset) { index, data in
                    Button { viewing = NtImageRef(id: index) } label: {
                        NtThumb(data: data)
                            .frame(width: 120, height: 156)
                            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Bild öffnen")
                }
                PhotosPicker(selection: $pickerItems, maxSelectionCount: 8, matching: .images) {
                    VStack(spacing: 6) {
                        Image(systemName: "photo.badge.plus").font(.system(size: 20))
                        Text("Bild").font(.footnote)
                    }
                    .foregroundStyle(Theme.onPaper)
                    .frame(width: 120, height: 156)
                    .background(Theme.onPaper.opacity(0.07), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                }
                .accessibilityLabel("Bild aus Galerie")
            }
        }
        .scrollIndicators(.hidden)
        .onChange(of: pickerItems) { _, items in
            Task { @MainActor in
                for item in items {
                    if let data = try? await item.loadTransferable(type: Data.self) {
                        note.imageData.append(data)
                    }
                }
                pickerItems = []
            }
        }
    }

    private var statusPicker: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Status")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(Theme.onPaperMuted)
            Picker("Status", selection: $note.status) {
                Text("Entwurf").tag(Status.draft)
                Text("Aktiv").tag(Status.active)
                Text("Erledigt").tag(Status.done)
            }
            .pickerStyle(.segmented)
        }
    }

    private var reminderSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Toggle("Erinnerung", isOn: Binding(
                get: { note.reminderAt != nil },
                set: { note.reminderAt = $0 ? (note.reminderAt ?? Date().addingTimeInterval(3600)) : nil }
            ))
            if let reminder = note.reminderAt {
                DatePicker("Zeitpunkt", selection: Binding(
                    get: { reminder },
                    set: { note.reminderAt = $0 }
                ), displayedComponents: [.date, .hourAndMinute])
            }
        }
        .foregroundStyle(Theme.onPaper)
        .tint(Theme.tint)
    }
}

/// Vorschaubild aus den gespeicherten Bilddaten.
struct NtThumb: View {
    let data: Data

    var body: some View {
        if let image = UIImage(data: data) {
            Image(uiImage: image)
                .resizable()
                .scaledToFill()
                .clipped()
        } else {
            Theme.surface
        }
    }
}

/// Vollbild mit Zoom (Pinch) und Entfernen des Bildes.
struct NtImageViewer: View {
    let note: Note
    let index: Int
    @Environment(\.dismiss) private var dismiss
    @State private var scale: CGFloat = 1
    @State private var lastScale: CGFloat = 1
    @State private var confirmRemove = false

    private var image: UIImage? {
        guard note.imageData.indices.contains(index) else { return nil }
        return UIImage(data: note.imageData[index])
    }

    var body: some View {
        ZStack(alignment: .topTrailing) {
            Theme.mediaScrim.ignoresSafeArea()
            if let image {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFit()
                    .scaleEffect(scale)
                    .gesture(
                        MagnifyGesture()
                            .onChanged { value in scale = min(5, max(1, lastScale * value.magnification)) }
                            .onEnded { _ in lastScale = scale }
                    )
            }
            HStack(spacing: 12) {
                Button(role: .destructive) { confirmRemove = true } label: {
                    Image(systemName: "trash").font(.title3)
                }
                .accessibilityLabel("Bild entfernen")
                Button { dismiss() } label: {
                    Image(systemName: "xmark").font(.title3)
                }
                .accessibilityLabel("Schließen")
            }
            .foregroundStyle(Theme.onMedia)
            .padding()
        }
        .confirmationDialog("Bild entfernen?", isPresented: $confirmRemove, titleVisibility: .visible) {
            Button("Entfernen", role: .destructive) {
                if note.imageData.indices.contains(index) { note.imageData.remove(at: index) }
                dismiss()
            }
            Button("Abbrechen", role: .cancel) {}
        } message: {
            Text("Das Bild wird aus der Notiz gelöscht.")
        }
    }
}

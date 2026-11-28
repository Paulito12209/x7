import SwiftUI
import SwiftData

/// Segment-Auswahl der Aufgaben-Ansicht (wie Android).
private enum TskFilter: String, CaseIterable, Identifiable {
    case draft, active, done
    var id: String { rawValue }
    var label: String { switch self { case .draft: "Entwürfe"; case .active: "Aktiv"; case .done: "Erledigt" } }
}

/// Pille: aktiv volle Akzentfläche mit passender Schrift, sonst Glas mit Theme-Text.
private struct PillStyle: ViewModifier {
    let selected: Bool
    func body(content: Content) -> some View {
        if selected {
            content.tokenFill(.accent, in: Capsule())
        } else {
            content
                .foregroundStyle(Theme.textMuted)
                .glassEffect(.regular.interactive(), in: .capsule)
        }
    }
}

/// Montag als erster Wochentag, deutsches Datumsformat.
private var tskDE: Calendar {
    var c = Calendar(identifier: .gregorian)
    c.locale = Locale(identifier: "de_DE")
    c.firstWeekday = 2
    return c
}

/// Gruppenform: äußere Ecken 16, innen 4.
private func tskGroupShape(_ index: Int, _ count: Int) -> UnevenRoundedRectangle {
    let top: CGFloat = index == 0 ? 16 : 4
    let bottom: CGFloat = index == count - 1 ? 16 : 4
    return UnevenRoundedRectangle(topLeadingRadius: top, bottomLeadingRadius: bottom,
                                  bottomTrailingRadius: bottom, topTrailingRadius: top, style: .continuous)
}

private func tskSubColor(_ s: TaskSubStatus) -> Color {
    switch s {
    case .inProgress: Theme.textAccent
    case .blocked: Theme.textDanger
    case .postponed: Theme.textSoft
    }
}

/// Datum als Wort: Heute, Morgen, Gestern, sonst „Do., 28. Nov.“.
private func tskDayLabel(_ d: Date) -> String {
    let cal = tskDE
    if cal.isDateInToday(d) { return "Heute" }
    if cal.isDateInTomorrow(d) { return "Morgen" }
    if cal.isDateInYesterday(d) { return "Gestern" }
    return d.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated).locale(Locale(identifier: "de_DE")))
}

/// „vor 2 Stunden“ auf Deutsch.
private func tskAgo(_ d: Date) -> String {
    d.formatted(.relative(presentation: .named, unitsStyle: .wide).locale(Locale(identifier: "de_DE")))
}

/// Gruppenüberschrift (Overline wie Android).
private func tskOverline(_ text: String, danger: Bool = false) -> some View {
    Text(text)
        .font(.caption.weight(.semibold))
        .textCase(.uppercase)
        .tracking(0.8)
        .foregroundStyle(danger ? Theme.textDanger : Theme.textSoft)
        .padding(.leading, 4)
}

/// Aufgaben: Kopfzeile mit Sortierknopf, Segment (Entwürfe · Aktiv · Erledigt), gruppierte Liste.
/// Abhaken zeigt eine Rückgängig-Leiste.
struct TasksScreen: View {
    /// Ändert sich bei erneutem Tipp auf den aktiven Reiter: nach oben scrollen.
    var scrollToTopTick = 0
    var openSearch: () -> Void = {}
    var openSettings: () -> Void = {}

    @Query private var tasks: [TaskItem]
    @State private var filter: TskFilter = .active
    @State private var sortByPriority = false
    @State private var showOlderDone = false
    @State private var editing: TaskItem?
    @State private var editPlanning = false
    @State private var lastDone: TaskItem?
    @State private var undoToken = UUID()
    @State private var keyboardVisible = false

    /// Pillen sitzen 12 pt über dem Composer (Unterkante `BottomNav.composerBottom`, Höhe ca. 56 pt).
    /// Das Overlay ignoriert die Safe Area (AppRoot setzt dort ein großes `safeAreaPadding`), der Wert gilt ab Geräterand.
    private static let pillsBottom: CGFloat = BottomNav.composerBottom + 56 + 12
    /// Platz am Listenende: Pillenhöhe (ca. 44 pt) + Luft, damit der letzte Eintrag darüber hinaus scrollt.
    /// Liste endet bereits am Composer-Unterbau, daher nur Überstand der Pillen plus Abstand.
    private static let listBottomInset: CGFloat = 16 + 56

    private struct TskGroup: Identifiable {
        let title: String
        let items: [TaskItem]
        /// Bei „Heute“ steht das Datum nicht in der Zeile, nur die Uhrzeit.
        let showDate: Bool
        var id: String { title }
    }

    private var listNames: [String] {
        Array(Set(tasks.map(\.listName).filter { !$0.isEmpty })).sorted()
    }

    var body: some View {
        VStack(spacing: 0) {
            ScreenHeader(title: "Aufgaben", openSearch: openSearch, openSettings: openSettings, titleTrailing: {
                if filter == .active {
                    Menu {
                        Picker("Sortieren", selection: $sortByPriority) {
                            Text("Nach Fälligkeit").tag(false)
                            Text("Nach Priorität").tag(true)
                        }
                    } label: { InlineMenuLabel(sortByPriority ? "Priorität" : "Fälligkeit") }
                    .accessibilityLabel("Sortieren")
                }
            })

            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    switch filter {
                    case .draft: draftList
                    case .active: activeList
                    case .done: doneList
                    }
                }
                .padding(.horizontal, Theme.margin)
                .padding(.top, 14)
                .padding(.bottom, Self.listBottomInset)
            }
            .scrollIndicators(.hidden)
            .pullToSearch()
            .scrollsToTop(on: scrollToTopTick)
        }
        .overlay(alignment: .bottom) { bottomOverlay }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillShowNotification)) { _ in
            withAnimation(.easeOut(duration: 0.15)) { keyboardVisible = true }
        }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillHideNotification)) { _ in
            withAnimation(.easeOut(duration: 0.15)) { keyboardVisible = false }
        }
        .animation(.snappy, value: lastDone?.persistentModelID)
        .task(id: undoToken) {
            guard lastDone != nil else { return }
            try? await Task.sleep(for: .seconds(4))
            if !Task.isCancelled { lastDone = nil }
        }
        .sheet(item: $editing) { t in
            TskSheet(task: t, planning: editPlanning, listNames: listNames).appAppearance()
        }
    }

    // MARK: Aktionen

    private func open(_ t: TaskItem, planning: Bool = false) {
        t.openedAt = .now
        editPlanning = planning
        editing = t
    }

    private func complete(_ t: TaskItem) {
        t.status = .done
        t.doneAt = .now
        lastDone = t
        undoToken = UUID()
    }

    private func reopen(_ t: TaskItem) {
        t.status = .active
        t.doneAt = nil
    }

    /// Unten: Rückgängig-Leiste über den schwebenden Filter-Pillen, beides über dem Composer.
    private var bottomOverlay: some View {
        VStack(spacing: 10) {
            undoBar
            filterPills
                .opacity(keyboardVisible ? 0 : 1)
                .allowsHitTesting(!keyboardVisible)
        }
        .padding(.bottom, Self.pillsBottom)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
        .ignoresSafeArea()
    }

    /// Drei Liquid-Glass-Pillen; die aktive mit voller Akzentfläche.
    private var filterPills: some View {
        GlassEffectContainer(spacing: 8) {
            HStack(spacing: 8) {
                ForEach(TskFilter.allCases) { f in
                    Button {
                        withAnimation(.snappy) { filter = f }
                    } label: {
                        Text(f.label)
                            .font(.subheadline.weight(.semibold))
                            .padding(.horizontal, 16)
                            .frame(height: 40)
                    }
                    .buttonStyle(.plain)
                    .modifier(PillStyle(selected: filter == f))
                    .accessibilityAddTraits(filter == f ? .isSelected : [])
                }
            }
        }
    }

    /// Rückgängig-Leiste nach dem Abhaken (verschwindet nach 4 Sekunden).
    @ViewBuilder
    private var undoBar: some View {
        if let t = lastDone {
            HStack(spacing: 12) {
                Text("„\(t.title)“ erledigt")
                    .font(.subheadline)
                    .foregroundStyle(Theme.text)
                    .lineLimit(1)
                Spacer(minLength: 0)
                Button("Rückgängig") {
                    t.status = .active
                    t.doneAt = nil
                    lastDone = nil
                }
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Theme.textNote)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .glassEffect(.regular, in: .rect(cornerRadius: 16))
            .padding(.horizontal, Theme.margin)
            .transition(.move(edge: .bottom).combined(with: .opacity))
        }
    }

    // MARK: Gruppierung

    /// Sortierung wie Android: nach Fälligkeit oder nach Priorität.
    private func ordered(_ list: [TaskItem]) -> [TaskItem] {
        list.sorted { a, b in
            let pa = a.priority == .high ? 0 : 1
            let pb = b.priority == .high ? 0 : 1
            let da = a.dueAt ?? .distantFuture
            let db = b.dueAt ?? .distantFuture
            return sortByPriority ? (pa, da) < (pb, db) : (da, pa) < (db, pb)
        }
    }

    /// Aktive Aufgaben: Überfällig, Heute, Diese Woche, Später (leere Gruppen entfallen).
    private var groups: [TskGroup] {
        let cal = tskDE
        let now = Date.now
        let today = cal.startOfDay(for: now)
        let tomorrow = cal.date(byAdding: .day, value: 1, to: today) ?? today
        let weekEnd = cal.dateInterval(of: .weekOfYear, for: now)?.end ?? tomorrow

        var overdue: [TaskItem] = []
        var todays: [TaskItem] = []
        var week: [TaskItem] = []
        var later: [TaskItem] = []
        for t in tasks where t.status == .active {
            guard let due = t.dueAt else { later.append(t); continue }
            if due < today { overdue.append(t) }
            else if due < tomorrow { todays.append(t) }
            else if due < weekEnd { week.append(t) }
            else { later.append(t) }
        }
        return [
            TskGroup(title: "Überfällig", items: ordered(overdue), showDate: true),
            TskGroup(title: "Heute", items: ordered(todays), showDate: false),
            TskGroup(title: "Diese Woche", items: ordered(week), showDate: true),
            TskGroup(title: "Später", items: ordered(later), showDate: true),
        ].filter { !$0.items.isEmpty }
    }

    // MARK: Listen

    private var activeList: some View {
        VStack(alignment: .leading, spacing: 20) {
            ForEach(groups) { g in
                VStack(alignment: .leading, spacing: 10) {
                    tskOverline(g.title, danger: g.title == "Überfällig")
                    VStack(spacing: 2) {
                        ForEach(Array(g.items.enumerated()), id: \.element.persistentModelID) { i, t in
                            TskRow(task: t, showDate: g.showDate, index: i, count: g.items.count,
                                   onComplete: { complete(t) },
                                   onOpen: { open(t) })
                        }
                    }
                }
            }
            if groups.isEmpty {
                emptyState("Alles erledigt. Neue Aufgaben legst du unten im Composer an.")
            }
        }
    }

    private var draftList: some View {
        let items = tasks.filter { $0.status == .draft }.sorted { $0.createdAt > $1.createdAt }
        return VStack(alignment: .leading, spacing: 10) {
            Text("Gedanken ohne Datum. Erst wenn du einen Entwurf planst, wird er aktiv.")
                .font(.footnote)
                .foregroundStyle(Theme.textSoft)
            if items.isEmpty { emptyState("Keine Entwürfe. Aufgaben ohne Datum landen hier.") }
            VStack(spacing: 2) {
                ForEach(Array(items.enumerated()), id: \.element.persistentModelID) { i, t in
                    TskDraftRow(task: t, index: i, count: items.count,
                                onOpen: { open(t) },
                                onPlan: { open(t, planning: true) })
                }
            }
        }
    }

    private var doneList: some View {
        let done = tasks.filter { $0.status == .done }
            .sorted { ($0.doneAt ?? .distantPast) > ($1.doneAt ?? .distantPast) }
        let cutoff = Date.now.addingTimeInterval(-30 * 86_400)
        let recent = done.filter { ($0.doneAt ?? .distantPast) >= cutoff }
        let older = done.filter { ($0.doneAt ?? .distantPast) < cutoff }
        return VStack(alignment: .leading, spacing: 20) {
            if done.isEmpty { emptyState("Noch nichts erledigt.") }
            if !recent.isEmpty {
                VStack(alignment: .leading, spacing: 10) {
                    tskOverline("Letzte 30 Tage")
                    doneRows(recent)
                }
            }
            if !older.isEmpty {
                VStack(alignment: .leading, spacing: 10) {
                    Button(showOlderDone ? "Ältere ausblenden" : "Ältere anzeigen (\(older.count))") {
                        withAnimation(.snappy) { showOlderDone.toggle() }
                    }
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Theme.textAccent)
                    .buttonStyle(.plain)
                    .padding(.leading, 4)
                    if showOlderDone { doneRows(older) }
                }
            }
        }
    }

    private func doneRows(_ list: [TaskItem]) -> some View {
        VStack(spacing: 2) {
            ForEach(Array(list.enumerated()), id: \.element.persistentModelID) { i, t in
                TskDoneRow(task: t, index: i, count: list.count,
                           onReopen: { reopen(t) },
                           onOpen: { open(t) })
            }
        }
    }

    private func emptyState(_ text: String) -> some View {
        Text(text)
            .font(.subheadline)
            .foregroundStyle(Theme.textSoft)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 24)
    }
}

// MARK: - Hilfs-Views

private struct TskTag: View {
    let text: String
    let color: Color
    /// Liegt auf einem Foto → `mediaTag` statt farbigem Tag.
    var onImage = false

    var body: some View {
        if onImage {
            Text(text).font(.caption2.weight(.semibold)).mediaTag()
        } else {
            Text(text).font(.caption2.weight(.semibold)).tokenTag(color)
        }
    }
}

/// Aktive Aufgabe: Kreis zum Abhaken, Titel, Fälligkeit · Liste, Unterstatus oder gelber Punkt bei Wichtig.
private struct TskRow: View {
    let task: TaskItem
    let showDate: Bool
    let index: Int
    let count: Int
    let onComplete: () -> Void
    let onOpen: () -> Void

    /// Verknüpfter Kontakt mit Bild → Bild als Hintergrund, Schrift `onMedia` (in beiden Modi gleich).
    private var onImage: Bool { task.contact?.cardImageData != nil }

    private var isOverdue: Bool {
        guard let due = task.dueAt else { return false }
        return due < tskDE.startOfDay(for: .now)
    }

    private var meta: String {
        var parts: [String] = []
        if let due = task.dueAt {
            let hasTime = due != tskDE.startOfDay(for: due)
            if isOverdue {
                parts.append("überfällig · " + tskDayLabel(due))
            } else if showDate {
                parts.append(tskDayLabel(due) + (hasTime ? ", \(due.timeText)" : ""))
            } else if hasTime {
                parts.append(due < Date.now ? "seit \(due.timeText)" : "bis \(due.timeText)")
            }
        }
        if !task.listName.isEmpty { parts.append(task.listName) }
        return parts.joined(separator: " · ")
    }

    var body: some View {
        HStack(spacing: 14) {
            Button(action: onComplete) {
                Image(systemName: "circle")
                    .font(.title2)
                    .foregroundStyle(onImage ? Theme.onMedia : Theme.textSoft)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Als erledigt markieren")

            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(task.title)
                        .font(.body.weight(.semibold))
                        .foregroundStyle(onImage ? Theme.onMedia : Theme.text)
                        .lineLimit(2)
                    if !meta.isEmpty {
                        Text(meta)
                            .font(.subheadline)
                            .foregroundStyle(onImage ? Theme.onMedia.opacity(0.85) : (isOverdue ? Theme.textDanger : Theme.textMuted))
                            .lineLimit(1)
                    }
                }
                Spacer(minLength: 0)
                if let c = task.contact {
                    ContactAvatar(contact: c, size: 28)
                        .overlay(Circle().stroke(Theme.onMedia.opacity(onImage ? 0.7 : 0), lineWidth: 1.5))
                }
                if let sub = task.subStatus {
                    TskTag(text: sub.label, color: tskSubColor(sub), onImage: onImage)
                } else if task.priority == .high {
                    Circle().fill(Theme.iconNote).frame(width: 8, height: 8)
                }
            }
            .contentShape(Rectangle())
            .onTapGesture(perform: onOpen)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 14)
        .frame(maxWidth: .infinity, minHeight: 64, alignment: .leading)
        .background {
            if let data = task.contact?.cardImageData { ContactBackdrop(data: data) } else { Theme.surface }
        }
        .clipShape(tskGroupShape(index, count))
    }
}

/// Entwurf mit Knopf "Planen" (öffnet das Sheet im Planungsmodus).
private struct TskDraftRow: View {
    let task: TaskItem
    let index: Int
    let count: Int
    let onOpen: () -> Void
    let onPlan: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text(task.title)
                    .font(.body.weight(.semibold))
                    .foregroundStyle(Theme.text)
                Text(tskAgo(task.createdAt))
                    .font(.footnote)
                    .foregroundStyle(Theme.textSoft)
            }
            .contentShape(Rectangle())
            .onTapGesture(perform: onOpen)
            Spacer(minLength: 0)
            Button("Planen", action: onPlan)
                .font(.subheadline.weight(.semibold))
                .buttonStyle(.borderedProminent)
                .tint(Theme.tintProminent)
                .controlSize(.small)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 14)
        .frame(maxWidth: .infinity, minHeight: 64, alignment: .leading)
        .background(Theme.surface, in: tskGroupShape(index, count))
    }
}

/// Erledigte Aufgabe: Häkchen macht sie wieder aktiv, Titel durchgestrichen.
private struct TskDoneRow: View {
    let task: TaskItem
    let index: Int
    let count: Int
    let onReopen: () -> Void
    let onOpen: () -> Void

    private var meta: String {
        var parts: [String] = []
        if let done = task.doneAt { parts.append("erledigt " + tskDayLabel(done)) }
        if !task.listName.isEmpty { parts.append(task.listName) }
        return parts.joined(separator: " · ")
    }

    var body: some View {
        HStack(spacing: 14) {
            Button(action: onReopen) {
                Image(systemName: "checkmark.circle.fill")
                    .font(.title2)
                    .foregroundStyle(Theme.textSuccess)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Wieder öffnen")

            VStack(alignment: .leading, spacing: 4) {
                Text(task.title)
                    .font(.body.weight(.semibold))
                    .foregroundStyle(Theme.textSoft)
                    .strikethrough()
                if !meta.isEmpty {
                    Text(meta)
                        .font(.footnote)
                        .foregroundStyle(Theme.textSoft)
                }
            }
            .contentShape(Rectangle())
            .onTapGesture(perform: onOpen)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 14)
        .frame(maxWidth: .infinity, minHeight: 64, alignment: .leading)
        .background(Theme.surface, in: tskGroupShape(index, count))
    }
}

/// Aufgabe bearbeiten oder planen, wie Android. Ohne Datum bleibt sie Entwurf.
/// Änderungen gelten erst mit „Speichern“ bzw. „Planen“.
private struct TskSheet: View {
    let task: TaskItem
    let planning: Bool
    let listNames: [String]

    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss

    @State private var title: String
    @State private var note: String
    @State private var hasDate: Bool
    @State private var due: Date
    @State private var hasTime: Bool
    @State private var priority: Priority
    @State private var listName: String
    @State private var subStatus: TaskSubStatus?
    @State private var focused: Bool
    @State private var confirmDelete = false

    init(task: TaskItem, planning: Bool, listNames: [String]) {
        self.task = task
        self.planning = planning
        self.listNames = listNames
        let existing = task.dueAt
        let startOfToday = tskDE.startOfDay(for: .now)
        _title = State(initialValue: task.title)
        _note = State(initialValue: task.note)
        _hasDate = State(initialValue: existing != nil || planning)
        _due = State(initialValue: existing ?? startOfToday)
        _hasTime = State(initialValue: existing.map { $0 != tskDE.startOfDay(for: $0) } ?? false)
        _priority = State(initialValue: task.priority)
        _listName = State(initialValue: task.listName)
        _subStatus = State(initialValue: task.subStatus)
        _focused = State(initialValue: task.focused)
    }

    private var headline: String {
        planning ? "Aufgabe planen" : "Aufgabe bearbeiten"
    }

    private var suggestions: [String] {
        Array(listNames.filter { $0 != listName }.prefix(6))
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Was ist zu tun?", text: $title)
                }

                Section {
                    Toggle("Fällig", isOn: $hasDate)
                        .disabled(planning)
                    if hasDate {
                        DatePicker("Datum", selection: $due, displayedComponents: .date)
                        Toggle("Uhrzeit", isOn: $hasTime)
                        if hasTime {
                            DatePicker("Uhrzeit", selection: $due, displayedComponents: .hourAndMinute)
                        }
                    }
                } footer: {
                    if !hasDate {
                        Text("Ohne Datum wird die Aufgabe als Entwurf gesammelt – ganz ohne Druck.")
                    }
                }

                Section("Priorität") {
                    Picker("Priorität", selection: $priority) {
                        Text("Normal").tag(Priority.normal)
                        Text("Wichtig").tag(Priority.high)
                    }
                    .pickerStyle(.segmented)
                }

                Section("Liste") {
                    TextField("z. B. Privat, Arbeit …", text: $listName)
                    if !suggestions.isEmpty {
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 8) {
                                ForEach(suggestions, id: \.self) { name in
                                    Button(name) { listName = name }
                                        .buttonStyle(.bordered)
                                        .tint(Theme.textAccent) // Schrift auf 15-%-Fläche ≥ 4,5 : 1
                                        .controlSize(.small)
                                }
                            }
                        }
                    }
                }

                if hasDate && task.status != .done {
                    Section("Stand") {
                        Picker("Stand", selection: $subStatus) {
                            Text("Offen").tag(TaskSubStatus?.none)
                            ForEach([TaskSubStatus.inProgress, .blocked, .postponed], id: \.self) { s in
                                Text(s.label).tag(s as TaskSubStatus?)
                            }
                        }
                    }
                }

                Section {
                    TextField("Notiz", text: $note, axis: .vertical)
                        .lineLimit(2...6)
                    Toggle(isOn: $focused) {
                        Label("Im Fokus", systemImage: "scope")
                    }
                }

                if !planning {
                    Section {
                        Button("Aufgabe löschen", role: .destructive) { confirmDelete = true }
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .background(Theme.bg)
            .tint(Theme.tint)
            .navigationTitle(headline)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Abbrechen") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(planning ? "Planen" : "Speichern") { save() }
                        .disabled(title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
            .confirmationDialog("Aufgabe löschen?", isPresented: $confirmDelete, titleVisibility: .visible) {
                Button("Löschen", role: .destructive) {
                    context.delete(task)
                    dismiss()
                }
            } message: {
                Text("„\(task.title)“ wird endgültig entfernt.")
            }
        }
        .presentationDetents([.large])
    }

    private func save() {
        let t = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.isEmpty else { return }
        let dueValue: Date? = hasDate ? (hasTime ? due : tskDE.startOfDay(for: due)) : nil
        task.title = t
        task.note = note.trimmingCharacters(in: .whitespacesAndNewlines)
        task.dueAt = dueValue
        task.priority = priority
        task.listName = listName.trimmingCharacters(in: .whitespacesAndNewlines)
        if task.status != .done {
            task.status = dueValue == nil ? .draft : .active
        }
        task.subStatus = task.status == .active ? subStatus : nil
        task.focused = focused
        dismiss()
    }
}

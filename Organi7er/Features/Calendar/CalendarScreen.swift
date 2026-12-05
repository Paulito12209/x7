import SwiftUI
import SwiftData
import UIKit

/// Montag als erster Wochentag, deutsches Datumsformat.
private var calDE: Calendar {
    var c = Calendar(identifier: .gregorian)
    c.locale = Locale(identifier: "de_DE")
    c.firstWeekday = 2
    return c
}

/// Gruppenform: äußere Ecken 16, innen 4.
private func calGroupShape(_ index: Int, _ count: Int) -> UnevenRoundedRectangle {
    let top: CGFloat = index == 0 ? 16 : 4
    let bottom: CGFloat = index == count - 1 ? 16 : 4
    return UnevenRoundedRectangle(topLeadingRadius: top, bottomLeadingRadius: bottom,
                                  bottomTrailingRadius: bottom, topTrailingRadius: top, style: .continuous)
}

private func calSubColor(_ s: EventSubStatus) -> Color {
    switch s {
    case .tentative: Theme.textNote
    case .postponed: Theme.textSoft
    case .cancelled: Theme.textDanger
    }
}

/// Standard-Kalender, falls noch keine angelegt sind (wie Android).
let calDefaultNames = ["Arbeit", "Privat", "Gesundheit"]

/// Entwurf-Planung: morgen 09:00.
private func calTomorrowNine() -> Date {
    let tomorrow = calDE.date(byAdding: .day, value: 1, to: calDE.startOfDay(for: .now)) ?? .now
    return calDE.date(bySettingHour: 9, minute: 0, second: 0, of: tomorrow) ?? tomorrow
}

/// „vor 2 Stunden“ auf Deutsch.
private func calAgo(_ d: Date) -> String {
    d.formatted(.relative(presentation: .named, unitsStyle: .wide).locale(Locale(identifier: "de_DE")))
}

/// Termine: Kopfzeile, Wochenleiste, Farblegende, Tagesliste; Filter (Entwürfe · Aktiv · Erledigt) im Tab-Container hinter dem Composer (AppRoot).
/// Monat und Datum zeigt der Edge-Picker rechts, „Heute“ die Pille über dem Composer.
struct CalendarScreen: View {
    var openSearch: () -> Void = {}
    var openSettings: () -> Void = {}

    @Query private var events: [Event]
    @Query private var calendarEntities: [CalendarEntity]
    @Environment(StatusFilterStore.self) private var filters
    /// Filter kommt aus dem Tab-Container hinter dem Composer (AppRoot).
    private var filter: StatusFilter { filters.events }
    @State private var selectedDay: Date = Calendar.current.startOfDay(for: .now)
    @Environment(DayNav.self) private var dayNav
    @State private var editing: Event?
    @State private var editPlanning = false

    /// Kalendernamen für Legende und Auswahl im Sheet.
    private var calendarNames: [String] {
        let names = Set(calendarEntities.map(\.name) + events.map(\.calendarName))
        return names.isEmpty ? calDefaultNames : names.sorted()
    }

    var body: some View {
        TitledScrollScreen(title: "Termine", openSearch: openSearch, openSettings: openSettings, titleTrailing: {
            // Kurzes Datum des gewählten Tags („5. Dez.“), nur in der Ansicht „Aktiv“ (dort wählt man den Tag).
            if filter == .active {
                Text(selectedDay.formatted(.dateTime.day().month(.abbreviated).locale(Locale(identifier: "de_DE"))))
                    .font(.system(size: 17, weight: .medium))
                    .foregroundStyle(Theme.textMuted)
                    .contentTransition(.numericText())
                    .animation(.snappy, value: selectedDay)
                    .accessibilityLabel(selectedDay.formatted(.dateTime.weekday(.wide).day().month(.wide).locale(Locale(identifier: "de_DE"))))
            }
        }) {
            VStack(alignment: .leading, spacing: 14) {
                switch filter {
                case .draft:
                    draftList
                case .active:
                    weekStrip.stickyBelowHeader() // Wochenleiste bleibt unter der Kopfzeile stehen
                    legend
                    dayList
                case .done:
                    doneList
                }
            }
            .padding(.horizontal, Theme.margin)
            .padding(.top, 14)
            .padding(.bottom, 16 + 60) // Platz für den Tab-Container hinter dem Composer
        }
        // Datumsleiste unten (neues Layout)
        .onChange(of: selectedDay, initial: true) { _, d in dayNav.day = d }
        .onChange(of: dayNav.stepTick) { _, _ in
            withAnimation(.snappy) { selectedDay = calDE.date(byAdding: .day, value: dayNav.stepValue, to: selectedDay) ?? selectedDay }
        }
        .onChange(of: dayNav.todayTick) { _, _ in withAnimation(.snappy) { selectedDay = calDE.startOfDay(for: .now) } }
        .sheet(item: $editing) { e in
            CalEventSheet(event: e, planning: editPlanning, calendarNames: calendarNames).appAppearance()
        }
    }

    // MARK: Aktionen und Farben

    private func open(_ e: Event, planning: Bool = false) {
        e.openedAt = .now
        editPlanning = planning
        editing = e
    }

    /// Kalenderfarbe aus SwiftData (Hex), sonst Standardfarbe.
    private func color(_ name: String) -> Color {
        if let hex = calendarEntities.first(where: { $0.name == name })?.colorHex {
            return Theme.userColor(hex: hex)
        }
        return Theme.calendarColor(name)
    }

    /// Tag liegt im Termin (auch mehrtägig).
    private func occurs(_ e: Event, on day: Date) -> Bool { e.occurs(on: day, calDE) }

    // MARK: Titel und Legende

    /// Farblegende der Kalender (wie Android).
    private var legend: some View {
        HStack(spacing: 14) {
            ForEach(calendarNames, id: \.self) { name in
                HStack(spacing: 6) {
                    Circle().fill(color(name)).frame(width: 8, height: 8)
                    Text(name).font(.caption).foregroundStyle(Theme.textMuted)
                }
            }
            Spacer(minLength: 0)
        }
    }

    // MARK: Wochenleiste

    private var weekDays: [Date] {
        let start = calDE.dateInterval(of: .weekOfYear, for: selectedDay)?.start ?? selectedDay
        return (0..<7).compactMap { calDE.date(byAdding: .day, value: $0, to: start) }
    }

    private var weekStrip: some View {
        HStack(spacing: 0) {
            ForEach(weekDays, id: \.self) { day in
                Button { selectedDay = day } label: {
                    CalDayCell(day: day, selected: calDE.isDate(day, inSameDayAs: selectedDay),
                               dots: dotColors(on: day), calendar: calDE)
                }
                .buttonStyle(.plain)
            }
        }
        .contentShape(Rectangle())
        .gesture(
            DragGesture(minimumDistance: 24).onEnded { value in
                let shift = value.translation.width < -40 ? 7 : (value.translation.width > 40 ? -7 : 0)
                guard shift != 0, let day = calDE.date(byAdding: .day, value: shift, to: selectedDay) else { return }
                withAnimation(.snappy) { selectedDay = day }
            }
        )
    }

    /// Kalenderfarben der aktiven Termine an einem Tag (max. 3 Punkte, ohne abgesagte).
    private func dotColors(on day: Date) -> [Color] {
        var names: [String] = []
        for e in events where e.status == .active && e.subStatus != .cancelled && occurs(e, on: day) {
            if !names.contains(e.calendarName) { names.append(e.calendarName) }
        }
        return names.prefix(3).map { color($0) }
    }

    // MARK: Listen

    private var dayEvents: [Event] {
        events
            .filter { $0.status == .active && occurs($0, on: selectedDay) }
            .sorted { a, b in
                (a.allDay ? 0 : 1, a.start ?? .distantPast) < (b.allDay ? 0 : 1, b.start ?? .distantPast)
            }
    }

    /// Tagesliste mit gelber "Jetzt"-Linie; aktualisiert sich jede Minute.
    private var dayList: some View {
        TimelineView(.periodic(from: .now, by: 60)) { tl in
            let now = tl.date
            let items = dayEvents
            let isToday = calDE.isDateInToday(selectedDay)
            let nowIndex = items.firstIndex { !$0.allDay && ($0.start ?? .distantPast) > now } ?? items.count
            VStack(spacing: 10) {
                if items.isEmpty {
                    emptyState("Keine Termine an diesem Tag.")
                }
                ForEach(Array(items.enumerated()), id: \.element.persistentModelID) { i, e in
                    if isToday && !items.isEmpty && i == nowIndex { CalNowLine(date: now) }
                    CalEventRow(event: e, color: color(e.calendarName),
                                leadTop: e.allDay ? "ganzt." : (e.start?.timeText ?? ""),
                                onOpen: { open(e) })
                }
                if isToday && !items.isEmpty && nowIndex == items.count { CalNowLine(date: now) }
            }
        }
    }

    private var draftList: some View {
        let items = events.filter { $0.status == .draft }.sorted { $0.createdAt > $1.createdAt }
        return VStack(alignment: .leading, spacing: 10) {
            Text("Termin-Ideen ohne feste Zeit. Mit „Planen“ bekommen sie Datum und Uhrzeit und werden aktiv.")
                .font(.footnote)
                .foregroundStyle(Theme.textSoft)
            if items.isEmpty { emptyState("Keine Entwürfe. Lege einen Termin mit „Noch ohne feste Zeit“ an.") }
            VStack(spacing: 2) {
                ForEach(Array(items.enumerated()), id: \.element.persistentModelID) { i, e in
                    CalDraftRow(event: e, index: i, count: items.count,
                                onOpen: { open(e) },
                                onPlan: { open(e, planning: true) })
                }
            }
        }
    }

    private var doneList: some View {
        let items = Array(events.filter { $0.status == .done }
            .sorted { ($0.start ?? .distantPast) > ($1.start ?? .distantPast) }
            .prefix(60))
        let de = Locale(identifier: "de_DE")
        return VStack(spacing: 10) {
            if items.isEmpty { emptyState("Noch keine erledigten Termine.") }
            ForEach(items, id: \.persistentModelID) { e in
                CalEventRow(event: e, color: color(e.calendarName),
                            leadTop: e.start?.formatted(.dateTime.weekday(.abbreviated).locale(de)) ?? "",
                            leadBottom: e.start?.formatted(.dateTime.day().month(.twoDigits).locale(de)),
                            onOpen: { open(e) })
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

/// Eine Tageszelle der Wochenleiste: Wochentag, Tageszahl im Kreis, Punkte in Kalenderfarbe.
private struct CalDayCell: View {
    let day: Date
    let selected: Bool
    let dots: [Color]
    let calendar: Calendar

    var body: some View {
        let isToday = calendar.isDateInToday(day)
        VStack(spacing: 6) {
            Text(day.formatted(.dateTime.weekday(.abbreviated).locale(Locale(identifier: "de_DE"))))
                .font(.caption2)
                .foregroundStyle(Theme.textSoft)
            ZStack {
                if selected { Circle().fill(Theme.fillAccent) }
                if isToday && !selected { Circle().strokeBorder(Theme.textAccent, lineWidth: 2) }
                Text("\(calendar.component(.day, from: day))")
                    .font(.body.weight(.semibold))
                    .foregroundStyle(selected ? Theme.onFillAccent : Theme.text)
            }
            .frame(width: 40, height: 40)
            HStack(spacing: 3) {
                ForEach(Array(dots.enumerated()), id: \.offset) { _, c in
                    Circle().fill(c).frame(width: 5, height: 5)
                }
            }
            .frame(height: 5)
        }
        .frame(maxWidth: .infinity)
        .contentShape(Rectangle())
    }
}

/// Gelbe "Jetzt"-Linie mit Uhrzeit.
private struct CalNowLine: View {
    let date: Date

    var body: some View {
        HStack(spacing: 8) {
            Text(date.timeText)
                .font(.caption.bold())
                .foregroundStyle(Theme.textNote)
                .frame(width: 44, alignment: .trailing)
            Circle().fill(Theme.iconNote).frame(width: 8, height: 8)
            Rectangle().fill(Theme.iconNote).frame(height: 1.5)
        }
        .padding(.vertical, 4)
    }
}

private struct CalTag: View {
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

/// Termin-Karte wie Android: Uhrzeit links, farbiger Balken, Titel, Zeitspanne · Ort, Status.
/// Abgesagte Termine sind abgedimmt. Tippen öffnet das Bearbeiten-Sheet.
private struct CalEventRow: View {
    let event: Event
    let color: Color
    var leadTop: String
    var leadBottom: String? = nil
    let onOpen: () -> Void

    private var isDone: Bool { event.status == .done }
    private var isCancelled: Bool { event.subStatus == .cancelled }
    /// Karte liegt auf dem (abgedunkelten) Kontaktbild → Schrift `onMedia`, in beiden Modi gleich.
    private var onImage: Bool { event.previewImage != nil }

    private var rangeText: String {
        guard let s = event.start else { return "" }
        if event.isMultiDay, let last = event.lastDay(calDE) {
            // Mehrtägig: „5.–8. Dez.“ bzw. „5. Dez., 18:00 – 7. Dez., 10:00“
            let day = Date.FormatStyle.dateTime.day().month(.abbreviated).locale(Locale(identifier: "de_DE"))
            if event.allDay { return "\(s.formatted(day)) – \(last.formatted(day))" }
            return "\(s.formatted(day)), \(s.timeText) – \((event.end ?? last).formatted(day)), \((event.end ?? last).timeText)"
        }
        if event.allDay { return "ganztägig" }
        if let e = event.end { return "\(s.timeText)–\(e.timeText)" }
        return s.timeText
    }

    private var meta: String {
        [rangeText, event.location].filter { !$0.isEmpty }.joined(separator: " · ")
    }

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            VStack(alignment: .trailing, spacing: 2) {
                Text(leadTop)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Theme.textSoft)
                if let bottom = leadBottom {
                    Text(bottom)
                        .font(.caption2)
                        .foregroundStyle(Theme.textSoft)
                }
            }
            .frame(width: 44, alignment: .trailing)
            .padding(.top, 14)

            HStack(spacing: 12) {
                RoundedRectangle(cornerRadius: 2)
                    .fill(color)
                    .frame(width: 4)
                    .opacity(isCancelled ? 0.4 : 1)
                VStack(alignment: .leading, spacing: 4) {
                    Text(event.title)
                        .font(.body.weight(.semibold))
                        .foregroundStyle(onImage ? Theme.onMedia.opacity(isDone || isCancelled ? 0.7 : 1) : (isDone || isCancelled ? Theme.textSoft : Theme.text))
                        .strikethrough(isDone)
                        .lineLimit(2)
                    HStack(spacing: 6) {
                        if !meta.isEmpty {
                            Text(meta)
                                .font(.subheadline)
                                .foregroundStyle(onImage ? Theme.onMedia.opacity(0.85) : Theme.textMuted)
                                .lineLimit(1)
                        }
                        if let sub = event.subStatus {
                            CalTag(text: sub.label, color: calSubColor(sub), onImage: onImage)
                        }
                        if event.isBirthday {
                            CalTag(text: "Geburtstag", color: Theme.textNote, onImage: onImage)
                        }
                    }
                }
                Spacer(minLength: 0)
            }
            .mediaTextShadow(onImage) // Schrift auf dem Kontaktbild lesbar, egal wie hell das Foto ist
            .padding(.horizontal, 16)
            .padding(.vertical, 14)
            .frame(maxWidth: .infinity, minHeight: onImage ? 96 : 64, alignment: .leading)
            .overlay(alignment: .topTrailing) {
                if let c = event.contact {
                    ContactAvatar(contact: c, size: 26)
                        .overlay(Circle().stroke(Theme.onMedia.opacity(0.7), lineWidth: 1.5))
                        .padding(10)
                }
            }
            .background {
                // Eigenes Bild oder Kontaktbild als Kartenhintergrund, sonst normale Fläche.
                if let data = event.previewImage {
                    ContactBackdrop(data: data)
                } else {
                    Theme.surface
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            .contentShape(Rectangle())
            .onTapGesture(perform: onOpen)
        }
        // Abgesagt: Titel in textSoft (s. o.), Balken blass. Kein Abdimmen der ganzen Zeile, sonst fällt der Kontrast unter 4,5 : 1.
    }
}

/// Entwurf mit Knopf "Planen" (öffnet das Sheet im Planungsmodus).
private struct CalDraftRow: View {
    let event: Event
    let index: Int
    let count: Int
    let onOpen: () -> Void
    let onPlan: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text(event.title)
                    .font(.body.weight(.semibold))
                    .foregroundStyle(Theme.text)
                Text(event.note.isEmpty ? "\(calAgo(event.createdAt)) notiert" : event.note)
                    .font(.footnote)
                    .foregroundStyle(Theme.textSoft)
                    .lineLimit(1)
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
        .background(Theme.surface, in: calGroupShape(index, count))
    }
}

/// Termin bearbeiten oder planen (Entwurf -> aktiv), wie Android.
/// Änderungen werden erst mit „Speichern“ bzw. „Planen“ übernommen. Abbrechen verwirft sie.
struct CalEventSheet: View {
    let event: Event
    let planning: Bool
    let calendarNames: [String]

    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss

    private let originalStart: Date?
    private let wasActive: Bool

    @State private var title: String
    @State private var draft: Bool
    @State private var start: Date
    @State private var end: Date
    @State private var allDay: Bool
    @State private var location: String
    @State private var link: String
    @State private var calendarName: String
    @State private var subStatus: EventSubStatus?
    @State private var note: String
    @State private var focused: Bool
    @State private var contact: Contact?
    @State private var confirmDelete = false
    /// Beginn wird gerade vom Ganztägig-Schalter gesetzt: Ende nicht zusätzlich mitschieben.
    @State private var skipShift = false

    init(event: Event, planning: Bool, calendarNames: [String]) {
        self.event = event
        self.planning = planning
        self.calendarNames = calendarNames
        self.originalStart = event.start
        self.wasActive = event.status == .active
        let s = event.start ?? (planning ? calTomorrowNine() : Date.now.addingTimeInterval(3600))
        _title = State(initialValue: event.title)
        _draft = State(initialValue: event.status == .draft && !planning)
        _start = State(initialValue: s)
        _end = State(initialValue: event.end ?? (event.allDay ? s : s.addingTimeInterval(3600)))
        _allDay = State(initialValue: event.allDay)
        _location = State(initialValue: event.location)
        _link = State(initialValue: event.link)
        _calendarName = State(initialValue: event.calendarName)
        _subStatus = State(initialValue: event.subStatus)
        _note = State(initialValue: event.note)
        _focused = State(initialValue: event.focused)
        _contact = State(initialValue: event.contact)
    }

    private var headline: String {
        planning ? "Termin planen" : "Termin bearbeiten"
    }

    /// Anzahl Kalendertage, über die der Termin geht (1 = eintägig).
    private var spanDays: Int {
        let first = calDE.startOfDay(for: start)
        let last = calDE.startOfDay(for: allDay ? end : max(start, end.addingTimeInterval(-1)))
        return (calDE.dateComponents([.day], from: first, to: last).day ?? 0) + 1
    }

    private var calendarOptions: [String] {
        calendarNames.contains(calendarName) ? calendarNames : [calendarName] + calendarNames
    }

    var body: some View {
        NavigationStack {
            Form {
                // Cover: Hintergrundbild des verknüpften Kontakts, sonst eigenes Terminbild.
                if EntryCover.isVisible(contact: contact, fallbackImage: event.imageData) {
                    Section {
                        EntryCover(contact: contact, fallbackImage: event.imageData)
                            .listRowInsets(EdgeInsets())
                            .listRowBackground(Color.clear)
                    }
                }

                Section {
                    TextField(themed: "Was steht an?", text: $title)
                    if !planning {
                        Toggle("Datum steht noch nicht fest", isOn: $draft)
                    }
                } footer: {
                    if draft {
                        Text("Der Termin wird als Entwurf gesammelt und erscheint erst im Kalender, wenn du ein Datum festlegst.")
                    }
                }

                if !draft {
                    Section {
                        Toggle("Ganztägig", isOn: $allDay)
                        DatePicker(allDay ? "Von" : "Beginn", selection: $start,
                                   displayedComponents: allDay ? DatePickerComponents.date : [.date, .hourAndMinute])
                        // Ende mit Datum: Termine können über mehrere Tage gehen.
                        DatePicker(allDay ? "Bis" : "Ende", selection: $end, in: (allDay ? calDE.startOfDay(for: start) : start)...,
                                   displayedComponents: allDay ? DatePickerComponents.date : [.date, .hourAndMinute])
                    } footer: {
                        if spanDays > 1 { Text("Geht über \(spanDays) Tage.") }
                    }
                    .onChange(of: start) { old, new in
                        if skipShift { skipShift = false; return }
                        // Verlegen: Dauer beibehalten, bestehender aktiver Termin wird „Verschoben“ (wie Android).
                        let length = max(end.timeIntervalSince(old), allDay ? 0 : 3600)
                        end = new.addingTimeInterval(length)
                        if wasActive, subStatus == nil, let original = originalStart, new != original {
                            subStatus = .postponed
                        }
                    }
                    .onChange(of: allDay) { _, isAllDay in
                        if isAllDay {
                            // Ganztägig: Ende auf denselben bzw. letzten Tag, keine Uhrzeiten.
                            let first = calDE.startOfDay(for: start)
                            if first != start { skipShift = true; start = first }
                            end = max(first, calDE.startOfDay(for: end))
                        } else {
                            // Ganztägig aus: nicht 0:00–1:00, sondern 9:00 am ersten Tag, Ende 1 h später
                            // (mehrtägig: am letzten Tag um 10:00).
                            let firstDay = calDE.startOfDay(for: start)
                            let lastDay = max(firstDay, calDE.startOfDay(for: end))
                            let newStart = calDE.date(bySettingHour: 9, minute: 0, second: 0, of: firstDay) ?? start
                            if newStart != start { skipShift = true; start = newStart }
                            end = calDE.date(bySettingHour: 10, minute: 0, second: 0, of: lastDay) ?? newStart.addingTimeInterval(3600)
                        }
                    }
                }

                Section {
                    // Eingeben wie gewohnt; Knopf rechts öffnet den Ort in einer Karten-App bzw. den Link außerhalb.
                    HStack(spacing: 8) {
                        TextField(themed: "Ort", text: $location)
                        if !location.trimmingCharacters(in: .whitespaces).isEmpty {
                            OpenLocationButton(location: location) { CalOpenGlyph(icon: "mappin.and.ellipse") }
                                .buttonStyle(.borderless)
                                .accessibilityLabel("Standort in Karten öffnen")
                        }
                    }
                    HStack(spacing: 8) {
                        TextField(themed: "Link, z. B. Meeting-Link", text: $link)
                            .keyboardType(.URL)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                        if EntryLink.url(link) != nil {
                            OpenLinkButton(link: link) { CalOpenGlyph(icon: "arrow.up.right") }
                                .buttonStyle(.borderless)
                                .accessibilityLabel("Link öffnen")
                        }
                    }
                    Picker("Kalender", selection: $calendarName) {
                        ForEach(calendarOptions, id: \.self) { Text($0).tag($0) }
                    }
                }

                Section("Verknüpft") {
                    ContactLinkRow(contact: $contact)
                }

                if !draft && (wasActive || planning) {
                    Section("Stand") {
                        Picker("Stand", selection: $subStatus) {
                            Text("Fest").tag(EventSubStatus?.none)
                            ForEach([EventSubStatus.tentative, .postponed, .cancelled], id: \.self) { s in
                                Text(s.label).tag(s as EventSubStatus?)
                            }
                        }
                    }
                }

                Section {
                    TextField(themed: "Notiz", text: $note, axis: .vertical)
                        .lineLimit(2...6)
                    Toggle(isOn: $focused) {
                        Label("Im Fokus", systemImage: "scope")
                    }
                }

                if !planning {
                    Section {
                        Button("Termin löschen", role: .destructive) { confirmDelete = true }
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .background(Theme.bg)
            .tint(Theme.tint)
            .navigationTitle(headline)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                SheetCancelItem { dismiss() }
                SheetConfirmItem(label: planning ? "Planen" : "Speichern",
                                 disabled: title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty) { save() }
            }
            .confirmationDialog("Termin löschen?", isPresented: $confirmDelete, titleVisibility: .visible) {
                Button("Löschen", role: .destructive) {
                    context.delete(event)
                    dismiss()
                }
            } message: {
                Text("„\(event.title)“ wird endgültig entfernt.")
            }
        }
        .presentationDetents([.large])
    }

    private func save() {
        let t = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.isEmpty else { return }
        event.title = t
        event.status = draft ? .draft : .active
        event.start = draft ? nil : (allDay ? calDE.startOfDay(for: start) : start)
        if draft {
            event.end = nil
        } else if allDay {
            // Ganztägig: `end` = letzter Tag (nur gesetzt, wenn mehrtägig).
            let first = calDE.startOfDay(for: start), last = calDE.startOfDay(for: end)
            event.end = last > first ? last : nil
        } else {
            event.end = end > start ? end : start.addingTimeInterval(3600)
        }
        event.allDay = allDay && !draft
        event.location = location.trimmingCharacters(in: .whitespacesAndNewlines)
        event.link = link.trimmingCharacters(in: .whitespacesAndNewlines)
        event.calendarName = calendarName
        event.note = note.trimmingCharacters(in: .whitespacesAndNewlines)
        event.subStatus = draft ? nil : subStatus
        event.focused = focused
        event.contact = contact
        dismiss()
    }
}

/// Kleiner runder Öffnen-Knopf am Ende einer Formularzeile (Ort, Link): Fläche `fillAccent`, Icon `onFillAccent`.
private struct CalOpenGlyph: View {
    let icon: String

    var body: some View {
        Image(systemName: icon)
            .font(.system(size: 13, weight: .bold))
            .frame(width: 30, height: 30)
            .tokenFill(.accent, in: Circle())
            .contentShape(Circle())
    }
}

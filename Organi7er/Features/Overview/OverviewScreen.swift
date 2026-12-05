import SwiftUI
import SwiftData
import UIKit
import AudioToolbox

/// Übersicht, Port der Android-Übersicht (feature/overview): Kopf auf dunkler Punktlandschaft mit sieben Tageskarten,
/// KW-Auswahl, „Im Fokus“ und „Zuletzt“. Daten per @Query. Einträge öffnen die bekannten Bearbeiten-Sheets (Termin, Aufgabe, Notiz).
struct OverviewScreen: View {
    var openSearch: () -> Void = {}
    var openSettings: () -> Void = {}

    @Query private var events: [Event]
    @Query private var tasks: [TaskItem]
    @Query private var notes: [Note]
    @Query(sort: \Contact.name) private var contacts: [Contact]
    @Query private var calendarEntities: [CalendarEntity]
    /// Neues Layout (Standard an): Wochenstapel auf `bg` ohne Punktlandschaft, Sortier-Pillen, gruppierte „Zuletzt“-Liste.
    @AppStorage("newLayout") private var newLayout = true
    @Environment(DayNav.self) private var dayNav
    @State private var openContact: Contact?
    /// Geöffnete Einträge: je Typ ein eigenes Sheet, wie in Kalender, Aufgaben und Notizen.
    @State private var openEvent: Event?
    @State private var openTask: TaskItem?
    @State private var openNote: Note?

    /// Gewählter Tag (Beginn des Tages). Die sieben Karten zeigen die Woche (Mo–So) dieses Tages.
    /// Höhe der Statusleiste (obere Safe Area): der Hero-Hintergrund wird um diesen Wert nach oben verlängert.
    @State private var topInset: CGFloat = UIApplication.shared.connectedScenes.compactMap { ($0 as? UIWindowScene)?.keyWindow }.first?.safeAreaInsets.top ?? 0
    @State private var selected: Date = ovCal.startOfDay(for: .now)
    /// Erster der sieben sichtbaren Tage. Beim KW-Tipp der Montag, beim Wischen über die Karten tageweise verschoben.
    @State private var windowStart: Date = ovMonday(of: .now)
    /// Filter „Im Fokus“: nil = Alle.
    @State private var focusKind: EntryType?
    /// „Zuletzt“: true = zuletzt erstellt (Standard), false = zuletzt geöffnet.
    @State private var feedCreated = true
    /// Unterkante der KW-Pille im Kopf (Koordinaten des Kopfes = ab Oberkante Safe Area). Startwert ≈ 76 + 43 + 16 + 36.
    @State private var kwBottom: CGFloat = 171
    /// Eintrag, dessen Löschen gerade bestätigt werden soll (Menü der „Als Nächstes“-Karte).
    @State private var pendingDelete: OvRef?
    @Environment(\.modelContext) private var context

    var body: some View {
        let now = Date.now
        let today = ovCal.startOfDay(for: now)
        let days = ovDays(now: now, today: today)
        let weeks = ovWeeks(today: today)
        let all = events.map { ovEvent($0, today: today) }
            + tasks.map { ovTask($0, today: today) }
            + notes.map { ovNote($0) }
        let focus = all.filter { $0.focused && (focusKind == nil || $0.type == focusKind) }.sorted { $0.recent > $1.recent }
        let opened = all.filter { $0.openedAt != nil }
            .sorted { ($0.openedAt ?? .distantPast) > ($1.openedAt ?? .distantPast) }
            .prefix(8)
            .map { e -> OvEntry in
                var c = e
                c.when = ovAgo(e.openedAt ?? now, now: now)
                return c
            }
        let created = all.sorted { $0.createdAt > $1.createdAt }
            .prefix(8)
            .map { e -> OvEntry in
                var c = e
                c.when = ovAgo(e.createdAt, now: now)
                return c
            }

        ZStack {
            Theme.bg.ignoresSafeArea()
            ScrollView {
                VStack(spacing: 0) {
                    hero(days: days, weeks: weeks)
                    // Neues Layout: optisch 32 pt zwischen Abschnitten (Unterkante Inhalt → Versalhöhe der nächsten
                    // Überschrift). Die 22-pt-Überschrift hat über der Versalhöhe ≈ 6 pt Luft im Rahmen, daher 26.
                    VStack(alignment: .leading, spacing: newLayout ? 32 - OvSectionTitle.capInset : 34) {
                        if !focus.isEmpty || focusKind != nil || all.contains(where: \.focused) {
                            focusSection(focus)
                        }
                        if !created.isEmpty || !opened.isEmpty {
                            feedSection(opened: opened, created: created)
                        }
                        if !contacts.isEmpty {
                            contactsSection(now: now)
                        }
                        customizeButton
                    }
                    .padding(.horizontal, Theme.margin)
                    .padding(.top, newLayout ? 32 - OvSectionTitle.capInset : 30) // optisch 32 pt Kopf → „Im Fokus“
                    .padding(.bottom, 120)
                }
            }
            .scrollIndicators(.hidden)
            // Der Hero-Hintergrund läuft bis zum oberen Geräterand (unter die Statusleiste), die ScrollView darf ihn nicht abschneiden.
            .scrollClipDisabled()
            .pullToSearch(pinsHeader: true)
            .scrollsToTopOnReselect()
        }
        .onGeometryChange(for: CGFloat.self) { $0.safeAreaInsets.top } action: { if $0 > 0 { topInset = $0 } }
        // Datumsleiste unten (neues Layout): gewählten Tag melden, Pfeile und „heute“ umsetzen.
        .onChange(of: selected, initial: true) { _, d in dayNav.day = d }
        .onChange(of: dayNav.stepTick) { _, _ in stepDay(dayNav.stepValue) }
        .onChange(of: dayNav.todayTick) { _, _ in
            let t = ovCal.startOfDay(for: .now)
            withAnimation(.snappy) { selected = t; windowStart = ovMonday(of: t) }
        }
        .sheet(item: $openContact) { CtContactDetail(contact: $0).appAppearance() }
        .sheet(item: $openEvent) { e in
            CalEventSheet(event: e, planning: false, calendarNames: calendarNames).appAppearance()
        }
        .sheet(item: $openTask) { t in
            TskSheet(task: t, planning: false, listNames: listNames).appAppearance()
        }
        .sheet(item: $openNote) { n in NtNoteDetail(note: n).appAppearance() }
        .confirmationDialog(pendingDelete?.deleteTitle ?? "", isPresented: Binding(
            get: { pendingDelete != nil }, set: { if !$0 { pendingDelete = nil } }
        ), titleVisibility: .visible, presenting: pendingDelete) { ref in
            Button("Löschen", role: .destructive) { withAnimation(.snappy) { delete(ref) } }
        }
    }

    // MARK: Aktionen der „Als Nächstes“-Karte

    private func heroAction(_ action: OvHeroAction, _ ref: OvRef) {
        switch (action, ref) {
        case (.edit, _): open(ref)
        case (.done, .task(let t)):
            withAnimation(.snappy) { t.status = .done; t.doneAt = .now }
        case (.tomorrow, .task(let t)):
            // Auf den Tag nach dem gewählten Tag, Uhrzeit bleibt.
            let due = t.dueAt ?? selected
            let time = due.timeIntervalSince(ovCal.startOfDay(for: due))
            if let next = ovCal.date(byAdding: .day, value: 1, to: selected) {
                withAnimation(.snappy) { t.dueAt = next.addingTimeInterval(time) }
            }
        case (.delete, _): pendingDelete = ref
        default: break
        }
    }

    private func delete(_ ref: OvRef) {
        switch ref {
        case .event(let e): context.delete(e)
        case .task(let t): context.delete(t)
        case .note(let n): context.delete(n)
        }
    }

    /// Pfeile der Datumsleiste: Tag weiter, das Fenster rückt nur mit, wenn der Tag hinausfällt.
    private func stepDay(_ n: Int) {
        guard let d = ovCal.date(byAdding: .day, value: n, to: selected) else { return }
        withAnimation(.snappy) {
            selected = d
            if newLayout {
                windowStart = ovMonday(of: d) // Wochentag-Reihe zeigt immer Mo–So der gewählten Woche
            } else if d < windowStart {
                windowStart = d
            } else if d > (ovCal.date(byAdding: .day, value: 6, to: windowStart) ?? windowStart) {
                windowStart = ovCal.date(byAdding: .day, value: -6, to: d) ?? d
            }
        }
    }

    // MARK: Öffnen

    /// Kalendernamen wie im Kalender (gleiche Quelle, gleiche Vorgabe).
    private var calendarNames: [String] {
        let names = Set(calendarEntities.map(\.name) + events.map(\.calendarName))
        return names.isEmpty ? calDefaultNames : names.sorted()
    }

    /// Listennamen wie im Aufgaben-Reiter.
    private var listNames: [String] {
        Array(Set(tasks.map(\.listName).filter { !$0.isEmpty })).sorted()
    }

    /// Öffnet einen Eintrag im Bearbeiten-Sheet und merkt sich „geöffnet“ für die Zeile „Zuletzt“.
    private func open(_ ref: OvRef) {
        switch ref {
        case .event(let e): e.openedAt = .now; openEvent = e
        case .task(let t): t.openedAt = .now; openTask = t
        case .note(let n): n.openedAt = .now; openNote = n
        }
    }

    // MARK: Kopf

    /// Neues Layout: feste Höhe des Kopfes für alle Geräte (Wert vom iPhone SE, siehe `HeroLayout`).
    private var heroMinHeight: CGFloat { HeroLayout.height }

    private func hero(days: [OvDay], weeks: [OvWeek]) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            if newLayout {
                newHeroContent(days: days, weeks: weeks)
            } else {
                legacyHeroContent(days: days, weeks: weeks)
            }
        }
        .frame(maxWidth: .infinity, minHeight: newLayout ? heroMinHeight : nil, alignment: .leading)
        .coordinateSpace(.named(Self.heroSpace))
        .background(alignment: .top) {
            // Neues Layout: bis zum oberen Geräterand verlängert (Statusleiste liegt auf dem Hero). `ignoresSafeArea` greift
            // im ScrollView-Inhalt nicht, deshalb um die gemessene Höhe der Statusleiste nach oben vergrößert.
            OvHeroBackdrop(silver: newLayout).equatable()
                .clipShape(UnevenRoundedRectangle(topLeadingRadius: 0, bottomLeadingRadius: 36, bottomTrailingRadius: 36, topTrailingRadius: 0))
                .padding(.top, newLayout ? -topInset : 0)
                .ignoresSafeArea(edges: .top)
        }
    }

    /// Neues Layout: Titelzeile „Übersicht“ mit Zählern (20 pt, nur Kategorien mit Einträgen), darunter der nächste Eintrag
    /// des Tages mit Link- und Öffnen-Knopf, 24 pt über der KW-Leiste. Die sieben Tageskarten (`OvTileStack`) werden hier nicht
    /// mehr gezeigt. Tag wählen: Wischen auf dem Eintrag, Pfeile und Datum in der Datumsleiste unten, Tipp auf eine KW.
    @ViewBuilder private func newHeroContent(days: [OvDay], weeks: [OvWeek]) -> some View {
        let day = days.first(where: \.isSelected) ?? days.first
        // 8 + 40 + 4 + 24: gleiche Oberkante wie die Überschrift im `ScreenHeader` (Platz für den festen Kopf).
        HStack(alignment: .center, spacing: 12) {
            Text("Übersicht")
                .font(.system(size: 36, weight: .semibold)).tracking(-1.26)
                .foregroundStyle(Theme.onHeroSilver)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .accessibilityAddTraits(.isHeader)
            Spacer(minLength: 0)
            if let day { OvHeroCounters(events: day.events, tasks: day.tasks, notes: day.notes) }
        }
        .padding(.horizontal, Theme.margin)
        .padding(.top, 76) // 28 pt von der Unterkante der Kopfzeile (48 pt unter der Safe Area) bis Oberkante der Titelzeile (Container mit Zählern); 8 + 40 + 4 + 24, gleich wie `ScreenHeader`
        // KW-Zeile als Pille (36 pt hoch), 16 pt unter der Überschrift, über die ganze Breite.
        OvWeekPicker(
            weeks: weeks,
            windowStart: windowStart,
            capsule: true,
            onHero: true,
            onSelect: { start in
                let offset = ovWeekdayIndex(selected)
                withAnimation(.snappy) {
                    windowStart = start
                    selected = ovCal.date(byAdding: .day, value: offset, to: start) ?? start
                }
            }
        )
        .padding(.top, 16) // 16 pt Überschrift → KW-Pille; volle Breite, Pille immer mittig
        .onGeometryChange(for: CGFloat.self) { $0.frame(in: .named(Self.heroSpace)).maxY } action: { kwBottom = $0 }
        // „Als Nächstes“ als Liquid-Glass-Karte: 16 pt unter der KW-Pille, senkrecht mittig zum Edge-Picker, rechts 8 pt
        // vor dem Edge-Picker, links gleich weit vom Rand. Wischen wechselt den Tag.
        if let day {
            let top = kwBottom + HeroLayout.cardTopGap
            OvHeroCard(day: day, onOpen: { open($0) }, onAction: { heroAction($0, $1) }, onStep: { stepDay($0) })
                .frame(height: max(HeroLayout.cardMinHeight, 2 * (DayEdgePicker.mid - top)))
                .padding(.horizontal, HeroLayout.cardInset)
                .padding(.top, HeroLayout.cardTopGap)
                .simultaneousGesture(
                    DragGesture(minimumDistance: 18).onEnded { v in
                        let dx = v.translation.width
                        if abs(dx) > 40 && abs(dx) > abs(v.translation.height) { stepDay(dx < 0 ? 1 : -1) }
                    }
                )
        }
        Spacer(minLength: 0) // Der Kopf wächst über die Mindesthöhe (siehe `heroMinHeight`), die Wochentage bleiben unten.
        OvWeekdayRow(days: days) { d in
            withAnimation(.snappy) { selected = d }
        }
        .padding(.horizontal, 24) // 24 pt Rand links von Montag und rechts von Sonntag, dazwischen gleiche Abstände
        .padding(.top, 16) // 16 pt Eintrag → Wochentage
        .padding(.bottom, 24) // 24 pt Wochentage → Unterkante des Kopfes
    }

    private static let heroSpace = "ovHero"

    /// Altes Layout, unverändert: Titel „Übersicht“ mit Jahr, sieben Tageskarten, KW-Leiste.
    @ViewBuilder private func legacyHeroContent(days: [OvDay], weeks: [OvWeek]) -> some View {
        ScreenHeader(title: "Übersicht", openSearch: openSearch, openSettings: openSettings, titleTrailing: { yearMenu })
        OvTileStack(
            days: days,
            onSelect: { day in withAnimation(.snappy) { selected = day } },
            onStep: { n in
                withAnimation(.snappy) {
                    let start = ovCal.date(byAdding: .day, value: n, to: windowStart) ?? windowStart
                    let end = ovCal.date(byAdding: .day, value: 6, to: start) ?? start
                    windowStart = start
                    // Die große Karte bleibt ihr Tag, bis er aus dem Fenster fällt; dann der Randtag.
                    if selected < start { selected = start } else if selected > end { selected = end }
                }
            },
            onOpen: { open($0) }
        )
        .padding(.horizontal, 8)
        .padding(.top, 16)
        OvWeekPicker(
            weeks: weeks,
            windowStart: windowStart,
            onSelect: { start in
                let offset = ovWeekdayIndex(selected)
                withAnimation(.snappy) {
                    windowStart = start
                    selected = ovCal.date(byAdding: .day, value: offset, to: start) ?? start
                }
            }
        )
        .padding(.top, 18)
    }

    // MARK: Jahr

    private var focusLabel: String {
        switch focusKind {
        case nil: "Alle"
        case .event: "Termine"
        case .note: "Notizen"
        case .task: "Aufgaben"
        }
    }

    /// Jahreszahl als Punktmatrix; Tippen öffnet die Jahresauswahl (aktuelles Jahr ±3).
    private var yearMenu: some View {
        let year = ovCal.component(.year, from: selected)
        let current = ovCal.component(.year, from: .now)
        return Menu {
            Picker("Jahr", selection: Binding(get: { year }, set: { setYear($0) })) {
                ForEach((current - 3)...(current + 3), id: \.self) { Text(String($0)).tag($0) }
            }
        } label: {
            // 17 pt hohe Ziffern ≈ 24-pt-Schrift. Oberkante bündig mit der Versalhöhe des 40-pt-Titels:
            // Titel-Grundlinie liegt 11 pt unter der Punkt-Unterkante (40 pt Versalhöhe ≈ 28 − 17), plus 8 pt Tippfläche unten.
            DotMatrixText(text: String(year), height: 17, color: newLayout ? Theme.onHeroSilverMuted : Theme.text)
                .padding(.leading, 8).padding(.vertical, 8)
                .contentShape(Rectangle())
                .alignmentGuide(.firstTextBaseline) { $0.height + 3 }
        }
        .accessibilityLabel("Jahr wählen")
        .accessibilityValue(String(year))
    }

    /// Gleicher Tag/Monat im gewählten Jahr, Tag auf Monatsende geklemmt (29. Feb.).
    private func setYear(_ year: Int) {
        var c = ovCal.dateComponents([.month, .day], from: selected)
        c.year = year
        c.day = 1
        guard let first = ovCal.date(from: c) else { return }
        let maxDay = ovCal.range(of: .day, in: .month, for: first)?.count ?? 28
        c.day = min(ovCal.component(.day, from: selected), maxDay)
        guard let d = ovCal.date(from: c) else { return }
        withAnimation(.snappy) {
            selected = ovCal.startOfDay(for: d)
            windowStart = ovMonday(of: selected)
        }
    }

    // MARK: Abschnitte

    private func focusSection(_ items: [OvEntry]) -> some View {
        // Neues Layout: optisch 20 pt Grundlinie „Im Fokus“ → Kacheln (Rahmen 20 − Luft unter der Grundlinie).
        VStack(alignment: .leading, spacing: newLayout ? 20 - OvSectionTitle.baselineInset : 14) {
            HStack(alignment: newLayout ? .center : .firstTextBaseline) {
                OvSectionTitle("Im Fokus")
                Spacer(minLength: 8)
                Menu {
                    Picker("Im Fokus", selection: $focusKind) {
                        Text("Alle").tag(EntryType?.none)
                        Text("Termine").tag(EntryType?.some(.event))
                        Text("Notizen").tag(EntryType?.some(.note))
                        Text("Aufgaben").tag(EntryType?.some(.task))
                    }
                } label: {
                    InlineMenuLabel(focusLabel)
                }
                .accessibilityLabel("Im Fokus filtern")
                .accessibilityValue(focusLabel)
            }
            if items.isEmpty {
                Text("Nichts im Fokus.")
                    .font(.subheadline)
                    .foregroundStyle(Theme.textSoft)
                    .padding(.horizontal, 4)
            } else {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 10) {
                        ForEach(items) { e in
                            Button { open(e.ref) } label: { OvFocusCard(entry: e) }
                                .buttonStyle(OvPressStyle(radius: newLayout ? 26 : 22))
                        }
                    }
                    // Neues Layout: Platz für den Schatten, sonst schneidet ihn die ScrollView ab. Außen wieder ausgeglichen.
                    .padding(.vertical, newLayout ? 20 : 4)
                }
                .contentMargins(.horizontal, Theme.margin, for: .scrollContent)
                .padding(.horizontal, -Theme.margin)
                .padding(.vertical, newLayout ? -20 : 0)
            }
        }
    }

    /// Runde Kontakt-Bilder in einer Reihe; wer als Nächstes Geburtstag hat, steht vorn.
    private func contactsSection(now: Date) -> some View {
        let sorted = contacts.filter { !$0.name.isEmpty }.sorted { a, b in
            switch (a.nextBirthday(after: now), b.nextBirthday(after: now)) {
            case let (x?, y?): x < y
            case (_?, nil): true
            case (nil, _?): false
            default: a.name.localizedCompare(b.name) == .orderedAscending
            }
        }
        return VStack(alignment: .leading, spacing: 14) {
            OvSectionTitle("Kontakte")
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(alignment: .top, spacing: 14) {
                    ForEach(sorted) { c in
                        Button { openContact = c } label: {
                            VStack(spacing: 6) {
                                ContactAvatar(contact: c, size: 60)
                                Text(c.name).font(.footnote.weight(.medium)).foregroundStyle(Theme.text).lineLimit(1)
                                if let days = c.daysUntilBirthday(from: now), days <= 30 {
                                    Text(days == 0 ? "🎂 Heute" : "🎂 in \(days) T.")
                                        .font(.caption2).foregroundStyle(Theme.textSoft)
                                }
                            }
                            .frame(width: 72)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.vertical, 4)
            }
            .contentMargins(.horizontal, Theme.margin, for: .scrollContent)
            .padding(.horizontal, -Theme.margin)
        }
    }

    /// Pille mit 60 % Breite unter der letzten Section.
    private var customizeButton: some View {
        Button {} label: {
            Text("Übersicht anpassen")
                .font(.subheadline.weight(.medium))
                .frame(maxWidth: .infinity)
                .padding(.vertical, 14)
                .tokenFill(.pill, in: Capsule())
        }
        .buttonStyle(.plain)
        .containerRelativeFrame(.horizontal) { w, _ in w * 0.6 }
        .frame(maxWidth: .infinity)
    }

    private func feedSection(opened: [OvEntry], created: [OvEntry]) -> some View {
        let list = feedCreated ? created : opened
        let feedLabel = feedCreated ? "Erstellt" : "Geöffnet"
        // Neues Layout: optisch 20 pt Grundlinie „Zuletzt“ → Liste.
        return VStack(alignment: .leading, spacing: newLayout ? 20 - OvSectionTitle.baselineInset : 14) {
            HStack(alignment: newLayout ? .center : .firstTextBaseline) {
                OvSectionTitle("Zuletzt")
                Spacer(minLength: 8)
                Menu {
                    Picker("Zuletzt", selection: $feedCreated) {
                        Text("Erstellt").tag(true)
                        Text("Geöffnet").tag(false)
                    }
                } label: {
                    InlineMenuLabel(feedLabel)
                }
                .accessibilityLabel("Zuletzt")
                .accessibilityValue(feedLabel)
            }
            if list.isEmpty {
                Text(feedCreated ? "Noch nichts erstellt." : "Noch nichts geöffnet.")
                    .font(.subheadline)
                    .foregroundStyle(Theme.textSoft)
                    .padding(.horizontal, 4)
            } else {
                OvFeedList(entries: list, grouped: false, onOpen: { open($0) })
            }
        }
    }

    // MARK: Daten

    /// Sieben Tage ab `windowStart`, mit Zählern und „Als Nächstes“.
    private func ovDays(now: Date, today: Date) -> [OvDay] {
        let activeEvents = events.filter { $0.status == .active && $0.subStatus != .cancelled && $0.start != nil }
        return (0...6).map { offset in
            let day = ovCal.date(byAdding: .day, value: offset, to: windowStart) ?? windowStart
            let dayEnd = ovCal.date(byAdding: .day, value: 1, to: day) ?? day
            let isToday = ovCal.isDate(day, inSameDayAs: now)

            let dayEvents = activeEvents
                .filter { $0.occurs(on: day, ovCal) } // auch mehrtägige Termine an jedem ihrer Tage
                .sorted { a, b in
                    if a.allDay != b.allDay { return a.allDay }
                    return (a.start ?? .distantPast) < (b.start ?? .distantPast)
                }
            // Heute zählen auch überfällige offene Aufgaben mit.
            let dayTasks = tasks.filter { t in
                guard t.status == .active, let due = t.dueAt else { return false }
                return isToday ? due < dayEnd : (due >= day && due < dayEnd)
            }
            let dayNotes = notes.filter { n in
                n.status == .active && (n.reminderAt.map { $0 >= day && $0 < dayEnd } ?? false)
            }.count

            let upcoming = isToday
                ? dayEvents.filter { $0.allDay || ($0.end ?? $0.start ?? .distantPast) > now }
                : dayEvents
            let nextEvent = upcoming.first { !$0.allDay } ?? upcoming.first
            let openTask = dayTasks.first

            let label: String
            let title: String
            var kind = ""
            var time = ""
            if let n = nextEvent, n.allDay {
                label = "Ganztägig"
                kind = label
                title = n.title
            } else if let n = nextEvent {
                kind = isToday ? "Als Nächstes" : "Erster Termin"
                time = n.start?.timeText ?? ""
                label = kind + " · " + time
                title = n.title
            } else if let t = openTask {
                label = "Aufgabe"
                kind = label
                title = t.title
            } else if day < today {
                label = ""
                title = "Vorbei"
            } else {
                label = ""
                title = "Nichts geplant"
            }

            return OvDay(
                date: day,
                letter: ["M", "D", "M", "D", "F", "S", "S"][ovWeekdayIndex(day)],
                weekday: ovWeekdayShort(day),
                number: "\(ovCal.component(.day, from: day))",
                headline: ovHeadline(day, today: today),
                events: dayEvents.count,
                tasks: dayTasks.count,
                notes: dayNotes,
                isToday: isToday,
                isSelected: ovCal.isDate(day, inSameDayAs: selected),
                nextLabel: label,
                nextTitle: title,
                nextKind: kind,
                nextTime: time,
                nextLink: nextEvent.flatMap { EntryLink.url($0.link) },
                nextLocation: nextEvent?.location.trimmingCharacters(in: .whitespacesAndNewlines) ?? "",
                nextRef: nextEvent.map { OvRef.event($0) } ?? openTask.map { OvRef.task($0) },
                photo: nextEvent?.imageData,
                contactImage: nextEvent?.previewImage ?? (nextEvent == nil ? openTask?.previewImage : nil),
                birthday: dayEvents.contains { $0.isBirthday }
            )
        }
    }

    private func ovEvent(_ e: Event, today: Date) -> OvEntry {
        var parts: [String]
        if let start = e.start {
            let day = ovDueLabel(start, today: today)
            let when = e.allDay ? day : "\(day), \(start.timeText)"
            parts = ["Termin", when] + (e.location.isEmpty ? [] : [e.location])
        } else {
            parts = ["Termin", "Entwurf"]
        }
        // Status als Text in der Metazeile statt als Pille.
        if let sub = e.subStatus { parts.append(sub.label) }
        let meta = parts.joined(separator: " · ")
        return OvEntry(
            id: e.persistentModelID,
            ref: .event(e),
            type: .event,
            title: e.title.isEmpty ? "Ohne Titel" : e.title,
            meta: meta,
            image: e.previewImage,
            contact: e.contact,
            focused: e.focused,
            openedAt: e.openedAt,
            createdAt: e.createdAt
        )
    }

    private func ovTask(_ t: TaskItem, today: Date) -> OvEntry {
        var parts: [String]
        if t.status == .done {
            parts = ["Aufgabe", "erledigt"]
        } else if let due = t.dueAt {
            parts = ["Aufgabe", "fällig \(ovDueLabel(due, today: today))"]
        } else {
            parts = ["Aufgabe", "Entwurf"]
        }
        if t.status != .done, let sub = t.subStatus { parts.append(sub.label) }
        let meta = parts.joined(separator: " · ")
        return OvEntry(
            id: t.persistentModelID,
            ref: .task(t),
            type: .task,
            title: t.title.isEmpty ? "Ohne Titel" : t.title,
            meta: meta,
            image: t.previewImage,
            contact: t.contact,
            focused: t.focused && t.status != .done,
            openedAt: t.openedAt,
            createdAt: t.createdAt
        )
    }

    private func ovNote(_ n: Note) -> OvEntry {
        let firstLine = n.body.components(separatedBy: .newlines).first ?? ""
        let fallback = String(firstLine.prefix(40))
        let title = !n.title.isEmpty ? n.title : (fallback.isEmpty ? "Ohne Titel" : fallback)
        return OvEntry(
            id: n.persistentModelID,
            ref: .note(n),
            type: .note,
            title: title,
            meta: n.status == .draft ? "Notiz · Entwurf" : "Notiz",
            image: n.previewImage,
            contact: n.contact,
            focused: n.focused,
            openedAt: n.openedAt,
            createdAt: n.createdAt
        )
    }
}

// MARK: - Logik-Helfer (Präfix Ov)

private let ovLocale = Locale(identifier: "de_DE")

/// ISO-Kalender: Woche beginnt am Montag, KW nach ISO.
private let ovCal: Calendar = {
    var c = Calendar(identifier: .iso8601)
    c.locale = ovLocale
    c.timeZone = .current
    return c
}()


private func ovMonday(of d: Date) -> Date {
    ovCal.dateInterval(of: .weekOfYear, for: d)?.start ?? ovCal.startOfDay(for: d)
}

/// 0 = Montag … 6 = Sonntag.
private func ovWeekdayIndex(_ d: Date) -> Int {
    (ovCal.component(.weekday, from: d) + 5) % 7
}

private func ovWeekdayShort(_ d: Date) -> String {
    d.formatted(.dateTime.weekday(.abbreviated).locale(ovLocale)).replacingOccurrences(of: ".", with: "")
}

private func ovHeadline(_ d: Date, today: Date) -> String {
    let diff = ovCal.dateComponents([.day], from: today, to: ovCal.startOfDay(for: d)).day ?? 0
    switch diff {
    case 0: return "Heute"
    case 1: return "Morgen"
    case -1: return "Gestern"
    default: return d.formatted(.dateTime.weekday(.wide).locale(ovLocale))
    }
}

/// „Heute“, „Morgen“, „Gestern“ oder „Mo, 23. Nov.“
private func ovDueLabel(_ d: Date, today: Date) -> String {
    let diff = ovCal.dateComponents([.day], from: today, to: ovCal.startOfDay(for: d)).day ?? 0
    switch diff {
    case 0: return "Heute"
    case 1: return "Morgen"
    case -1: return "Gestern"
    default: return d.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated).locale(ovLocale))
    }
}

/// „gerade eben“, „vor 5 Min“, „08:12“ (heute), „gestern“, „Mo, 23. Nov.“
private func ovAgo(_ at: Date, now: Date) -> String {
    let minutes = Int(now.timeIntervalSince(at) / 60)
    if minutes < 1 { return "gerade eben" }
    if minutes < 60 { return "vor \(minutes) Min" }
    if ovCal.isDate(at, inSameDayAs: now) { return at.timeText }
    let yesterday = ovCal.date(byAdding: .day, value: -1, to: now) ?? now
    if ovCal.isDate(at, inSameDayAs: yesterday) { return "gestern" }
    return at.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated).locale(ovLocale))
}

private func ovWeeks(today: Date) -> [OvWeek] {
    let current = ovMonday(of: today)
    return (-160...160).compactMap { w in
        guard let start = ovCal.date(byAdding: .weekOfYear, value: w, to: current) else { return nil }
        let thursday = ovCal.date(byAdding: .day, value: 3, to: start) ?? start
        return OvWeek(start: start, number: ovCal.component(.weekOfYear, from: thursday), isCurrent: w == 0)
    }
}

// MARK: - Modelle

private struct OvDay: Identifiable {
    let date: Date
    /// „M“, „D“, „M“, „D“, „F“, „S“, „S“.
    let letter: String
    /// „Di“ in der großen Karte.
    let weekday: String
    let number: String
    /// „Heute“, „Morgen“, „Mittwoch“ …
    let headline: String
    let events: Int
    let tasks: Int
    let notes: Int
    let isToday: Bool
    let isSelected: Bool
    /// „Als Nächstes · 10:00“, „Aufgabe“ oder leer.
    let nextLabel: String
    let nextTitle: String
    /// Für die „Als Nächstes“-Karte getrennt: Art („Als Nächstes“, „Ganztägig“, „Aufgabe“ …) und Uhrzeit („18:30“ oder leer).
    let nextKind: String
    let nextTime: String
    /// Meeting-Link des nächsten Termins (nil = keiner).
    let nextLink: URL?
    /// Ort des nächsten Termins (leer = keiner): öffnet eine Karten-App.
    let nextLocation: String
    /// Eintrag, der sich über den Pfeil oben rechts öffnet (nil = nichts zum Öffnen).
    let nextRef: OvRef?
    /// Titelbild des nächsten Termins: füllt die große Karte.
    let photo: Data?
    /// Vorschaubild des nächsten Eintrags (eigenes Bild, sonst Kontaktbild): Hintergrund der „Als Nächstes“-Karte.
    let contactImage: Data?
    let birthday: Bool

    var id: Date { date }
}

private struct OvWeek: Identifiable {
    let start: Date
    let number: Int
    let isCurrent: Bool

    var id: Date { start }
}

/// Verweis auf den Originaleintrag, damit die Übersicht ihn öffnen kann.
private enum OvRef {
    case event(Event)
    case task(TaskItem)
    case note(Note)

    var isTask: Bool { if case .task = self { true } else { false } }

    var deleteTitle: String {
        switch self {
        case .event: "Termin löschen?"
        case .task: "Aufgabe löschen?"
        case .note: "Notiz löschen?"
        }
    }
}

/// Aktionen im ⋯-Menü der „Als Nächstes“-Karte.
private enum OvHeroAction { case edit, done, tomorrow, delete }

private struct OvEntry: Identifiable {
    let id: PersistentIdentifier
    let ref: OvRef
    let type: EntryType
    let title: String
    let meta: String
    let image: Data?
    /// Verknüpfter Kontakt (Bild als Kartenhintergrund bzw. Avatar in der Verlaufszeile).
    let contact: Contact?
    let focused: Bool
    let openedAt: Date?
    let createdAt: Date
    /// Zeit rechts in der Verlaufszeile („vor 5 Min“, „08:12“, …).
    var when = ""

    var recent: Date { openedAt ?? createdAt }
}

// MARK: - Punktlandschaft

private struct OvDotRow {
    let points: [CGPoint]
    let alpha: Double
    let size: CGFloat
}

/// Fertige Punkt-Pfade je Größe (mehrere tausend Ellipsen): einmal berechnen, danach nur noch füllen.
private enum OvDotCache {
    // Nur vom Canvas auf dem Hauptthread gelesen/geschrieben.
    nonisolated(unsafe) private static var key: CGSize = .zero
    nonisolated(unsafe) private static var rows: [(path: Path, alpha: Double)] = []

    static func paths(width w: CGFloat, height h: CGFloat, horizon: CGFloat) -> [(path: Path, alpha: Double)] {
        let size = CGSize(width: w, height: h)
        if size == key { return rows }
        rows = ovDotRows(width: w, height: h, horizon: horizon).map { row in
            var dots = Path()
            let r = row.size / 2
            for p in row.points { dots.addEllipse(in: CGRect(x: p.x - r, y: p.y - r, width: row.size, height: row.size)) }
            return (dots, row.alpha)
        }
        key = size
        return rows
    }
}

/// Punkte auf einer Ebene, von einer Kamera aus gesehen (wie HeroBackground.kt): vorne groß und kräftig, zum Horizont klein und blass.
private func ovDotRows(width w: CGFloat, height h: CGFloat, horizon: CGFloat) -> [OvDotRow] {
    let depth = h - horizon
    let spacing: CGFloat = 8
    var rows: [OvDotRow] = []
    var z: CGFloat = 1
    while z < 18 {
        let half = ceil(w / 2 * z / spacing) + 1
        var pts: [CGPoint] = []
        var i = -half
        while i <= half {
            let x = w / 2 + i * spacing / z
            // Sanfte Hügel, zur Mitte hin höher.
            let side = (x - w / 2) / (w * 0.6)
            let elev = 0.32 * (0.5 + 0.5 * sin(i * 0.09 + z * 0.55)) * exp(-side * side)
            let y = horizon + depth * (1 - elev) / z
            if y >= 0 && y <= h { pts.append(CGPoint(x: x, y: y)) }
            i += 1
        }
        let far = min(max((18 - z) / 8, 0), 1)
        let rowY = horizon + depth / z
        let bottom = min(max((h - rowY) / 90, 0.12), 1)
        let alpha = Double(0.42 / pow(z, 0.55) * far * bottom)
        let dot = max(1.9 / sqrt(z), 0.8)
        rows.append(OvDotRow(points: pts, alpha: alpha, size: dot))
        z *= 1.085
    }
    return rows
}

/// Punktlandschaft: dunkel = schwarzer Grund mit weißen Punkten, hell = heller Grund mit dunklen Punkten.
/// `Equatable` + `.equatable()` am Aufruf: zeichnet nur neu, wenn sich `silver`, Modus (Environment) oder Größe ändern,
/// nicht bei jeder Datenänderung der Übersicht.
private struct OvHeroBackdrop: View, Equatable {
    /// Neues Layout: Hell = helles Silber Richtung `bg` mit dunklen Punkten, Dunkel = Schwarz mit weißen Punkten.
    var silver = false
    /// Abhängigkeit vom Modus, damit der Canvas beim Umschalten neu zeichnet.
    @Environment(\.colorScheme) private var scheme

    nonisolated static func == (a: Self, b: Self) -> Bool { a.silver == b.silver }

    var body: some View {
        let dotStrength = scheme == .dark ? 1.0 : 0.7
        let top = silver ? Theme.heroSilverTop : Theme.heroTop
        let mid = silver ? Theme.heroSilverMid : Theme.heroMid
        let bottom = silver ? Theme.heroSilverBottom : Theme.heroBottom
        let dot = silver ? Theme.heroSilverDot : Theme.heroDot
        let glow = silver ? Theme.heroSilverDot : Theme.decoLight
        Canvas { ctx, size in
            let w = size.width
            let h = size.height
            let horizon = h * 0.56
            let full = Path(CGRect(origin: .zero, size: size))
            ctx.fill(full, with: .linearGradient(
                Gradient(stops: [
                    .init(color: top, location: 0),
                    .init(color: mid, location: 0.45),
                    .init(color: bottom, location: 1),
                ]),
                startPoint: .zero,
                endPoint: CGPoint(x: 0, y: h)
            ))
            ctx.fill(full, with: .radialGradient(
                Gradient(colors: [glow.opacity(0.05), Color.clear]),
                center: CGPoint(x: w * 0.2, y: h * 0.3),
                startRadius: 0,
                endRadius: w * 0.9
            ))
            ctx.fill(full, with: .radialGradient(
                Gradient(colors: [glow.opacity(0.06), Color.clear]),
                center: CGPoint(x: w * 0.5, y: horizon),
                startRadius: 0,
                endRadius: w * 0.65
            ))
            for row in OvDotCache.paths(width: w, height: h, horizon: horizon) {
                ctx.fill(row.path, with: .color(dot.opacity(row.alpha * dotStrength)))
            }
        }
    }
}

// MARK: - Tageskarten

private struct OvTileStack: View {
    let days: [OvDay]
    var onSelect: (Date) -> Void
    var onStep: (Int) -> Void
    var onOpen: (OvRef) -> Void = { _ in }

    /// Gemessene Breite (ohne Seitenabstand), daraus wächst die große Karte.
    @State private var width: CGFloat = 374

    private let strip: CGFloat = 31
    private let overlap: CGFloat = 20

    var body: some View {
        let active = days.firstIndex(where: \.isSelected) ?? 0
        let big = max(width - strip * CGFloat(max(days.count - 1, 0)), 104)
        ZStack(alignment: .topLeading) {
            ForEach(Array(days.enumerated()), id: \.element.id) { i, day in
                let isActive = i == active
                let depth = abs(i - active)
                let x = tileX(index: i, active: active, big: big, width: width)
                OvDayTile(day: day, active: isActive, stripOnRight: i > active, strip: strip, depth: depth, onOpen: onOpen)
                    .frame(width: isActive ? big : strip + overlap, height: big + 44)
                    .offset(x: x)
                    .zIndex(isActive ? 100 : Double(10 - depth))
                    .onTapGesture {
                        if !isActive { onSelect(day.date) }
                    }
            }
        }
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .frame(height: big + 44)
        .onGeometryChange(for: CGFloat.self, of: { $0.size.width }, action: { width = $0 })
        .simultaneousGesture(
            DragGesture(minimumDistance: 18).onEnded { v in
                let dx = v.translation.width
                if abs(dx) > 40 && abs(dx) > abs(v.translation.height) {
                    // Weg und Schwung bestimmen, wie viele Tage das Fenster springt (1 … 6).
                    let n = max(1, min(6, Int((abs(v.predictedEndTranslation.width) / strip).rounded())))
                    onStep(dx < 0 ? n : -n)
                }
            }
        )
        .animation(.snappy, value: days[active].date)
    }

    /// Die gewählte Karte steht an ihrer Stelle im Fenster; links und rechts stapeln sich die schmalen Streifen der anderen Tage.
    private func tileX(index i: Int, active: Int, big: CGFloat, width: CGFloat) -> CGFloat {
        let activeX = strip * CGFloat(active)
        if i < active { return activeX - strip * CGFloat(active - i) }
        if i == active { return activeX }
        return activeX + big - overlap + strip * CGFloat(i - active - 1)
    }
}

private struct OvDayTile: View {
    @AppStorage("newLayout") private var newLayout = true
    let day: OvDay
    let active: Bool
    let stripOnRight: Bool
    let strip: CGFloat
    let depth: Int
    var onOpen: (OvRef) -> Void = { _ in }

    private let radius: CGFloat = 28

    var body: some View {
        // Aktiv: rundum. Schmal: nur die sichtbare Außenseite rund, die verdeckte Seite gerade.
        let leading: CGFloat = (active || !stripOnRight) ? radius : 0
        let trailing: CGFloat = (active || stripOnRight) ? radius : 0
        let shape = UnevenRoundedRectangle(
            topLeadingRadius: leading,
            bottomLeadingRadius: leading,
            bottomTrailingRadius: trailing,
            topTrailingRadius: trailing
        )
        ZStack {
            fill(shape)
            if active {
                OvBigTileContent(day: day, onOpen: onOpen)
            } else {
                OvSmallTileContent(day: day, onRight: stripOnRight)
            }
        }
        .clipShape(shape)
        .overlay {
            if !active {
                shape.stroke(Theme.hairlineSoft, lineWidth: 1)
            }
        }
        .shadow(color: Theme.shadow.opacity(active ? 1 : 0.55), radius: active ? 16 : 6, y: active ? 8 : 2)
        .contentShape(shape)
    }

    @ViewBuilder private func fill(_ shape: UnevenRoundedRectangle) -> some View {
        if active {
            if let photo = ImageCache.image(day.photo) {
                // Termin-Bild als Kartenhintergrund, darüber der milchige Halo und ein Verlauf für die weiße Schrift.
                Color.clear
                    .overlay { Image(uiImage: photo).resizable().scaledToFill() }
                    .overlay {
                        LinearGradient(stops: [
                            .init(color: Theme.mediaScrim.opacity(0.38), location: 0),
                            .init(color: Theme.mediaScrim.opacity(0.06), location: 0.32),
                            .init(color: Theme.mediaScrim.opacity(0.10), location: 0.55),
                            .init(color: Theme.mediaScrim.opacity(0.62), location: 1),
                        ], startPoint: .top, endPoint: .bottom)
                    }
                    .overlay {
                        shape.stroke(Theme.onMedia.opacity(0.35), lineWidth: 14).blur(radius: 7)
                    }
            } else if newLayout {
                // Neues Layout: in beiden Modi dunkel (eigene Fokus-Tokens).
                LinearGradient(colors: [Theme.fillFocusTop, Theme.fillFocusBottom], startPoint: .top, endPoint: .bottom)
            } else {
                // Dunkel: mattes Silber mit Glanz oben (Vorlage). Hell: Graphit (Kontrast zum hellen Kopf).
                LinearGradient(stops: [
                    .init(color: Theme.heroTileTop, location: 0),
                    .init(color: Theme.heroTileMid, location: 0.55),
                    .init(color: Theme.heroTileBottom, location: 1),
                ], startPoint: .top, endPoint: .bottom)
                .overlay {
                    LinearGradient(colors: [Theme.heroTileGloss, Theme.heroTileGloss.opacity(0)], startPoint: .top, endPoint: .center)
                }
            }
        } else {
            Theme.surface
                .overlay { Theme.decoLight.opacity(0.018 * Double(6 - min(depth, 6))) }
                .overlay {
                    if day.birthday {
                        LinearGradient(colors: Theme.decoBirthday.map { $0.opacity(0.26) }, startPoint: .top, endPoint: .bottom)
                    }
                }
        }
    }
}

private struct OvBigTileContent: View {
    @AppStorage("newLayout") private var newLayout = true
    let day: OvDay
    var onOpen: (OvRef) -> Void = { _ in }

    var body: some View {
        let light = day.photo != nil
        let focus = newLayout && !light
        let ink: Color = light ? Theme.onMedia : (focus ? Theme.onFillFocus : Theme.onHeroTile)
        let soft = focus ? Theme.onFillFocusMuted : ink.opacity(light ? 0.75 : 0.6)
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .top, spacing: 10) {
                VStack(alignment: .leading, spacing: 2) {
                    HStack(alignment: .lastTextBaseline, spacing: 8) {
                        Text(day.weekday)
                            .font(.system(size: 28, weight: .medium))
                        DotMatrixText(text: day.number, height: 15.5, color: ink)
                    }
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                    Text(day.headline)
                        .font(.caption)
                        .foregroundStyle(soft)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                }
                Spacer(minLength: 0)
                HStack(spacing: 8) {
                    if let link = day.nextLink {
                        Link(destination: link) {
                            Image(systemName: "video.fill")
                                .font(.system(size: 14, weight: .semibold))
                                .frame(width: 44, height: 44)
                                .background(ink.opacity(0.14), in: Circle())
                                .overlay(Circle().stroke(ink.opacity(0.22), lineWidth: 1))
                        }
                    }
                    // Pfeil oben rechts wie im Android-Vorbild: öffnet den Eintrag unten auf der Karte.
                    if let ref = day.nextRef {
                        Button { onOpen(ref) } label: {
                            Image(systemName: "arrow.up.right")
                                .font(.system(size: 18, weight: .semibold))
                                .frame(width: 44, height: 44)
                                .background(ink.opacity(0.14), in: Circle())
                                .overlay(Circle().stroke(ink.opacity(0.22), lineWidth: 1))
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Eintrag öffnen")
                        .accessibilityValue(day.nextTitle)
                    }
                }
            }
            Spacer(minLength: 0)
            HStack(spacing: 12) {
                OvBadge(icon: "calendar", n: day.events, ink: ink)
                OvBadge(icon: "checklist", n: day.tasks, ink: ink)
                OvBadge(icon: "note.text", n: day.notes, ink: ink)
            }
            .padding(.bottom, 12)
            if !day.nextLabel.isEmpty {
                Text(day.nextLabel)
                    .font(.system(size: 12))
                    .foregroundStyle(soft)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
            Text(day.nextTitle)
                .font(.system(size: 18, weight: .semibold))
                .lineLimit(2)
                .minimumScaleFactor(0.75)
                .multilineTextAlignment(.leading)
        }
        .foregroundStyle(ink)
        .padding(.top, 16)
        .padding(.bottom, 16)
        .padding(.leading, 18)
        .padding(.trailing, 14)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
}

/// Zähler des gewählten Tags im Kopf (neues Layout): Icon + Punkt-Matrix-Zahl, 20 pt. Nur Kategorien mit Einträgen.
private struct OvHeroCounters: View {
    let events: Int
    let tasks: Int
    let notes: Int

    var body: some View {
        HStack(spacing: 12) {
            if events > 0 { item("calendar", events) }
            if tasks > 0 { item("checklist", tasks) }
            if notes > 0 { item("note.text", notes) }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel([events > 0 ? "\(events) Termine" : nil, tasks > 0 ? "\(tasks) Aufgaben" : nil, notes > 0 ? "\(notes) Notizen" : nil].compactMap { $0 }.joined(separator: ", "))
    }

    private func item(_ icon: String, _ n: Int) -> some View {
        HStack(spacing: 5) {
            Image(systemName: icon)
                .font(.system(size: 16, weight: .regular)) // Symbol 4 pt kleiner als die Ziffern-Schrift (20)
                .foregroundStyle(Theme.onHeroSilverMuted)
            // 14 pt hohe Ziffern ≈ 20-pt-Schrift.
            DotMatrixText(text: "\(n)", height: 14, color: Theme.onHeroSilver)
        }
    }
}

/// „Als Nächstes“-Karte im Kopf (neues Layout): außen Liquid Glass, innen eine matte Karte mit Art, Uhrzeit und Titel des
/// nächsten Eintrags; Tipp auf die Karte öffnet den Eintrag. Darunter ⋯ (Menü) und eine lange Pille:
/// Meeting-Link → „Meeting öffnen ↗“ (plus runder Standort-Knopf rechts, falls es auch einen Ort gibt),
/// nur Ort → „Standort öffnen ↗“, weder noch → „Öffnen“ (Bearbeiten-Sheet). Leerer Tag: nur die matte Karte.
private struct OvHeroCard: View {
    let day: OvDay
    var onOpen: (OvRef) -> Void
    var onAction: (OvHeroAction, OvRef) -> Void
    var onStep: (Int) -> Void

    private static let outerRadius: CGFloat = 28
    private static let inset: CGFloat = 8
    private static let buttonSize: CGFloat = 44
    private var onImage: Bool { day.contactImage != nil }

    var body: some View {
        VStack(spacing: Self.inset) {
            info
            if let ref = day.nextRef { buttons(ref) }
        }
        .padding(Self.inset)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .glassEffect(.regular, in: RoundedRectangle(cornerRadius: Self.outerRadius, style: .continuous))
    }

    /// Matte Innenkarte, Radius konzentrisch zum Glas (28 − 8).
    private var info: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .center, spacing: 8) {
                Text(day.nextKind)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(onImage ? Theme.onMedia : Theme.onHeroCardMuted)
                    .lineLimit(1)
                Spacer(minLength: 0)
                if !day.nextTime.isEmpty {
                    DotMatrixText(text: day.nextTime, height: 11, color: onImage ? Theme.onMedia : Theme.onHeroCard)
                }
            }
            .frame(minHeight: 16)
            Spacer(minLength: 8)
            Text(day.nextTitle)
                .font(.system(size: 28, weight: .semibold))
                .tracking(-0.6)
                .foregroundStyle(onImage ? Theme.onMedia : Theme.onHeroCard)
                .lineLimit(2)
                .minimumScaleFactor(0.6)
                .multilineTextAlignment(.leading)
        }
        .mediaTextShadow(onImage) // auf dem Kontaktbild immer lesbar
        .id(day.date)
        .transition(.opacity)
        .padding(16)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background {
            // Verknüpfter Kontakt: sein Hintergrundbild füllt die Innenkarte, das Glas drumherum bleibt als Halo.
            let shape = RoundedRectangle(cornerRadius: Self.outerRadius - Self.inset, style: .continuous)
            if let data = day.contactImage {
                ContactBackdrop(data: data, dim: 0.7, focusY: 0.3).clipShape(shape).id(day.date).transition(.opacity)
            } else {
                shape.fill(Theme.heroCardFill)
            }
        }
        .contentShape(RoundedRectangle(cornerRadius: Self.outerRadius - Self.inset, style: .continuous))
        .onTapGesture { if let ref = day.nextRef { onOpen(ref) } }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(day.nextRef == nil ? [] : .isButton)
        .accessibilityAdjustableAction { dir in onStep(dir == .increment ? 1 : -1) }
    }

    private func buttons(_ ref: OvRef) -> some View {
        HStack(spacing: Self.inset) {
            Menu {
                Button("Bearbeiten", systemImage: "pencil") { onAction(.edit, ref) }
                if ref.isTask {
                    Button("Erledigt", systemImage: "checkmark.circle") { onAction(.done, ref) }
                    Button("Auf morgen", systemImage: "arrow.turn.down.right") { onAction(.tomorrow, ref) }
                }
                Divider()
                Button("Löschen", systemImage: "trash", role: .destructive) { onAction(.delete, ref) }
            } label: {
                Image(systemName: "ellipsis")
                    .font(.system(size: 17, weight: .semibold))
                    .frame(width: Self.buttonSize, height: Self.buttonSize)
                    .tokenFill(.muted, in: Circle())
                    .contentShape(Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Mehr Aktionen")

            if let link = day.nextLink {
                Link(destination: link) { pill("Meeting öffnen", arrow: true) }
                    .accessibilityValue(day.nextTitle)
                if !day.nextLocation.isEmpty {
                    OpenLocationButton(location: day.nextLocation) {
                        Image(systemName: "mappin.and.ellipse")
                            .font(.system(size: 16, weight: .semibold))
                            .frame(width: Self.buttonSize, height: Self.buttonSize)
                            .tokenFill(.muted, in: Circle())
                            .contentShape(Circle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Standort öffnen")
                    .accessibilityValue(day.nextLocation)
                }
            } else if !day.nextLocation.isEmpty {
                OpenLocationButton(location: day.nextLocation) { pill("Standort öffnen", arrow: true) }
                    .buttonStyle(.plain)
                    .accessibilityValue(day.nextLocation)
            } else {
                Button { onOpen(ref) } label: { pill("Öffnen", arrow: false) }
                    .buttonStyle(.plain)
                    .accessibilityValue(day.nextTitle)
            }
        }
    }

    /// Lange Pille (volle Fläche `inverse`); Pfeil ↗ nur, wenn sie etwas außerhalb der App öffnet.
    private func pill(_ title: String, arrow: Bool) -> some View {
        HStack(spacing: 6) {
            Text(title).font(.system(size: 15, weight: .semibold)).lineLimit(1)
            if arrow { Image(systemName: "arrow.up.right").font(.system(size: 13, weight: .bold)) }
        }
        .frame(maxWidth: .infinity)
        .frame(height: Self.buttonSize)
        .tokenFill(.inverse, in: Capsule())
        .contentShape(Capsule())
    }
}

private struct OvBadge: View {
    let icon: String
    let n: Int
    let ink: Color

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: icon)
                .font(.system(size: 12, weight: .medium))
                .frame(width: 26, height: 26)
                .background(Circle().fill(ink.opacity(0.14)))
                .overlay(Circle().stroke(ink.opacity(0.3), lineWidth: 1))
            DotMatrixText(text: "\(n)", height: 10.5, color: ink)
        }
    }
}

private struct OvSmallTileContent: View {
    let day: OvDay
    let onRight: Bool

    var body: some View {
        VStack(spacing: 0) {
            Text(day.letter)
                .font(.caption.weight(.medium))
                .foregroundStyle(Theme.textSoft)
            DotMatrixText(text: day.number, height: 9, color: day.isToday ? Theme.text : Theme.textMuted)
                .padding(.top, 4)
            if day.isToday {
                Circle()
                    .fill(Theme.iconNote)
                    .frame(width: 4, height: 4)
                    .padding(.top, 3)
            }
            Spacer(minLength: 6)
            OvStackCount(icon: "calendar", n: day.events)
            OvStackCount(icon: "checklist", n: day.tasks)
                .padding(.top, 6)
        }
        .padding(.vertical, 14)
        .frame(width: 31)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: onRight ? .trailing : .leading)
    }
}

private struct OvStackCount: View {
    let icon: String
    let n: Int

    var body: some View {
        VStack(spacing: 3) {
            Image(systemName: icon)
                .font(.system(size: 11))
                .foregroundStyle(Theme.textSoft)
            DotMatrixText(text: n == 0 ? "-" : "\(n)", height: 7, color: n == 0 ? Theme.textSoft : Theme.text)
        }
    }
}

// MARK: - KW-Auswahl

/// Neues Layout: Wochentage Mo–So der gewählten Woche als Kreise (Buchstabe in dünnem Ring), gewählter Tag gefüllt
/// (`fillInverse`/`onFillInverse`). Heute ohne Auswahl: kräftigerer Ring. Tipp wählt den Tag.
private struct OvWeekdayRow: View {
    let days: [OvDay]
    var onSelect: (Date) -> Void

    var body: some View {
        HStack(spacing: 0) {
            ForEach(Array(days.enumerated()), id: \.element.id) { i, day in
                if i > 0 { Spacer(minLength: 4) }
                Button { onSelect(day.date) } label: {
                    Text(day.letter)
                        .font(.system(size: 13, weight: day.isSelected ? .semibold : .medium))
                        .foregroundStyle(day.isSelected ? Theme.onFillInverse : Theme.onHeroSilverMuted)
                        .frame(width: 36, height: 36)
                        .background {
                            if day.isSelected {
                                Circle().fill(Theme.fillInverse)
                            } else {
                                Circle().strokeBorder(day.isToday ? Theme.onHeroSilverMuted : Theme.hairline, lineWidth: 1)
                            }
                        }
                        .contentShape(Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(day.date.formatted(.dateTime.weekday(.wide).day().month(.wide).locale(ovLocale)))
                .accessibilityAddTraits(day.isSelected ? .isSelected : [])
            }
        }
        .sensoryFeedback(.selection, trigger: days.first(where: \.isSelected)?.date)
    }
}

/// KW-Chip im neuen Layout: wie der Edge-Picker, nur waagrecht. Unterkante gerade und bündig am Kopf, links und rechts
/// steigt die Kante in einem weichen, steilen S-Bogen (`curve` pt breit) zur geraden Oberkante.
struct OvEdgeTab: Shape {
    /// Bogenbreite wie beim Edge-Picker im Verhältnis zur Dicke (dort 92 : 46) gedehnt, damit er genauso weich ausläuft.
    static let curve: CGFloat = 64

    func path(in r: CGRect) -> Path {
        let c = min(Self.curve, r.width / 2)
        var p = Path()
        p.move(to: CGPoint(x: r.minX, y: r.maxY))
        p.addCurve(to: CGPoint(x: r.minX + c, y: r.minY),
                   control1: CGPoint(x: r.minX + c * 0.62, y: r.maxY),
                   control2: CGPoint(x: r.minX + c * 0.38, y: r.minY))
        p.addLine(to: CGPoint(x: r.maxX - c, y: r.minY))
        p.addCurve(to: CGPoint(x: r.maxX, y: r.maxY),
                   control1: CGPoint(x: r.maxX - c * 0.38, y: r.minY),
                   control2: CGPoint(x: r.maxX - c * 0.62, y: r.maxY))
        p.closeSubpath()
        return p
    }
}

private struct OvWeekPicker: View {
    let weeks: [OvWeek]
    /// Erster der sieben sichtbaren Tage. Liegt das Fenster über zwei Wochen, zeigt der Chip beide.
    let windowStart: Date
    /// Neues Layout: Chip als Kapsel statt Trapez.
    var capsule = false
    /// Auf dem dunklen Kopf (neues Layout): helle Schrift statt `text`.
    var onHero = false
    var onSelect: (Date) -> Void

    // Stellschrauben
    /// Abstand der Zahlen untereinander (Mitte zu Mitte).
    private static let step: CGFloat = 52
    /// Geschätzte Breite einer zweistelligen Punktzahl (Höhe 10,5 pt).
    private static let numberWidth: CGFloat = 17.5
    /// Abstand Chip-Kante → nächste Zahl, als Anteil des normalen Abstands zwischen zwei Zahlen.
    private static let chipGapFactor: CGFloat = 0.75
    /// Halbe Breite des Chips mit nur einer Woche (Schätzwert für die Zeit des Ziehens).
    private static let singleHalf: CGFloat = 48
    private static let height: CGFloat = 38
    /// Auf dem Kopf: Leiste 44 pt hoch mit Edge-Tab-Chip; als Kapsel (unter der Überschrift) 8 pt flacher: 36 pt.
    private static let heroHeight: CGFloat = 44
    private static let heroCapsuleHeight: CGFloat = 36
    private var barHeight: CGFloat { onHero ? (capsule ? Self.heroCapsuleHeight : Self.heroHeight) : Self.height }
    /// Chip mit S-Bogen (am Kopfrand) statt Kapsel/Trapez.
    private var edgeTab: Bool { onHero && !capsule }

    @State private var width: CGFloat = 390
    /// Gemessene halbe Breite des Chips in Ruhe (eine oder zwei Wochen).
    @State private var chipHalf: CGFloat = 48
    @State private var dragging = false
    @State private var dragX: CGFloat = 0
    /// Mitte der Leiste (in Wochen) beim Start des Ziehens, damit sie sich während der Geste nicht ändert.
    @State private var dragC0: CGFloat = 0
    @State private var lastTick = Int.min
    @State private var haptic = 0
    @State private var settle: Task<Void, Never>?

    private var ink: Color { onHero ? Theme.onHeroSilver : Theme.text }
    private var inkMuted: Color { onHero ? Theme.onHeroSilverMuted : Theme.textMuted }
    /// Auf dem Kopf halber Abstand Chip → Nachbarzahl; gemessen ab der Bogenmitte (dort, wo der Chip auf Zahlenhöhe endet).
    private var gap: CGFloat { (Self.step - Self.numberWidth) * Self.chipGapFactor * (onHero ? 0.5 : 1) }
    private func edge(_ half: CGFloat) -> CGFloat {
        (edgeTab ? half - OvEdgeTab.curve / 2 : half) + gap + Self.numberWidth / 2
    }

    /// Indizes der Wochen, die das Fenster berührt (eine oder zwei).
    private var windowIndices: [Int] {
        let first = weeks.firstIndex { $0.start == ovMonday(of: windowStart) }
        let endDay = ovCal.date(byAdding: .day, value: 6, to: windowStart) ?? windowStart
        let last = weeks.firstIndex { $0.start == ovMonday(of: endDay) }
        return [first, last].compactMap { $0 }.reduce(into: [Int]()) { if !$0.contains($1) { $0.append($1) } }
    }
    private var restCenter: CGFloat {
        let i = windowIndices
        guard let f = i.first, let l = i.last else { return 0 }
        return (CGFloat(f) + CGFloat(l)) / 2
    }
    /// Mitte beim Ziehen in Wochen (Finger nach links = spätere Wochen).
    private var dragCenter: CGFloat { dragC0 - dragX / Self.step }
    private var dragIndex: Int { max(0, min(weeks.count - 1, Int(dragCenter.rounded()))) }
    private var shownIndices: [Int] { dragging ? [dragIndex] : windowIndices }

    var body: some View {
        ZStack {
            // Maske nur auf den Zahlen: auf dem Glas-Chip erzeugt sie sonst einen rechteckigen Streifen.
            ZStack {
                ForEach(visibleIndices, id: \.self) { i in
                    numberButton(i)
                }
            }
            .frame(maxWidth: .infinity)
            .mask(edgeMask)
            chip
        }
        .frame(maxWidth: .infinity)
        .frame(height: barHeight)
        .contentShape(Rectangle())
        .simultaneousGesture(drag)
        .animation(.snappy, value: windowStart)
        .animation(.snappy, value: dragging)
        .onGeometryChange(for: CGFloat.self, of: { $0.size.width }, action: { width = $0 })
        .sensoryFeedback(.selection, trigger: haptic)
    }

    // MARK: Layout

    private var visibleIndices: [Int] {
        let c = dragging ? dragCenter : restCenter
        let mid = Int(c.rounded())
        let r = Int(width / Self.step / 2) + 3
        return Array(max(0, mid - r)...min(weeks.count - 1, mid + r))
    }

    /// x-Versatz einer Woche gegenüber der Mitte und Deckkraft.
    private func place(_ i: Int) -> (x: CGFloat, opacity: Double) {
        if dragging {
            // Wie ein Rad: Abstand folgt dem Finger, nahe der Mitte weichen die Zahlen dem Chip aus und blenden aus.
            let d = (CGFloat(i) - dragCenter) * Self.step
            let a = abs(d)
            let extra = edge(Self.singleHalf) - Self.step
            let x = (a + extra * min(1, a / Self.step)) * (d < 0 ? -1 : 1)
            let o = min(1, a / Self.step)
            return (x, Double(o * o))
        }
        let idx = windowIndices
        guard let f = idx.first, let l = idx.last else { return (0, 0) }
        if i < f { return (-(edge(chipHalf) + CGFloat(f - 1 - i) * Self.step), 1) }
        if i > l { return (edge(chipHalf) + CGFloat(i - l - 1) * Self.step, 1) }
        return (0, 0) // liegt im Chip
    }

    private func numberButton(_ i: Int) -> some View {
        let w = weeks[i]
        let p = place(i)
        return Button {
            tickOnce()
            onSelect(w.start)
        } label: {
            DotMatrixText(text: "\(w.number)", height: 10.5, color: w.isCurrent ? ink : inkMuted)
                .frame(width: 44, height: barHeight)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .offset(x: p.x)
        .opacity(p.opacity)
        .allowsHitTesting(p.opacity > 0.9 && !dragging)
        .accessibilityLabel("Kalenderwoche \(w.number)")
    }

    /// Fester Chip in der Mitte: „KW 48“ oder „KW 48 · 49“. Liegt unten bündig am Kopf-Container.
    private var chip: some View {
        let nums = shownIndices.compactMap { weeks.indices.contains($0) ? weeks[$0].number : nil }
        return HStack(spacing: 8) {
            Text("KW")
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(inkMuted)
            ForEach(Array(nums.enumerated()), id: \.offset) { i, n in
                if i > 0 { DotMatrixText(text: "-", height: 7, color: inkMuted) }
                DotMatrixText(text: "\(n)", height: 12, color: ink)
            }
        }
        .padding(.horizontal, edgeTab ? 22 + OvEdgeTab.curve / 2 : 22)
        .frame(height: barHeight)
        .onGeometryChange(for: CGFloat.self, of: { $0.size.width }, action: { if !dragging { chipHalf = $0 / 2 } })
        .glassEffect(capsule && onHero ? .clear : .regular.interactive(), in: edgeTab ? AnyShape(OvEdgeTab()) : capsule ? AnyShape(Capsule()) : AnyShape(OvTrapezoid()))
        .animation(.snappy, value: nums)
        .allowsHitTesting(false)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Kalenderwoche " + nums.map(String.init).joined(separator: " und "))
    }

    /// Die Wochen blenden links und rechts über 32 pt aus.
    private var edgeMask: some View {
        let f = min(32 / max(width, 1), 0.45)
        return LinearGradient(stops: [
            .init(color: .clear, location: 0),
            .init(color: .black, location: f), // color-check: ok (Maske)
            .init(color: .black, location: 1 - f), // color-check: ok (Maske)
            .init(color: .clear, location: 1),
        ], startPoint: .leading, endPoint: .trailing)
    }

    // MARK: Ziehen

    private func tickOnce() {
        haptic &+= 1
        OvTick.play()
    }

    private var drag: some Gesture {
        DragGesture(minimumDistance: 8)
            .onChanged { v in
                settle?.cancel()
                if !dragging {
                    dragC0 = restCenter
                    lastTick = Int(restCenter.rounded())
                    dragging = true
                }
                dragX = v.translation.width
                if dragIndex != lastTick { lastTick = dragIndex; tickOnce() }
            }
            .onEnded { v in
                guard dragging else { return }
                // Schwung: Zielwoche aus der vorhergesagten Endposition, höchstens 8 Wochen weiter.
                let predicted = dragC0 - v.predictedEndTranslation.width / Self.step
                let reach = max(dragCenter - 8, min(dragCenter + 8, predicted))
                let target = max(0, min(weeks.count - 1, Int(reach.rounded())))
                let from = dragIndex
                settle = Task { @MainActor in
                    let n = abs(target - from)
                    withAnimation(.smooth(duration: 0.12 + 0.03 * Double(n))) {
                        dragX = (dragC0 - CGFloat(target)) * Self.step
                    }
                    // Beim Auslaufen Woche für Woche klicken wie ein Rad.
                    var k = from
                    while k != target {
                        try? await Task.sleep(for: .milliseconds(30))
                        if Task.isCancelled { return }
                        k += target > k ? 1 : -1
                        lastTick = k
                        tickOnce()
                    }
                    try? await Task.sleep(for: .milliseconds(120))
                    if Task.isCancelled { return }
                    dragging = false
                    dragX = 0
                    onSelect(weeks[target].start)
                }
            }
    }
}

/// Klick-Ton beim Einrasten der KW-Leiste (Tastatur-Klick, folgt dem Stumm-Schalter).
private enum OvTick {
    static func play() { AudioServicesPlaySystemSound(1104) }
}

/// Trapez für die gewählte KW: oben die kürzere, unten die längere Kante, alle Ecken abgerundet.
private struct OvTrapezoid: Shape {
    func path(in r: CGRect) -> Path {
        let d: CGFloat = 9
        let tl = CGPoint(x: r.minX + d, y: r.minY), tr = CGPoint(x: r.maxX - d, y: r.minY)
        let br = CGPoint(x: r.maxX, y: r.maxY), bl = CGPoint(x: r.minX, y: r.maxY)
        var p = Path()
        p.move(to: CGPoint(x: r.midX, y: r.minY))
        p.addArc(tangent1End: tr, tangent2End: br, radius: 12)
        p.addArc(tangent1End: br, tangent2End: bl, radius: 8)
        p.addArc(tangent1End: bl, tangent2End: tl, radius: 8)
        p.addArc(tangent1End: tl, tangent2End: tr, radius: 12)
        p.closeSubpath()
        return p
    }
}

// MARK: - Im Fokus und Verlauf

private struct OvFocusCard: View {
    @AppStorage("newLayout") private var newLayout = true
    let entry: OvEntry

    var body: some View {
        if let photo = ImageCache.thumbnail(entry.image) {
            // Mit Bild: festes Querformat, Bild beginnt oben (Porträts: Gesichter bleiben sichtbar), weiße Schrift.
            Color.clear
                .overlay(alignment: .top) { Image(uiImage: photo).resizable().scaledToFill() }
                .overlay {
                    LinearGradient(stops: [
                        .init(color: Theme.mediaScrim.opacity(0.38), location: 0),
                        .init(color: Theme.mediaScrim.opacity(0.06), location: 0.32),
                        .init(color: Theme.mediaScrim.opacity(0.10), location: 0.55),
                        .init(color: Theme.mediaScrim.opacity(0.62), location: 1),
                    ], startPoint: .top, endPoint: .bottom)
                }
                .overlay { text(ink: Theme.onMedia, soft: Theme.onMedia.opacity(0.8)).mediaTextShadow() }
                .overlay(alignment: .topTrailing) { contactBadge }
                .frame(width: newLayout ? 213 : 199, height: newLayout ? 120 : 112)
                .clipShape(RoundedRectangle(cornerRadius: newLayout ? 26 : 22, style: .continuous))
                .shadow(color: Theme.shadow, radius: 12, y: 6)
        } else {
            text(ink: Theme.text, soft: Theme.textSoft)
                .frame(width: newLayout ? 213 : 148, height: newLayout ? 120 : 112, alignment: .topLeading)
                .overlay(alignment: .topTrailing) { contactBadge }
                // Ohne Bild kein Liquid Glass, sondern eine volle Fläche (Paar surface / text).
                .background(Theme.surface, in: RoundedRectangle(cornerRadius: newLayout ? 26 : 22, style: .continuous))
                .shadow(color: newLayout ? Theme.shadowSoft : .clear, radius: 10, y: 4)
        }
    }

    /// Kleiner Avatar des verknüpften Kontakts oben rechts.
    @ViewBuilder private var contactBadge: some View {
        if let c = entry.contact {
            ContactAvatar(contact: c, size: 24)
                .overlay(Circle().stroke(Theme.onMedia.opacity(0.7), lineWidth: 1.5))
                .padding(10)
        }
    }

    private func text(ink: Color, soft: Color) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 5) {
                Image(systemName: entry.type.icon)
                    .font(.footnote)
                Text(entry.type.label)
                    .font(.caption)
            }
            .foregroundStyle(soft)
            Text(entry.title)
                .font(.system(size: newLayout ? 17 : 14.5, weight: .semibold))
                .lineLimit(2)
                .foregroundStyle(ink)
                .padding(.top, 6)
            Spacer(minLength: 0)
            Text(entry.meta.components(separatedBy: " · ").dropFirst().joined(separator: " · "))
                .font(newLayout ? .system(size: 14) : .caption)
                .foregroundStyle(soft)
                .lineLimit(1)
        }
        .padding(newLayout ? 14 : 12)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
}

private struct OvFeedList: View {
    let entries: [OvEntry]
    /// Neues Layout: eine gruppierte Liste (ein Container, Trennlinien) statt einzelner Kacheln.
    var grouped = false
    var onOpen: (OvRef) -> Void = { _ in }

    var body: some View {
        if grouped {
            VStack(spacing: 0) {
                ForEach(Array(entries.enumerated()), id: \.element.id) { i, entry in
                    if i > 0 {
                        Rectangle().fill(Theme.hairline).frame(height: 1).padding(.leading, 68)
                    }
                    Button { onOpen(entry.ref) } label: { OvFeedRow(entry: entry, grouped: true) }
                        .buttonStyle(OvPressStyle(radius: 0))
                }
            }
            .background(Theme.surface, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
            .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
            .shadow(color: Theme.shadowSoft, radius: 10, y: 4)
        } else {
            // Jede Zeile eine eigene, gleich hohe Kachel (iOS-Listenstil), 8 pt Abstand.
            VStack(spacing: 8) {
                ForEach(entries) { entry in
                    Button { onOpen(entry.ref) } label: { OvFeedRow(entry: entry) }
                        .buttonStyle(OvPressStyle(radius: 22))
                }
            }
        }
    }
}

private struct OvFeedRow: View {
    let entry: OvEntry
    /// Zeile in der gruppierten Liste (neues Layout): Icon-Kachel, Titel, Untertitel, ohne eigene Fläche.
    var grouped = false

    /// Zeile liegt auf dem (abgedunkelten) Vorschaubild → Schrift und Icon `onMedia`.
    private var onImage: Bool { !grouped && entry.image != nil }

    /// Metazeile: Art · Angaben · Status · Zeit, getrennt mit „•“. Status steht hier als Text (keine Pille).
    private var metaLine: String {
        let base = entry.meta.components(separatedBy: " · ")
        // Gruppierte Liste: Art · Angabe · Zeit (Status entfällt, die Zeile bleibt einzeilig).
        let parts = (grouped ? Array(base.prefix(2)) : base) + (entry.when.isEmpty ? [] : [entry.when])
        return parts.joined(separator: grouped ? " · " : " • ")
    }

    var body: some View {
        if grouped { groupedBody } else { tileBody }
    }

    /// Links immer das Icon der Art, rechts (falls verknüpft) das Kontaktbild.
    private var groupedBody: some View {
        HStack(spacing: 14) {
            OvTypeIcon(icon: entry.type.icon, size: 38, radius: 12, onImage: false)
            VStack(alignment: .leading, spacing: 2) {
                Text(entry.title)
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(Theme.text)
                    .lineLimit(1)
                Text(metaLine)
                    .font(.system(size: 14))
                    .foregroundStyle(Theme.textMuted)
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if let c = entry.contact { ContactAvatar(contact: c, size: 30) }
        }
        .padding(.horizontal, 16).padding(.vertical, 14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
    }

    private var tileBody: some View {
        HStack(spacing: 14) {
            OvTypeIcon(icon: entry.type.icon, size: 34, radius: 11, onImage: onImage)
            VStack(alignment: .leading, spacing: 3) {
                Text(entry.title)
                    .font(.body.weight(.medium))
                    .foregroundStyle(onImage ? Theme.onMedia : Theme.text)
                    .lineLimit(1)
                Text(metaLine)
                    .font(.subheadline)
                    .foregroundStyle(onImage ? Theme.onMedia.opacity(0.8) : Theme.textSoft)
                    .lineLimit(1)
            }
            .mediaTextShadow(onImage)
            .frame(maxWidth: .infinity, alignment: .leading)
            if let c = entry.contact {
                ContactAvatar(contact: c, size: 30)
                    .overlay(Circle().stroke(Theme.onMedia.opacity(onImage ? 0.7 : 0), lineWidth: 1.5))
            }
        }
        .padding(.horizontal, 16)
        // Feste Höhe: alle Kacheln gleich groß, egal wie lang Titel oder Meta sind.
        .frame(maxWidth: .infinity, minHeight: 72, maxHeight: 72, alignment: .leading)
        .background {
            if let data = entry.image { ContactBackdrop(data: data, dim: 0.7) }
        }
        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(Theme.surface))
        .contentShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
    }
}

/// Icon der Eintragsart in einer kleinen Kachel. Ohne Bild: Fläche `fillMuted`, Icon `text`.
/// Auf einem Bild: Liquid Glass (dunkel erzwungen, damit es auf dem abgedunkelten Foto nicht hell wird), Icon `onMedia`.
private struct OvTypeIcon: View {
    let icon: String
    let size: CGFloat
    let radius: CGFloat
    let onImage: Bool

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        let glyph = Image(systemName: icon)
            .font(.system(size: size * 0.5))
            .frame(width: size, height: size)
        if onImage {
            glyph
                .foregroundStyle(Theme.onMedia)
                .glassEffect(.regular, in: shape)
                .environment(\.colorScheme, .dark)
        } else {
            glyph
                .foregroundStyle(Theme.text)
                .background(Theme.fillMuted, in: shape)
        }
    }
}

/// Leichtes Abdunkeln beim Drücken, für Kacheln mit voller Fläche.
private struct OvPressStyle: ButtonStyle {
    let radius: CGFloat

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .overlay {
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .fill(Theme.text.opacity(configuration.isPressed ? 0.08 : 0))
            }
            .contentShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
    }
}

private struct OvSectionTitle: View {
    @AppStorage("newLayout") private var newLayout = true
    let text: String

    init(_ text: String) { self.text = text }

    /// Luft im Textrahmen der 22-pt-Überschrift: über der Versalhöhe bzw. unter der Grundlinie (gemessen).
    static let capInset: CGFloat = 5.5
    static let baselineInset: CGFloat = 5

    var body: some View {
        Text(text)
            .font(.system(size: 22, weight: .semibold))
            .foregroundStyle(Theme.text)
            .padding(.horizontal, 2)
            .accessibilityAddTraits(.isHeader)
    }
}

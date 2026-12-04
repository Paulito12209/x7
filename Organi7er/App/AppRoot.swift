import SwiftUI
import SwiftData
import Contacts

/// Gerüst: Inhalt des gewählten Reiters, Composer und darunter die Icon-Navigation (BottomNav).
/// Kopfzeile (Titel + Glas-Pille oben rechts) zeichnet jeder Screen selbst über `ScreenHeader` (Core/ScreenHeader.swift).
struct AppRoot: View {
    @Environment(\.modelContext) private var context
    @State private var tab: AppTab = .overview
    @State private var showSettings = false
    /// Zählt hoch, wenn der aktive Reiter erneut getippt wird.
    @State private var reselectTick = 0
    @State private var search = SearchPull()
    /// Tag der Datumsleiste (neues Layout).
    @State private var dayNav = DayNav()
    @State private var splashDone = false
    @State private var keyboardVisible = false
    @State private var composerActive = false
    @AppStorage("composerType") private var composerType: String = EntryType.event.rawValue
    @State private var showDate = false
    @State private var draftDate: Date?
    @State private var draftHasTime = false
    /// Zuletzt gemessene Tastaturhöhe (inkl. unterem Sicherheitsbereich). Das Datum-Panel bekommt exakt diese Höhe.
    @State private var keyboardHeight: CGFloat = 300
    /// Kurz true beim Wechsel Datum-Panel → Tastatur, damit der Composer nicht zwischendurch nach unten fällt.
    @State private var holdOpen = false
    /// „Fertig“/„Entfernen“ im Panel: Tastatur zurückholen.
    @State private var keyboardTick = 0
    /// Neues Layout (Standard an): fester Kopf, Menü von links. Aus = bisheriges Layout.
    @AppStorage("newLayout") private var newLayout = true
    /// Menü offen (Übersicht ist um `menuFraction` nach rechts verschoben).
    @State private var menuOpen = false
    /// Menü ist eingehängt (während des Öffnens und bis die Schließen-Animation fertig ist).
    @State private var menuMounted = false
    /// Aufklapp-Panel des Chevron-Felds in der Icon-Leiste offen.
    @State private var moreOpen = false
    @State private var screenWidth: CGFloat = 393
    @State private var safeTop: CGFloat = 59
    private static let menuFraction: CGFloat = 0.82
    private var menuWidth: CGFloat { screenWidth * Self.menuFraction }

    /// Mindesthöhe des Datum-Panels (grafischer Kalender braucht mehr als die Tastatur).
    @State private var datePanelHeight: CGFloat = 424
    /// Höhe, auf der der Composer sitzt: Panel (mind. Tastaturhöhe) oder Tastatur.
    private var lift: CGFloat { showDate ? max(keyboardHeight, datePanelHeight) : keyboardHeight }
    /// Composer sitzt oberhalb von Tastatur bzw. Datum-Panel.
    private var raised: Bool { keyboardVisible || showDate || holdOpen }
    /// Unterer Sicherheitsbereich des Fensters. Wird einmal beim Erscheinen gelesen (`readSafeBottom`),
    /// nie während `body`: Das Fenster dort abzufragen erzeugt einen AttributeGraph-Zyklus und der Reiterwechsel hängt.
    @State private var safeBottom: CGFloat = 34
    private func readSafeBottom() {
        let insets = UIApplication.shared.connectedScenes.compactMap { ($0 as? UIWindowScene)?.keyWindow }.first?.safeAreaInsets
        safeBottom = insets?.bottom ?? 34
        safeTop = insets?.top ?? 59
    }

    private func openMenu() {
        menuMounted = true
        withAnimation(.timingCurve(0.2, 0.8, 0.2, 1, duration: 0.45)) { menuOpen = true }
    }

    private func closeMenu() {
        withAnimation(.timingCurve(0.2, 0.8, 0.2, 1, duration: 0.45)) { menuOpen = false }
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(520))
            if !menuOpen { menuMounted = false }
        }
    }

    var body: some View {
        ZStack(alignment: .topLeading) {
            if newLayout && menuMounted {
                SideMenuView(width: menuWidth, safeTop: safeTop, safeBottom: safeBottom,
                             current: tab,
                             select: { t in
                                 if tab == t { reselectTick &+= 1 } else { tab = t }
                                 closeMenu()
                             },
                             openSettings: { closeMenu(); showSettings = true })
                    .accessibilityHidden(!menuOpen)
                    .allowsHitTesting(menuOpen)
            }
            appBody
                .overlay {
                    // Offen: Backdrop über dem sichtbaren Streifen der Übersicht (liegt vor dem Clip, folgt also den Rundungen).
                    Theme.scrim
                        .ignoresSafeArea()
                        .opacity(menuOpen ? 1 : 0)
                        .allowsHitTesting(false)
                }
                .clipShape(AppClipShape(radius: menuOpen ? 36 : 0, top: safeTop, bottom: safeBottom))
                .overlay {
                    // Offen: Tipp auf die Übersicht oder Wischen nach links schließt das Menü.
                    if menuOpen {
                        Color.clear.contentShape(Rectangle())
                            .ignoresSafeArea()
                            .onTapGesture { closeMenu() }
                            .gesture(DragGesture(minimumDistance: 20).onEnded { if $0.translation.width < -40 { closeMenu() } })
                    }
                }
                .offset(x: menuOpen ? menuWidth : 0)
        }
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { screenWidth = $0 }
        .onChange(of: newLayout) { _, on in if !on { menuOpen = false; menuMounted = false } }
    }

    /// Neues Layout: Platz der früheren Datumsleiste unter dem Composer ist weg (Composer rückt nach unten, Kopf wächst).
    private var showTodayPill: Bool {
        newLayout && (tab == .overview || tab == .events) && !raised && !composerActive
            && !Calendar.current.isDateInToday(dayNav.day)
    }

    /// Neues Layout: Abstand Unterkante Composer → Geräterand, wie Apple es macht: mit Home-Indikator folgt er dem
    /// Rand-Inset (iPhone ohne Home-Taste: 34 pt Inset → 26 pt), ohne (iPhone SE) 16 pt.
    /// Neues Layout: Höhe des Glas-Unterbaus ab Geräterand = Randabstand + 52 pt Composer + 8 pt.
    static func composerAreaHeight(edge: CGFloat) -> CGFloat { edge + 52 + 8 }

    /// Neues Layout: zusätzlicher Seitenabstand der beiden äußeren Knöpfe. iPhone SE (375 pt breit) 0, bis iPhone 17 Pro
    /// (402 pt) linear auf 8 pt, bis Pro Max (440 pt) weiter auf 10 pt, darüber 10 pt.
    static func sideExtra(width w: CGFloat) -> CGFloat {
        if w <= 375 { return 0 }
        if w <= 402 { return 8 * (w - 375) / 27 }
        return min(10, 8 + 2 * (w - 402) / 38)
    }

    /// Neues Layout: Abstand Unterkante Icon-Leiste → Geräterand. iPhone SE 16 pt, mit Home-Indikator 20 pt
    /// (die Icons sitzen dann knapp über dem Indikator).
    private var navBottom: CGFloat { safeBottom > 0 ? max(safeBottom - 14, 16) : 16 }
    /// Neues Layout: Unterkante Composer → Geräterand = Randabstand + 40 pt Icon-Leiste + 8 pt.
    private var composerEdge: CGFloat { navBottom + NavIconRow.height + 8 }

    /// Deckkraft-Verlauf des Blur-Unterbaus (Maske, nur Alpha): Oberkante 0 %, auf Höhe des oberen Drittels der
    /// Composer-Zeile 50 %, am Geräterand 100 %.
    private var housingMask: LinearGradient {
        LinearGradient(stops: [
            .init(color: .black.opacity(0), location: 0),   // color-check: ok (Maske, nur Alpha)
            .init(color: .black.opacity(0.5), location: housingMid), // color-check: ok (Maske, nur Alpha)
            .init(color: .black, location: 1),              // color-check: ok (Maske, nur Alpha)
        ], startPoint: .top, endPoint: .bottom)
    }

    /// Lage des oberen Composer-Drittels im Unterbau (0 = Oberkante, 1 = Geräterand).
    private var housingMid: CGFloat { (8 + 52 / 3) / Self.composerAreaHeight(edge: composerEdge) }

    /// Die Übersicht samt Kopf, Composer und Navigation (wird beim Öffnen des Menüs als Ganzes verschoben).
    private var appBody: some View {
        ZStack {
            Theme.bg.ignoresSafeArea()
            Group {
                switch tab {
                case .overview: OverviewScreen(scrollToTopTick: reselectTick, openSearch: { search.open(byPull: false) }, openSettings: { showSettings = true })
                case .events: CalendarScreen(scrollToTopTick: reselectTick, openSearch: { search.open(byPull: false) }, openSettings: { showSettings = true })
                case .tasks: TasksScreen(scrollToTopTick: reselectTick, openSearch: { search.open(byPull: false) }, openSettings: { showSettings = true })
                case .notes: NotesScreen(scrollToTopTick: reselectTick, openSearch: { search.open(byPull: false) }, openSettings: { showSettings = true })
                case .contacts: ContactsScreen(scrollToTopTick: reselectTick, openSearch: { search.open(byPull: false) }, openSettings: { showSettings = true })
                }
            }
            .safeAreaPadding(.bottom, newLayout ? 72 + composerEdge - 22 : 72 + BottomNav.composerBottom - 30) // 30 = bisheriger Abstand Composer → Geräterand
        }
        .overlay(alignment: .leading) {
            // Neues Layout: vom linken Rand nach rechts wischen öffnet das Menü (auf allen Reiterseiten).
            if newLayout && !menuOpen {
                Color.clear
                    .frame(width: 22)
                    .contentShape(Rectangle())
                    .ignoresSafeArea()
                    .gesture(
                        DragGesture(minimumDistance: 12)
                            .onEnded { v in
                                if v.translation.width > 40 && abs(v.translation.width) > abs(v.translation.height) { openMenu() }
                            }
                    )
            }
        }
        .overlay(alignment: .top) {
            // Neues Layout: fester Kopf über dem Inhalt (Menü, x7 + Schalter bzw. Titel, Profil).
            if newLayout {
                NewHeaderBar(title: tab.title, openMenu: openMenu, openProfile: { showSettings = true })
            }
        }
        .overlay(alignment: .bottom) {
            // „Heute“-Pille: 12 pt über dem Glas-Unterbau des Composers, solange ein anderer Tag gewählt ist. Gleitet wie ein
            // Toast hinter den Unterbau nach unten weg (liegt unter dessen Overlay) und kommt auf demselben Weg zurück.
            ZStack {
                if showTodayPill {
                    TodayPill { dayNav.goToday() }
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                }
            }
            // Feld reicht von der Pillen-Oberkante bis zur Mitte des Composers und schneidet ab: Die Pille verschwindet hinter ihm.
            .frame(maxWidth: .infinity, minHeight: 40 + 12 + 8 + 26, maxHeight: 40 + 12 + 8 + 26, alignment: .top)
            .clipped()
            .padding(.bottom, composerEdge - safeBottom + 26)
            .animation(.smooth(duration: 0.35), value: showTodayPill)
        }
        .overlay(alignment: .bottom) {
            // Neues Layout: Blur-Unterbau (kein Liquid Glass) um Composer und Icon-Leiste, volle Breite bis zum Geräterand,
            // Oberkante 8 pt über dem Composer, Deckkraft-Verlauf von oben (0 %) nach unten (100 %, `housingMask`).
            // Bewusst leicht durchsichtig: Inhalt dahinter bleibt erahnbar, die Icons bleiben lesbar (Theme.bg 55 %).
            // Blendet aus, sobald Tastatur oder Datum-Panel den Composer anheben.
            if newLayout {
                ZStack {
                    Rectangle().fill(.ultraThinMaterial)
                    Theme.bg.opacity(0.55)
                }
                    .mask(housingMask)
                    .frame(height: Self.composerAreaHeight(edge: composerEdge))
                    .padding(.bottom, -safeBottom)
                    .opacity(raised || composerActive ? 0 : 1)
                    .allowsHitTesting(false)
                    .animation(.easeOut(duration: 0.15), value: raised || composerActive)
            }
        }
        .overlay(alignment: .bottom) {
            // Backdrop: deckt alles hinter dem Composer ab, sobald er angetippt wird. Tippen darauf schließt ihn.
            // Hell = heller Schleier, dunkel = Abdunklung (Stärke in Theme.scrim).
            Theme.scrim
                .ignoresSafeArea()
                .opacity(composerActive ? 1 : 0)
                .allowsHitTesting(composerActive)
                .onTapGesture { withAnimation(.easeOut(duration: 0.18)) { composerActive = false } }
        }
        .overlay(alignment: .bottom) {
            ComposerBar(type: tab.defaultEntry, onSubmit: { type, text in
                QuickCapture.save(type: type, text: text, in: context)
            }, onSubmitDetailed: { QuickCapture.save($0, in: context) },
               isActive: $composerActive, showDate: $showDate, date: $draftDate, hasTime: $draftHasTime, keyboardTick: keyboardTick,
               contactMode: tab == .contacts, onSubmitContact: { QuickCapture.saveContact(name: $0, in: context) },
               onSearch: { search.open(byPull: false) })
            .padding(.horizontal, 12 + (newLayout ? Self.sideExtra(width: screenWidth) : 0))
            .background(alignment: .top) { if !newLayout { ComposerFade(tab: tab, bottomDistance: BottomNav.composerBottom - 8) } }
            // Ohne Tastatur: negativer Wert rückt den Composer näher an den Geräterand.
            // Mit Tastatur oder Datum-Panel: 8 pt über deren Oberkante. Die Tastatur-Safe-Area wird ignoriert,
            // der Abstand kommt immer aus der gemerkten Höhe -> beim Umschalten kein Springen.
            .padding(.bottom, raised ? lift - safeBottom + 8 : (newLayout ? composerEdge : BottomNav.composerBottom - 8) - safeBottom)
            .animation(.smooth(duration: 0.25), value: raised)
            .animation(.smooth(duration: 0.35), value: lift)
        }
        .overlay(alignment: .bottom) {
            // Navigation: fest am unteren Rand, wandert nicht mit der Tastatur (liegt dahinter) und
            // blendet aus, sobald der Composer aktiv ist.
            Group {
                if newLayout {
                    // Neues Layout: reine Icons unter dem Composer, 8 pt darunter, `navBottom` über dem Geräterand.
                    NavIconRow(tab: $tab, moreOpen: $moreOpen, onReselect: { reselectTick &+= 1 },
                               onSearch: { search.open(byPull: false) })
                        .padding(.horizontal, 12 + Self.sideExtra(width: screenWidth))
                        .padding(.bottom, navBottom - safeBottom)
                } else {
                    BottomNav(tab: $tab, openSettings: { showSettings = true }, onReselect: { reselectTick &+= 1 })
                        .padding(.bottom, BottomNav.bottomGap - safeBottom)
                }
            }
            .opacity(raised || composerActive ? 0 : 1)
            .allowsHitTesting(!(raised || composerActive))
            .animation(.easeOut(duration: 0.15), value: raised || composerActive)
        }
        .overlay(alignment: .bottomLeading) {
            // Aufklapp-Panel des Chevron-Felds (Kontakte, Notizen): Unterkante = Unterkante der Icon-Leiste, links bündig.
            // Tippen daneben schließt es.
            if newLayout && moreOpen {
                ZStack(alignment: .bottomLeading) {
                    Color.clear.contentShape(Rectangle()).ignoresSafeArea()
                        .onTapGesture { withAnimation(.smooth(duration: 0.25)) { moreOpen = false } }
                    MoreNavPanel(current: tab) { t in
                        if tab == t { reselectTick &+= 1 } else { tab = t }
                        withAnimation(.smooth(duration: 0.25)) { moreOpen = false }
                    }
                    .frame(width: min(260, screenWidth * 0.66))
                    .padding(.leading, 12 + Self.sideExtra(width: screenWidth))
                    .padding(.bottom, navBottom - safeBottom)
                    .transition(.scale(scale: 0.85, anchor: .bottom).combined(with: .opacity))
                }
            }
        }
        .onChange(of: raised || composerActive) { _, busy in if busy { moreOpen = false } }
        .overlay(alignment: .topTrailing) {
            // Edge-Picker am rechten Rand (Tag wählen), nur wo ein Tag gewählt wird (Übersicht, Termine).
            // Feste Lage für alle Geräte: Unterkante dort, wo die untere rechte Rundung des Hero beginnt.
            if newLayout && (tab == .overview || tab == .events) {
                DayEdgePicker()
                    .padding(.top, DayEdgePicker.top)
                    .opacity(raised || composerActive ? 0 : 1)
                    .allowsHitTesting(!(raised || composerActive))
                    .animation(.easeOut(duration: 0.15), value: raised || composerActive)
            }
        }
        .overlay(alignment: .bottom) {
            // Datum-Panel (über dem Composer-Unterbau): nimmt genau den Platz der Tastatur ein (gleiche Höhe, ganz unten).
            if showDate {
                ComposerDatePanel(date: $draftDate, hasTime: $draftHasTime, contentHeight: $datePanelHeight, withTime: composerType != EntryType.task.rawValue, tint: tab.tint,
                                  onRemove: { draftDate = nil; draftHasTime = false; keyboardTick += 1 },
                                  onDone: { keyboardTick += 1 })
                    .frame(height: max(keyboardHeight, datePanelHeight))
                    .padding(.bottom, -safeBottom) // Unterkante = Geräterand, Höhe = Tastaturhöhe
                    .animation(.smooth(duration: 0.35), value: datePanelHeight)
                    .transition(.move(edge: .bottom))
            }
        }
        .ignoresSafeArea(.keyboard) // Abstand zur Tastatur/zum Panel regeln wir selbst (siehe oben)
        // Such-Overlay: wächst aus der Such-Pille. Liegt über allem außer Splash (PLAN-SUCHE.md).
        .overlay { SearchOverlay() }
        .overlay { if !splashDone { SplashView { splashDone = true } } }
        .sheet(isPresented: $showSettings) { SettingsScreen().appAppearance() }
        .environment(search)
        .environment(dayNav)
        .onChange(of: composerActive || keyboardVisible || showDate, initial: true) { _, busy in
            search.enabled = !busy   // Ziehen nur, wenn kein Composer, keine Tastatur, kein Datum-Panel offen
        }
        .onChange(of: tab) { _, _ in
            search.progress = 0
            search.headerPin = 0
            search.headerCollapsed = false
        }
        .onAppear(perform: readSafeBottom)
        .task {
            SampleData.seedIfNeeded(context)
            ContactImport.sync(context) // nur mit Kontaktfreigabe, fragt nie selbst nach
            BirthdaySync.run(context)   // Geburtstage der Kontakte als Termine, vergangene aufs nächste Jahr
        }
        .onReceive(NotificationCenter.default.publisher(for: .CNContactStoreDidChange)) { _ in
            ContactImport.sync(context)
            BirthdaySync.run(context)
        }
        .animation(.smooth(duration: 0.25), value: showDate)
        .onChange(of: showDate) { _, new in
            // Panel → Tastatur: Composer kurz oben halten, bis keyboardWillShow eintrifft.
            if !new && composerActive {
                holdOpen = true
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { holdOpen = false }
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillShowNotification)) { n in
            let wasVisible = keyboardVisible
            keyboardVisible = true
            remember(n, ignoringBarGrowth: wasVisible)
        }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillChangeFrameNotification)) { remember($0, ignoringBarGrowth: keyboardVisible) }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillHideNotification)) { _ in keyboardVisible = false }
    }
}

/// Rechteck mit runden Ecken, oben und unten um den Sicherheitsbereich erweitert: Die verschobene Übersicht bleibt bis an den
/// Bildschirmrand sichtbar. Ruhe: Radius 0 (kein Beschnitt).
private struct AppClipShape: Shape {
    var radius: CGFloat
    let top: CGFloat
    let bottom: CGFloat

    var animatableData: CGFloat {
        get { radius }
        set { radius = newValue }
    }

    func path(in rect: CGRect) -> Path {
        let big = CGRect(x: rect.minX, y: rect.minY - top, width: rect.width, height: rect.height + top + bottom)
        return RoundedRectangle(cornerRadius: radius, style: .continuous).path(in: big)
    }
}

extension AppRoot {
    /// Merkt sich die Tastaturhöhe (nur wenn die Tastatur sichtbar ist).
    fileprivate func remember(_ n: Notification, ignoringBarGrowth: Bool) {
        guard let end = n.userInfo?[UIResponder.keyboardFrameEndUserInfoKey] as? CGRect else { return }
        let screen = UIScreen.main.bounds.height
        guard end.height > 100, end.minY < screen else { return }
        // Sobald Text im Feld steht, meldet iOS die Tastatur ~27 pt höher: Es reserviert Platz für die
        // (bei uns ausgeblendete) Vorschlagsleiste, die Tasten bleiben aber an derselben Stelle.
        // Diesen kleinen Sprung nach oben ignorieren, sonst wächst der Abstand zum Composer über 8 pt.
        let growth = end.height - keyboardHeight
        if ignoringBarGrowth, growth > 0, growth <= 40 { return }
        keyboardHeight = end.height
    }
}

/// Composer-Container hinter dem Composer, zwei Ebenen übereinander:
/// 1. Container (Blur, ohne Farbe): weicher Verlauf (Ease-Kurve, am Ende waagerecht, kein Knick) von 0 % an der
///    Oberkante des Composers bis 95 % an seiner Unterkante, darunter 95 % bis zum Geräterand.
/// 2. Farb-Wrapper (darüber, unter dem Composer): beginnt in der Mitte des Composers, volle Breite, bis zum Geräterand;
///    Verlauf der Reiterfarbe (`tab.pair.fill`: Übersicht Dunkel-Silber, Termine Navy …) von 0 % auf 40 %.
struct ComposerFade: View {
    var tab: AppTab
    /// Abstand Unterkante Composer-Rahmen → Geräterand (in Ruhe), damit die Endwerte genau am Geräterand erreicht werden.
    var bottomDistance: CGFloat

    // Stellschrauben
    /// Blur-Deckkraft am Geräterand.
    private let bottomOpacity: Double = 0.95
    /// Deckkraft der Reiterfarbe am Geräterand (oben im Wrapper 0 %).
    private let colorOpacity: Double = 0.4
    /// Dauer der Farbüberblendung beim Reiterwechsel (Sekunden).
    private let colorFadeDuration: Double = 0.3
    /// Sicherheitsverlängerung unter den Geräterand (z. B. beim Hochfahren mit der Tastatur).
    private let overshoot: CGFloat = 200

    private var blurLayer: some View {
        ZStack {
            Rectangle().fill(.ultraThinMaterial)
            Theme.bg.opacity(0.85)
        }
    }

    /// Weiche Verläufe: mehrere Stopps auf einer Smoothstep-Kurve statt linear.
    private func eased(_ top: Double, _ end: Double) -> [Gradient.Stop] {
        (0...8).map { i in
            let t = Double(i) / 8
            let k = t * t * (3 - 2 * t)
            return .init(color: .black.opacity(top + (end - top) * k), location: t) // color-check: ok (Maske, nur Alpha)
        }
    }

    var body: some View {
        let fill = tab.pair.fill
        GeometryReader { geo in
            let h = geo.size.height
            let wrapperHeight = h / 2 + bottomDistance
            ZStack(alignment: .top) {
                // 1. Container: ein weicher Verlauf über die Composer-Höhe (0 % → 95 %, ohne Knick am Ende) …
                blurLayer
                    .mask(LinearGradient(stops: eased(0, bottomOpacity), startPoint: .top, endPoint: .bottom))
                    .frame(height: h)
                // … und darunter 95 % bis unter den Geräterand.
                blurLayer.opacity(bottomOpacity)
                    .frame(height: bottomDistance + overshoot)
                    .offset(y: h)
                // 2. Farb-Wrapper: ab Composer-Mitte, 0 % → 40 % am Geräterand, darunter 40 %.
                VStack(spacing: 0) {
                    Rectangle().fill(fill.opacity(colorOpacity))
                        .mask(LinearGradient(stops: eased(0, 1), startPoint: .top, endPoint: .bottom))
                        .frame(height: wrapperHeight)
                    fill.opacity(colorOpacity).frame(height: overshoot)
                }
                .offset(y: h / 2)
            }
        }
        .animation(.easeInOut(duration: colorFadeDuration), value: tab)
        .allowsHitTesting(false)
    }
}

enum QuickCapture {
    static func save(_ d: ComposerDraft, in context: ModelContext) {
        let t = d.title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.isEmpty else { return }
        let photo = d.photos.first?.jpegData(compressionQuality: 0.8)
        switch d.type {
        case .event:
            let e = Event(title: t, start: d.date, status: d.date == nil ? .draft : .active)
            e.note = d.details; e.link = d.link; e.imageData = photo
            e.allDay = d.date != nil && !d.hasTime
            e.contact = d.contact
            if d.contact?.birthday != nil, ContactMatcher.mentionsBirthday(t) { e.isBirthday = true }
            context.insert(e)
        case .task:
            let task = TaskItem(title: t, dueAt: d.date, status: d.date == nil ? .draft : .active)
            task.note = d.details
            task.contact = d.contact
            context.insert(task)
        case .note:
            let n = Note(title: t, body: d.details)
            n.imageData = d.photos.compactMap { $0.jpegData(compressionQuality: 0.8) }
            n.contact = d.contact
            context.insert(n)
        }
    }

    /// Legt einen Kontakt mit dem Namen an (Reihenfolge der Farbe wie bisher nach Anzahl).
    static func saveContact(name: String, in context: ModelContext) {
        let n = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !n.isEmpty else { return }
        let count = (try? context.fetchCount(FetchDescriptor<Contact>())) ?? 0
        let c = Contact(name: n)
        c.colorHex = Contact.palette[count % Contact.palette.count]
        context.insert(c)
    }

    static func save(type: EntryType, text: String, in context: ModelContext) {
        let t = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.isEmpty else { return }
        switch type {
        case .event: context.insert(Event(title: t, status: .draft))
        case .task: context.insert(TaskItem(title: t, status: .draft))
        case .note: context.insert(Note(title: t))
        }
    }
}

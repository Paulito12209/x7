import SwiftUI

/// Kopf wie in der Android-App: oben Logo "7" links, rechts Such-Pille und Einstellungs-Knopf (beide Liquid Glass),
/// darunter groß der Seitentitel, optional mit kleiner Zeile (eyebrow) darüber.
struct ScreenHeader<Eyebrow: View, TitleTrailing: View>: View {
    let title: String
    var openSearch: () -> Void = {}
    var openSettings: () -> Void = {}
    @ViewBuilder var eyebrow: () -> Eyebrow
    /// Rechts auf Höhe des Titels (z. B. Jahr, Sortieren). Standard: nichts.
    @ViewBuilder var titleTrailing: () -> TitleTrailing

    /// Abstand Kopfzeile → Titel (ohne Eyebrow), global gleich.
    static var titleGap: CGFloat { 36 }

    @Environment(SearchPull.self) private var search
    /// Neues Layout (Standard an). Aus = bisheriger Kopf mit Logo-Kachel, Such-Pille und Profil.
    @AppStorage("newLayout") private var newLayout = true
    /// Breite der Such-Pille, damit die Silber-Füllung von rechts genau passt.
    @State private var pillWidth: CGFloat = 0

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            if newLayout {
                // Neues Layout: Der Kopf (Menü, x7 + Schalter, Profil) ist fest und liegt in AppRoot (NewHeaderBar).
                // Hier bleibt nur der Platz der bisherigen Kopfzeile frei, damit der Titel an gleicher Stelle steht.
                Color.clear.frame(height: 40).accessibilityHidden(true) // Titelzeile beginnt 28 pt unter der Kopfzeile (8 + 40 + 4 + 24 = 76 ab Safe Area, Kopfzeile endet bei 48)
            } else {
                topRow
            }
            // Mit Eyebrow (z. B. Monat im Kalender) bleibt der alte Abstand, sonst überall 36 pt.
            let hasEyebrow = Eyebrow.self != EmptyView.self
            if hasEyebrow { eyebrow().padding(.top, 14) }
            HStack(alignment: .firstTextBaseline, spacing: 12) {
                Text(title)
                    .font(.system(size: 36, weight: .semibold)).tracking(-1.26)
                    .foregroundStyle(Theme.text)
                Spacer(minLength: 0)
                titleTrailing()
            }
            .padding(.top, hasEyebrow ? 14 : (newLayout ? 24 : Self.titleGap)) // neues Layout: 4 + 24 = 28 pt unter dem Kopf
        }
        .padding(.horizontal, Theme.margin).padding(.top, 8)
    }
}

extension ScreenHeader {
    /// Bisherige Kopfzeile: Logo-Kachel links, rechts Such-Pille und Profil (Liquid Glass).
    fileprivate var topRow: some View {
            HStack(spacing: 8) {
                LogoTile()
                Spacer()
                GlassEffectContainer(spacing: 8) {
                    HStack(spacing: 8) {
                        Button(action: openSearch) {
                            searchPillLabel
                                .foregroundStyle(Theme.textMuted)
                                // Silber von rechts nach links, weiche Kante.
                                .background {
                                    Capsule().fill(Theme.fillSearchPull)
                                        .mask(alignment: .trailing) { fillMask }
                                }
                                // Schrift wird dort dunkel, wo das Silber schon ist (gleiche Maske).
                                .overlay {
                                    searchPillLabel
                                        .foregroundStyle(Theme.onFillSearchPull)
                                        .mask(alignment: .trailing) { fillMask }
                                }
                                .opacity(search.pillLabelVisible ? 1 : 0)
                                // Glas direkt auf dem Inhalt: Schrift und Silber liegen scharf über dem Glas.
                                .glassEffect(.regular.interactive(), in: .capsule)
                                // Voll gezogen: kleiner, weicher Ruck als Bestätigung.
                                .scaleEffect(search.progress >= 1 ? 1.04 : 1)
                                .animation(.spring(duration: 0.3, bounce: 0.35), value: search.progress >= 1)
                                .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { pillWidth = $0 }
                                .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { search.pillFrame = $0 }
                        }
                        .buttonStyle(.plain)
                        HeaderProfileAvatar()
                    }
                }
            }
            // Beim Ziehen oben stehen bleiben: Inhalt wandert nach unten, die Kopfzeile nicht (PLAN-SUCHE.md).
            .offset(y: -search.headerPin)
            .zIndex(1)
    }
}

extension ScreenHeader {
    /// Inhalt der Pille (Lupe + „Suchen“), in Endgröße. Farbe setzt der Aufrufer.
    fileprivate var searchPillLabel: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass").font(.system(size: 16, weight: .medium))
            Text("Suchen").font(.system(size: 15))
        }
        .padding(.leading, 14).padding(.trailing, 24).frame(height: 42)
    }

    /// Maske der Silber-Füllung: wächst von rechts (`search.progress`, 0 … 1) und läuft links
    /// über `feather` pt weich aus, damit Fläche und Schriftfarbe nicht hart umspringen.
    fileprivate var fillMask: some View {
        let feather: CGFloat = 16
        return HStack(spacing: 0) {
            LinearGradient(colors: [.clear, .black], startPoint: .leading, endPoint: .trailing) // color-check: ok (Maske, nur Alpha)
                .frame(width: feather)
            Rectangle().frame(width: pillWidth * search.progress)
        }
        .frame(height: 42)
        // Ganz am Anfang die weiche Kante mit einblenden, sonst erscheint sie schlagartig.
        .opacity(min(1, search.progress * 8))
    }
}

/// Profilbild als Kreis 42×42 rechts neben der Such-Pille. Ohne Bild: Initiale des Namens, sonst Personen-Symbol.
private struct HeaderProfileAvatar: View {
    @AppStorage("profileImage") private var profileImage = Data()
    @AppStorage("profileName") private var profileName = ""

    var body: some View {
        Group {
            if let ui = ImageCache.image(profileImage) {
                Image(uiImage: ui).resizable().scaledToFill()
            } else {
                ZStack {
                    Theme.fillMuted
                    if let initial = profileName.trimmingCharacters(in: .whitespacesAndNewlines).first {
                        Text(String(initial).uppercased()).font(.system(size: 17, weight: .semibold))
                    } else {
                        Image(systemName: "person.fill").font(.system(size: 17, weight: .medium))
                    }
                }
                .foregroundStyle(Theme.onFillMuted)
            }
        }
        .frame(width: 42, height: 42)
        .clipShape(Circle())
        .overlay(Circle().strokeBorder(Theme.hairline, lineWidth: 1))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Profil")
    }
}

extension ScreenHeader where Eyebrow == EmptyView, TitleTrailing == EmptyView {
    init(title: String, openSearch: @escaping () -> Void = {}, openSettings: @escaping () -> Void = {}, onNew: (() -> Void)? = nil) {
        self.init(title: title, openSearch: openSearch, openSettings: openSettings, eyebrow: { EmptyView() }, titleTrailing: { EmptyView() })
    }
}

extension ScreenHeader where TitleTrailing == EmptyView {
    init(title: String, openSearch: @escaping () -> Void = {}, openSettings: @escaping () -> Void = {}, @ViewBuilder eyebrow: @escaping () -> Eyebrow) {
        self.init(title: title, openSearch: openSearch, openSettings: openSettings, eyebrow: eyebrow, titleTrailing: { EmptyView() })
    }
}

extension ScreenHeader where Eyebrow == EmptyView {
    /// Mit Inhalt rechts neben dem Titel; Aufruf mit Label: `ScreenHeader(title:…, titleTrailing: { … })`.
    init(title: String, openSearch: @escaping () -> Void = {}, openSettings: @escaping () -> Void = {}, @ViewBuilder titleTrailing: @escaping () -> TitleTrailing) {
        self.init(title: title, openSearch: openSearch, openSettings: openSettings, eyebrow: { EmptyView() }, titleTrailing: titleTrailing)
    }
}

/// Signal „aktiven Reiter erneut getippt“. Liegt in `AppRoot` im Environment; jede Seite beobachtet es direkt
/// (Observation statt Parameter, damit das Signal auch ankommt, wenn SwiftUI den Screen-Body nicht neu auswertet).
@Observable final class TabReselect {
    private(set) var tick = 0
    func fire() { tick &+= 1 }
}

/// Scrollt die ScrollView weich nach oben, sobald der aktive Reiter erneut getippt wird.
private struct ScrollToTopOnReselect: ViewModifier {
    @Environment(TabReselect.self) private var reselect
    @State private var position = ScrollPosition(edge: .top)

    func body(content: Content) -> some View {
        content
            .scrollPosition($position)
            .onChange(of: reselect.tick) { _, _ in
                withAnimation(.smooth) { position.scrollTo(edge: .top) }
            }
    }
}

extension View {
    func scrollsToTopOnReselect() -> some View { modifier(ScrollToTopOnReselect()) }
}

extension View {
    /// Bleibt beim Hochscrollen direkt unter der festen Kopfzeile stehen (neues Layout, Kopfzeile endet 48 pt unter
    /// der Safe Area = Oberkante der ScrollView). Der Inhalt darunter läuft unter dem Element hindurch: Es bekommt
    /// dieselbe Fläche wie die eingeklappte Kopfzeile (Blur + `bg` zu 80 %), über die volle Breite, sobald es andockt.
    /// Nur in einer vertikalen ScrollView verwenden, deren Oberkante an der Safe Area liegt.
    func stickyBelowHeader(top: CGFloat = 48, bleed: CGFloat = Theme.margin) -> some View {
        self
            .padding(.bottom, 8)
            .background {
                ZStack {
                    Rectangle().fill(.ultraThinMaterial)
                    Theme.bg.opacity(0.8)
                }
                .padding(.horizontal, -bleed)
                // Fläche erst beim Andocken einblenden (über 8 pt): Im Dunkelmodus ist der Blur heller als `bg`
                // und stünde sonst als Streifen im Inhalt.
                .visualEffect { content, proxy in
                    content.opacity(min(1, max(0, (top + 8 - proxy.frame(in: .scrollView).minY) / 8)))
                }
                .allowsHitTesting(false)
            }
            .padding(.bottom, -8)
            .visualEffect { content, proxy in
                content.offset(y: max(0, top - proxy.frame(in: .scrollView).minY))
            }
            .zIndex(1)
    }
}

/// Gemeinsamer Aufbau der Reiterseiten (Termine, Aufgaben, Notizen, Kontakte): eine ScrollView, die mit dem großen
/// Titel (`ScreenHeader`) beginnt. Der Titel scrollt mit dem Inhalt weg; ab 40 pt zeigt die feste Kopfzeile den Titel
/// (kein doppelter Titel). Elemente, die unter der Kopfzeile stehen bleiben sollen: `.stickyBelowHeader()`.
/// Enthält Ziehen zum Suchen, Scrollen nach oben bei erneutem Reitertipp und die Mindesthöhe, damit der Titel auch
/// bei kurzem Inhalt wegscrollen kann (sonst federt der Inhalt zurück und der Titel bleibt stehen).
struct TitledScrollScreen<TitleTrailing: View, Content: View>: View {
    let title: String
    var openSearch: () -> Void = {}
    var openSettings: () -> Void = {}
    @ViewBuilder var titleTrailing: () -> TitleTrailing
    @ViewBuilder var content: () -> Content

    /// Titelblock im neuen Layout (8 + 40 + 4 + 24 + ~43 pt) minus Kopfzeile (48 pt) plus Abstand zum Inhalt (14 pt).
    private static var collapseDistance: CGFloat { 86 }
    @State private var containerHeight: CGFloat = 0

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                ScreenHeader(title: title, openSearch: openSearch, openSettings: openSettings, titleTrailing: titleTrailing)
                content()
            }
            // Natürliche Höhe behalten, damit flexible Kinder (Karten) nicht auf die Mindesthöhe gestreckt werden.
            .fixedSize(horizontal: false, vertical: true)
            .frame(minHeight: containerHeight > 0 ? containerHeight + Self.collapseDistance : 0, alignment: .top)
        }
        // Gemessen (iPhone SE): Scrollweg = Inhaltshöhe − Containerhöhe; die Insets verlängern ihn hier nicht.
        .onScrollGeometryChange(for: CGFloat.self) { $0.containerSize.height } action: { _, h in containerHeight = h }
        .scrollIndicators(.hidden)
        .pullToSearch()
        .scrollsToTopOnReselect()
    }
}

extension TitledScrollScreen where TitleTrailing == EmptyView {
    init(title: String, openSearch: @escaping () -> Void = {}, openSettings: @escaping () -> Void = {},
         @ViewBuilder content: @escaping () -> Content) {
        self.init(title: title, openSearch: openSearch, openSettings: openSettings, titleTrailing: { EmptyView() }, content: content)
    }
}

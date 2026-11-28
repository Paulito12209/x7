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
    static var titleGap: CGFloat { 28 }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 8) {
                LogoTile()
                Spacer()
                GlassEffectContainer(spacing: 8) {
                    HStack(spacing: 8) {
                        Button(action: openSearch) {
                            HStack(spacing: 8) {
                                Image(systemName: "magnifyingglass").font(.system(size: 16, weight: .medium))
                                Text("Suchen").font(.system(size: 15))
                            }
                            .foregroundStyle(Theme.textMuted)
                            .padding(.leading, 14).padding(.trailing, 24).frame(height: 42)
                        }
                        .glassEffect(.regular.interactive(), in: .capsule)
                        HeaderProfileAvatar()
                    }
                }
            }
            // Mit Eyebrow (z. B. Monat im Kalender) bleibt der alte Abstand, sonst überall 28 pt.
            let hasEyebrow = Eyebrow.self != EmptyView.self
            if hasEyebrow { eyebrow().padding(.top, 14) }
            HStack(alignment: .firstTextBaseline, spacing: 12) {
                Text(title)
                    .font(.system(size: 40, weight: .semibold)).tracking(-1.4)
                    .foregroundStyle(Theme.text)
                Spacer(minLength: 0)
                titleTrailing()
            }
            .padding(.top, hasEyebrow ? 14 : Self.titleGap)
        }
        .padding(.horizontal, Theme.margin).padding(.top, 8)
    }
}

/// Profilbild als Kreis 42×42 rechts neben der Such-Pille. Ohne Bild: Initiale des Namens, sonst Personen-Symbol.
private struct HeaderProfileAvatar: View {
    @AppStorage("profileImage") private var profileImage = Data()
    @AppStorage("profileName") private var profileName = ""

    var body: some View {
        Group {
            if !profileImage.isEmpty, let ui = UIImage(data: profileImage) {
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

/// Scrollt die ScrollView weich nach oben, sobald `tick` sich ändert (erneuter Tipp auf den aktiven Reiter).
private struct ScrollToTopOnTick: ViewModifier {
    let tick: Int
    @State private var position = ScrollPosition(edge: .top)

    func body(content: Content) -> some View {
        content
            .scrollPosition($position)
            .onChange(of: tick) { _, _ in
                withAnimation(.smooth) { position.scrollTo(edge: .top) }
            }
    }
}

extension View {
    func scrollsToTop(on tick: Int) -> some View { modifier(ScrollToTopOnTick(tick: tick)) }
}

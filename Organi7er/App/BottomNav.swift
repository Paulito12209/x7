import SwiftUI

/// Neues Layout: Navigation als reine Icons unter dem Composer, auf dem Blur-Unterbau (AppRoot).
/// Von links: Übersicht, Termine, Aufgaben, Chevron-Feld (Kontakte, Notizen → `MoreNavPanel`), Suche.
/// Icons 20 pt, Trefferfläche 40 pt hoch, Felder 44 pt breit. Keine Kapsel: aktiv `text` (semibold),
/// inaktiv `navInactive` direkt auf dem Blur (Regel 3 in CLAUDE.md; reine Icons ≥ 3 : 1).
struct NavIconRow: View {
    @Binding var tab: AppTab
    @Binding var moreOpen: Bool
    var onReselect: () -> Void = {}
    var onSearch: () -> Void = {}

    static let height: CGFloat = 40
    static let iconSize: CGFloat = 20
    static let slotWidth: CGFloat = 44
    /// Reiter im Chevron-Feld.
    static let more: [AppTab] = [.contacts, .notes]

    @Environment(SearchPull.self) private var search
    @State private var haptic = 0

    var body: some View {
        // Space-between: Felder fix 44 pt breit, gleich verteilt. Äußere Icon-Kanten 40 pt vom Geräterand
        // (AppRoot.navSideInset 28 + (44 − 20) / 2).
        HStack(spacing: 0) {
            item(.overview)
            Spacer(minLength: 0)
            item(.events)
            Spacer(minLength: 0)
            item(.tasks)
            Spacer(minLength: 0)
            moreItem
            Spacer(minLength: 0)
            searchItem
        }
        .frame(height: Self.height)
        .sensoryFeedback(.selection, trigger: haptic)
    }

    /// Feld mit Kapsel, wenn aktiv.
    private func slot<Label: View>(active: Bool, @ViewBuilder label: () -> Label) -> some View {
        label()
            .foregroundStyle(active ? Theme.text : Theme.navInactive)
            .frame(width: Self.slotWidth, height: Self.height)
            .contentShape(Rectangle())
    }

    private func glyph(_ name: String, active: Bool) -> some View {
        Image(systemName: name)
            .font(.system(size: Self.iconSize, weight: active ? .semibold : .regular))
    }

    private func item(_ t: AppTab) -> some View {
        let active = tab == t
        return Button {
            haptic &+= 1
            moreOpen = false
            if active { onReselect() } else { tab = t }
        } label: {
            slot(active: active) { glyph(active ? t.iconFilled : t.icon, active: active) }
        }
        .buttonStyle(.plain)
        .accessibilityLabel(t.title)
        .accessibilityAddTraits(active ? .isSelected : [])
    }

    /// Chevron-Feld: ohne Auswahl nur das Chevron, mit Kontakte/Notizen deren Icon + kleines Chevron in der Kapsel.
    private var moreItem: some View {
        let active = Self.more.contains(tab)
        return Button {
            haptic &+= 1
            withAnimation(.smooth(duration: 0.3)) { moreOpen.toggle() }
        } label: {
            slot(active: active) {
                if active {
                    HStack(spacing: 6) {
                        glyph(tab.iconFilled, active: true)
                        Image(systemName: "chevron.up.chevron.down").font(.system(size: 11, weight: .semibold))
                    }
                } else {
                    glyph("chevron.up.chevron.down", active: false)
                }
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Weitere Bereiche")
        .accessibilityValue(active ? tab.title : "")
    }

    private var searchItem: some View {
        Button {
            haptic &+= 1
            moreOpen = false
            onSearch()
        } label: {
            slot(active: false) { glyph("magnifyingglass", active: false) }
        }
        .buttonStyle(.plain)
        .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { search.pillFrame = $0 }
        .accessibilityLabel("Suchen")
    }
}

/// Aufklapp-Panel des Chevron-Felds (Kontakte, Notizen): Karte `surface` mit Zeilen, gewählte Zeile als Kapsel
/// `fillMuted`. Schrift `onSurface` bzw. `onFillMuted`.
struct MoreNavPanel: View {
    var current: AppTab
    var select: (AppTab) -> Void

    var body: some View {
        VStack(spacing: 4) {
            ForEach(NavIconRow.more) { t in
                let active = current == t
                Button { select(t) } label: {
                    HStack(spacing: 14) {
                        Image(systemName: active ? t.iconFilled : t.icon)
                            .font(.system(size: 20, weight: .regular))
                            .frame(width: 24)
                        Text(t.title).font(.system(size: 17, weight: .medium))
                        Spacer(minLength: 0)
                    }
                    .foregroundStyle(active ? Theme.onFillMuted : Theme.onSurface)
                    .padding(.horizontal, 14)
                    .frame(height: 48)
                    .background { if active { Capsule().fill(Theme.fillMuted) } }
                    .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(active ? .isSelected : [])
            }
        }
        .padding(8)
        .background {
            RoundedRectangle(cornerRadius: 28, style: .continuous)
                .fill(Theme.surface)
                .overlay { RoundedRectangle(cornerRadius: 28, style: .continuous).stroke(Theme.hairline, lineWidth: 1) }
                .shadow(color: Theme.shadow, radius: 20, y: 6)
        }
    }
}

/// Untere Navigation (bisheriges Layout): vier reine Icons ohne eigene Fläche, direkt auf dem weichen Unterbau (`ComposerFade`).
/// Von links: Übersicht, Kalender, Chevron (Menü mit Aufgaben, Notizen, Kontakte), Einstellungen.
/// Die Icons liegen auf dem Composer-Container (Blur 95 % auf Theme.bg) mit 60 % Reiterfarbe darüber:
/// aktiv `Theme.text`, inaktiv `Theme.textMuted`. Kontrast (WCAG) am Geräterand, schwächster Reiter:
///   dunkel: text ≥ 6,1 : 1, textMuted ≥ 3,6 : 1 (Notizen/Gold)
///   hell:   text ≥ 6,1 : 1, textMuted ≥ 3,0 : 1 (Übersicht/Silber)
/// Reine Icons brauchen ≥ 3 : 1. textSoft wäre zu schwach (dunkel Gold 2,3, hell Silber 1,8).
struct BottomNav: View {
    @Binding var tab: AppTab
    var openSettings: () -> Void
    /// Wird aufgerufen, wenn der bereits aktive Reiter erneut getippt wird (Screen scrollt nach oben).
    var onReselect: () -> Void = {}

    /// Reiter, die im Chevron-Menü liegen.
    static let more: [AppTab] = [.tasks, .notes, .contacts]

    /// Maße: Symbolzeile 44 pt hoch, 24 pt bis zum Geräterand, 20 pt bis zur Unterkante des Composers.
    static let iconHeight: CGFloat = 44
    static let bottomGap: CGFloat = 24
    static let composerGap: CGFloat = 20
    /// Abstand Geräterand → Unterkante des Composers.
    static var composerBottom: CGFloat { bottomGap + iconHeight + composerGap }

    @State private var haptic = 0

    var body: some View {
        HStack(spacing: 0) {
            tabButton(.overview, label: "Übersicht")
            tabButton(.events, label: "Kalender")
            moreMenu
            Button(action: { haptic &+= 1; openSettings() }) {
                icon("gearshape", active: false)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Einstellungen")
        }
        .padding(.horizontal, 12)
        .frame(height: Self.iconHeight)
        .sensoryFeedback(.selection, trigger: haptic)
    }

    private func icon(_ name: String, active: Bool) -> some View {
        Image(systemName: name)
            .font(.system(size: 22, weight: active ? .semibold : .regular))
            .foregroundStyle(active ? Theme.text : Theme.textMuted)
            .frame(maxWidth: .infinity, minHeight: Self.iconHeight)
            .contentShape(Rectangle())
    }

    private func tabButton(_ t: AppTab, label: String) -> some View {
        let active = tab == t
        return Button {
            haptic &+= 1
            if tab == t { onReselect() } else { tab = t }
        } label: {
            icon(active ? t.iconFilled : t.icon, active: active)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
        .accessibilityAddTraits(active ? .isSelected : [])
    }

    private var moreMenu: some View {
        let active = Self.more.contains(tab)
        return Menu {
            ForEach(Self.more) { t in
                Button {
                    haptic &+= 1
                    tab = t
                } label: {
                    if tab == t { Label(t.title, systemImage: "checkmark") } else { Text(t.title) }
                }
            }
        } label: {
            icon("chevron.up.chevron.down", active: active)
        }
        .accessibilityLabel("Weitere Bereiche")
        .accessibilityValue(active ? tab.title : "")
    }
}

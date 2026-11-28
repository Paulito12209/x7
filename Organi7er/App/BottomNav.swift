import SwiftUI

/// Untere Navigation: vier reine Icons ohne eigene Fläche, direkt auf dem weichen Unterbau (`ComposerFade`).
/// Von links: Übersicht, Kalender, Chevron (Menü mit Aufgaben, Notizen, Kontakte), Einstellungen.
/// Die Icons liegen auf der Reiterfarbe des Unterbaus (`tab.pair.fill`) und nutzen deshalb `tab.pair.on`:
/// aktiv volle Deckkraft, inaktiv `inactiveOpacity`.
/// Kontrast (WCAG), Icon-Farbe auf Reiterfarbe; Reiterfarben sind in Hell und Dunkel gleich, nur Aufgaben (accent) unterscheidet sich:
///   Reiter          aktiv (voll)   inaktiv (70 %)
///   Übersicht       8,0            4,9
///   Termine         5,9            3,8
///   Aufgaben hell   6,7            4,1
///   Aufgaben dunkel 5,2            3,3   (schwächster Wert)
///   Notizen         5,8            3,7
///   Kontakte        5,4            3,5
/// Aktiv überall >= 4,5 : 1, inaktiv (reines Icon) überall >= 3 : 1.
struct BottomNav: View {
    @Binding var tab: AppTab
    var openSettings: () -> Void

    /// Reiter, die im Chevron-Menü liegen.
    static let more: [AppTab] = [.tasks, .notes, .contacts]

    /// Maße: Symbolzeile 44 pt hoch, 20 pt bis zum Geräterand, 16 pt bis zur Unterkante des Composers.
    static let iconHeight: CGFloat = 44
    static let bottomGap: CGFloat = 20
    static let composerGap: CGFloat = 16
    /// Abstand Geräterand → Unterkante des Composers.
    static var composerBottom: CGFloat { bottomGap + iconHeight + composerGap }

    /// Deckkraft inaktiver Icons (siehe Kontrasttabelle oben; 0,7 hält überall >= 3 : 1).
    private let inactiveOpacity: Double = 0.7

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
            .foregroundStyle(tab.pair.on.opacity(active ? 1 : inactiveOpacity))
            .frame(maxWidth: .infinity, minHeight: Self.iconHeight)
            .contentShape(Rectangle())
    }

    private func tabButton(_ t: AppTab, label: String) -> some View {
        let active = tab == t
        return Button {
            haptic &+= 1
            tab = t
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

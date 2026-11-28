import SwiftUI

/// Untere Navigation: vier reine Icons ohne eigene Fläche, direkt auf dem weichen Unterbau (`ComposerFade`).
/// Von links: Übersicht, Kalender, Chevron (Menü mit Aufgaben, Notizen, Kontakte), Einstellungen.
/// Aktiv = volle Schriftfarbe (`Theme.text`, im Dunkelmodus Weiß), inaktiv = `Theme.textSoft`.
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
            .foregroundStyle(active ? Theme.text : Theme.textSoft)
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

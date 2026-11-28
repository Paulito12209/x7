import SwiftUI

/// Edge Picker am rechten Rand (Android-Vorbild).
/// Eingeklappt: schmaler Griff mit Farbton des aktiven Reiters.
/// Aufgeklappt: vertikale Glas-Pille mit den übrigen drei Reitern.
/// Liegt als Overlay über der ganzen Szene; außerhalb des Griffs und der Pille sind Taps durchlässig.
struct EdgePicker: View {
    @Binding var selected: AppTab

    @State private var expanded = false
    /// Zählt Berührungen der Pille; jede Änderung startet den Auto-Zu-Timer neu.
    @State private var activity = 0
    @State private var hapticTrigger = 0
    @Namespace private var glassNS

    private static let gripSize = CGSize(width: 16, height: 112)
    /// Größere, unsichtbare Tippfläche um den Griff.
    private static let gripHitSize = CGSize(width: 28, height: 160)
    private static let pillWidth: CGFloat = 58
    private static let morphID = "edgePicker"
    private static let autoCollapseDelay: Duration = .seconds(2)
    private static let spring = Animation.spring(response: 0.42, dampingFraction: 0.78)

    private var others: [AppTab] { AppTab.allCases.filter { $0 != selected } }

    var body: some View {
        GlassEffectContainer(spacing: 10) {
            if expanded {
                pill
            } else {
                grip
            }
        }
        // Transparente Fläche: nur Griff und Pille fangen Berührungen ab.
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .trailing)
        .animation(.easeInOut(duration: 0.3), value: selected)
        .task(id: "\(expanded)-\(activity)") {
            guard expanded else { return }
            try? await Task.sleep(for: Self.autoCollapseDelay)
            guard !Task.isCancelled else { return }
            collapse()
        }
        .sensoryFeedback(.selection, trigger: hapticTrigger)
    }

    // MARK: - Griff (eingeklappt)

    private var grip: some View {
        Button(action: expand) {
            Color.clear
                .frame(width: Self.gripSize.width, height: Self.gripSize.height)
                .glassEffect(.regular.tint(tint), in: .capsule)
                .glassEffectID(Self.morphID, in: glassNS)
                .frame(width: Self.gripHitSize.width, height: Self.gripHitSize.height, alignment: .trailing)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        // Wisch nach links vom Rand klappt auf.
        .simultaneousGesture(
            DragGesture(minimumDistance: 12).onEnded { value in
                if value.translation.width < -20 { expand() }
            }
        )
        .accessibilityLabel("Navigation öffnen")
        .accessibilityValue(selected.title)
        .accessibilityAddTraits(.isButton)
    }

    // MARK: - Pille (aufgeklappt)

    private var pill: some View {
        VStack(spacing: 8) {
            ForEach(others) { tab in
                Button {
                    choose(tab)
                } label: {
                    Image(systemName: tab.icon)
                        .font(.system(size: 20, weight: .semibold))
                        .foregroundStyle(.white)
                        .frame(width: 46, height: 46)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(tab.title)
            }
        }
        .padding(.vertical, 10)
        .frame(width: Self.pillWidth)
        .glassEffect(.regular, in: .capsule)
        .glassEffectID(Self.morphID, in: glassNS)
        .padding(.trailing, 6)
        // Jede Berührung der Pille verlängert die Offenzeit; Wisch nach rechts klappt zu.
        .simultaneousGesture(DragGesture(minimumDistance: 0).onChanged { _ in activity &+= 1 })
        .simultaneousGesture(
            DragGesture(minimumDistance: 12).onEnded { value in
                if value.translation.width > 20 { collapse() }
            }
        )
        .transition(.opacity)
    }

    // MARK: - Aktionen

    private func expand() {
        withAnimation(Self.spring) { expanded = true }
        activity &+= 1
    }

    private func collapse() {
        withAnimation(Self.spring) { expanded = false }
    }

    private func choose(_ tab: AppTab) {
        selected = tab
        hapticTrigger &+= 1
        collapse()
    }

    /// Farbton des Griffs je nach aktivem Reiter.
    private var tint: Color {
        switch selected {
        case .overview: Color(hex: 0xA8B0BC)   // Silber/Grau
        case .events: Theme.navyLight          // Navy-Blau (dunkles Navy wäre auf Schwarz kaum sichtbar)
        case .tasks: Theme.primary             // Blau
        case .notes: Color(hex: 0x9A7B1E)      // dunkles Gold
        }
    }
}

#Preview("Eingeklappt") {
    EdgePickerPreview(tab: .overview)
}

#Preview("Termine") {
    EdgePickerPreview(tab: .events)
}

private struct EdgePickerPreview: View {
    @State var tab: AppTab

    var body: some View {
        ZStack {
            Theme.bg.ignoresSafeArea()
            Text(tab.title)
                .font(.largeTitle.bold())
                .foregroundStyle(Theme.text)
        }
        .overlay(alignment: .trailing) { EdgePicker(selected: $tab) }
        .preferredColorScheme(.dark)
    }
}

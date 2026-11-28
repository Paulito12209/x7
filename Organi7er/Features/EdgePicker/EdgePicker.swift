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

    // Maße wie Android: eingeklappt schmale Kerbe, aufgeklappt hohe Kerbe mit den übrigen Reitern.
    private static let closedSize = CGSize(width: 16, height: 112)
    private static let closedCurve: CGFloat = 40
    private static let openWidth: CGFloat = 58
    private static let slotStep: CGFloat = 54
    private static let openCurve: CGFloat = 70
    /// Größere, unsichtbare Tippfläche um die eingeklappte Kerbe.
    private static let hitSize = CGSize(width: 28, height: 160)
    /// Abstand der Unterkante zum unteren Safe-Area-Rand: Oberkante des Composers.
    private static let bottomInset: CGFloat = 70
    private static let morphID = "edgePicker"
    private static let autoCollapseDelay: Duration = .seconds(2)
    private static let spring = Animation.spring(response: 0.42, dampingFraction: 0.82)

    @State private var keyboardVisible = false

    private var others: [AppTab] { AppTab.allCases.filter { $0 != selected } }

    var body: some View {
        Group {
            if expanded { pill } else { grip }
        }
        // Hängt am Composer: unten rechts, nicht mittig.
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
        .padding(.bottom, Self.bottomInset)
        .ignoresSafeArea(.keyboard)
        // Bei aktiver Tastatur bleibt der Picker im Hintergrund.
        .opacity(keyboardVisible ? 0 : 1)
        .allowsHitTesting(!keyboardVisible)
        .animation(.easeInOut(duration: 0.2), value: keyboardVisible)
        .animation(.easeInOut(duration: 0.3), value: selected)
        .task(id: "\(expanded)-\(activity)") {
            guard expanded else { return }
            try? await Task.sleep(for: Self.autoCollapseDelay)
            guard !Task.isCancelled else { return }
            collapse()
        }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillShowNotification)) { _ in
            keyboardVisible = true
            expanded = false
        }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillHideNotification)) { _ in
            keyboardVisible = false
        }
        .sensoryFeedback(.selection, trigger: hapticTrigger)
    }

    // MARK: - Kerbe (eingeklappt)

    private var grip: some View {
        Button(action: expand) {
            Color.clear
                .frame(width: Self.closedSize.width, height: Self.closedSize.height)
                .glassEffect(.regular.tint(tint), in: EdgeNotchShape(curve: Self.closedCurve))
                .frame(width: Self.hitSize.width, height: Self.hitSize.height, alignment: .bottomTrailing)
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

    // MARK: - Kerbe (aufgeklappt)

    private var pill: some View {
        let height = Self.slotStep * CGFloat(others.count) + Self.openCurve * 2 - 40
        return VStack(spacing: Self.slotStep - 46) {
            ForEach(others) { tab in
                Button {
                    choose(tab)
                } label: {
                    Image(systemName: tab.icon)
                        .font(.system(size: 20, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.9))
                        .frame(width: 46, height: 46)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(tab.title)
            }
        }
        .padding(.leading, 6)
        .frame(width: Self.openWidth, height: height)
        .glassEffect(.regular.tint(tint), in: EdgeNotchShape(curve: Self.openCurve))
        .contentShape(EdgeNotchShape(curve: Self.openCurve))
        // Jede Berührung verlängert die Offenzeit; Wisch nach rechts klappt zu.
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
        .overlay { EdgePicker(selected: $tab) }
        .preferredColorScheme(.dark)
    }
}

/// Kerbe wie Android: gerade linke Kante, rechts offen am Bildschirmrand, oben und unten weich auslaufend.
struct EdgeNotchShape: Shape {
    var curve: CGFloat

    func path(in rect: CGRect) -> Path {
        let t = min(curve, rect.height / 2)
        var p = Path()
        p.move(to: CGPoint(x: rect.maxX, y: rect.minY))
        p.addCurve(to: CGPoint(x: rect.minX, y: rect.minY + t),
                   control1: CGPoint(x: rect.maxX, y: rect.minY + t * 0.5),
                   control2: CGPoint(x: rect.minX, y: rect.minY + t * 0.5))
        p.addLine(to: CGPoint(x: rect.minX, y: rect.maxY - t))
        p.addCurve(to: CGPoint(x: rect.maxX, y: rect.maxY),
                   control1: CGPoint(x: rect.minX, y: rect.maxY - t * 0.5),
                   control2: CGPoint(x: rect.maxX, y: rect.maxY - t * 0.5))
        p.closeSubpath()
        return p
    }
}

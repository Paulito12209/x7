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

    // Maße: eingeklappt schmale Kerbe, aufgeklappt hohe Kerbe mit allen Reitern (aktiver oben).
    private static let closedWidth: CGFloat = 16
    private static let closedHeight: CGFloat = 112
    private static let closedCurve: CGFloat = 40
    private static let openWidth: CGFloat = 58
    private static let openCurve: CGFloat = 50
    private static let slotStep: CGFloat = 54
    private static let bottomInset: CGFloat = 70
    private static let autoCollapseDelay: Duration = .seconds(2)
    private static let spring = Animation.spring(response: 0.5, dampingFraction: 0.82)

    @State private var keyboardVisible = false

    /// Aktiver Reiter immer zuerst (oben), dann die übrigen.
    private var ordered: [AppTab] { [selected] + AppTab.allCases.filter { $0 != selected } }

    private var openHeight: CGFloat {
        Self.slotStep * CGFloat(AppTab.allCases.count) + Self.openCurve * 2 - 10
    }

    var body: some View {
        let w = expanded ? Self.openWidth : Self.closedWidth
        let h = expanded ? openHeight : Self.closedHeight
        let curve = expanded ? Self.openCurve : Self.closedCurve
        let shape = EdgeNotchShape(curve: curve)

        // Feste Hülle in Höhe der aufgeklappten Kerbe: die eingeklappte Kerbe sitzt vertikal mittig darin
        // und wächst von dort nach links und oben/unten zur endgültigen Größe.
        ZStack(alignment: .trailing) {
            // Abdunklung unter dem Glas, damit Icons gut lesbar sind.
            shape.fill(Color.black.opacity(0.32))
                .frame(width: w, height: h)
            Color.clear
                .frame(width: w, height: h)
                .glassEffect(.regular.tint(tint.opacity(0.55)), in: shape)
            icons
                .frame(width: Self.openWidth, height: openHeight, alignment: .trailing)
                .frame(width: w, height: h, alignment: .trailing)
                .clipShape(shape)
                .opacity(expanded ? 1 : 0)
                .animation(.easeInOut(duration: 0.2).delay(expanded ? 0.12 : 0), value: expanded)
                .allowsHitTesting(expanded)
        }
        .shadow(color: .black.opacity(0.22), radius: 8, x: -2, y: 0)
        .contentShape(Rectangle())
        .onTapGesture { if !expanded { expand() } }
        .simultaneousGesture(
            DragGesture(minimumDistance: 12).onEnded { value in
                if !expanded, value.translation.width < -20 { expand() }
                if expanded, value.translation.width > 20 { collapse() }
            }
        )
        .simultaneousGesture(DragGesture(minimumDistance: 0).onChanged { _ in if expanded { activity &+= 1 } })
        .frame(width: Self.openWidth, height: openHeight, alignment: .trailing)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
        .padding(.bottom, Self.bottomInset)
        .ignoresSafeArea(.keyboard)
        .allowsHitTesting(!keyboardVisible)
        .opacity(keyboardVisible ? 0 : 1)
        .animation(.easeInOut(duration: 0.2), value: keyboardVisible)
        .animation(Self.spring, value: expanded)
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
        .accessibilityElement(children: expanded ? .contain : .ignore)
        .accessibilityLabel(expanded ? "Navigation" : "Navigation öffnen")
        .accessibilityValue(selected.title)
    }

    private var icons: some View {
        VStack(spacing: Self.slotStep - 46) {
            ForEach(ordered) { tab in
                let active = tab == selected
                Button {
                    choose(tab)
                } label: {
                    Image(systemName: tab.icon)
                        .font(.system(size: 20, weight: .semibold))
                        .foregroundStyle(.white.opacity(active ? 1 : 0.45))
                        .frame(width: 46, height: 46)
                        .background {
                            if active { Circle().fill(.white.opacity(0.16)) }
                        }
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(tab.title)
                .accessibilityAddTraits(active ? .isSelected : [])
            }
        }
        .padding(.leading, 6)
    }

    // MARK: - Aktionen

    private func expand() {
        expanded = true
        activity &+= 1
    }

    private func collapse() {
        expanded = false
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

    var animatableData: CGFloat {
        get { curve }
        set { curve = newValue }
    }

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

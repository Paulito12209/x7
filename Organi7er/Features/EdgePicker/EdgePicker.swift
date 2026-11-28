import SwiftUI

/// Edge Picker am rechten Rand (Android-Vorbild).
/// Eingeklappt: schmaler Griff mit Farbton des aktiven Reiters.
/// Aufgeklappt: hohe Glas-Kerbe mit allen Reitern (aktiver oben).
/// Liegt als Overlay über der ganzen Szene; außerhalb des Griffs und der Kerbe sind Taps durchlässig.
struct EdgePicker: View {
    @Binding var selected: AppTab

    @State private var expanded = false
    /// Zählt Berührungen der Kerbe; jede Änderung startet den Auto-Zu-Timer neu.
    @State private var activity = 0
    @State private var hapticTrigger = 0
    @State private var keyboardVisible = false

    // Farbwelle beim Reiterwechsel: alte Farbe als Grund, neue breitet sich als Kreis vom Ursprung aus.
    @State private var rippleBase: AppTab
    @State private var rippleTarget: AppTab
    @State private var rippleOrigin: CGPoint = .zero
    @State private var rippleRadius: CGFloat = 1
    @State private var rippleID = 0

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(selected: Binding<AppTab>) {
        _selected = selected
        _rippleBase = State(initialValue: selected.wrappedValue)
        _rippleTarget = State(initialValue: selected.wrappedValue)
    }

    // Maße: eingeklappt schmale Kerbe, aufgeklappt hohe Kerbe mit allen Reitern (aktiver oben).
    // Die Rundung (curve) ist aufgeklappt deutlich länger als die Breite, damit der S-Bogen weich ausläuft.
    private static let closedWidth: CGFloat = 16
    private static let closedHeight: CGFloat = 112
    private static let closedCurve: CGFloat = 40
    private static let openWidth: CGFloat = 58
    private static let openCurve: CGFloat = 100
    private static let slotStep: CGFloat = 54
    private static let iconSize: CGFloat = 46
    private static let bottomInset: CGFloat = 70
    private static let autoCollapseDelay: Duration = .seconds(2)
    /// Nach einem Reiterwechsel bleibt die Kerbe kurz offen, damit die Farbwelle sichtbar ist.
    private static let collapseAfterChoose: Duration = .milliseconds(550)
    private static let rippleDuration: Double = 0.6
    private static let spring = Animation.spring(response: 0.5, dampingFraction: 0.82)

    // Lesbarkeit: Abdunklung unter dem Glas und Farbschicht darüber (aufgeklappt / eingeklappt).
    private static let dimOpen: Double = 0.55
    private static let dimClosed: Double = 0.4
    private static let tintOpen: Double = 0.42
    private static let tintClosed: Double = 0.75

    /// Puls-Stärke beim Reiterwechsel (bei reduzierter Bewegung kein Puls).
    private var pulseScale: Double { reduceMotion ? 1.0 : 1.05 }

    /// Aktiver Reiter immer zuerst (oben), dann die übrigen.
    private var ordered: [AppTab] { [selected] + AppTab.allCases.filter { $0 != selected } }

    /// Gerader Teil nimmt alle Reiter auf, darüber und darunter je eine volle Rundung.
    private var openHeight: CGFloat {
        Self.slotStep * CGFloat(AppTab.allCases.count) + Self.openCurve * 2 + 12
    }

    var body: some View {
        let w = expanded ? Self.openWidth : Self.closedWidth
        let h = expanded ? openHeight : Self.closedHeight
        let curve = expanded ? Self.openCurve : Self.closedCurve
        let shape = EdgeNotchShape(curve: curve)

        // Feste Hülle in Höhe der aufgeklappten Kerbe: die eingeklappte Kerbe sitzt vertikal mittig darin
        // und wächst von dort nach links und oben/unten zur endgültigen Größe.
        ZStack(alignment: .trailing) {
            // Abdunklung unter dem Glas, damit weiße Icons gut lesbar sind.
            shape.fill(Color.black.opacity(expanded ? Self.dimOpen : Self.dimClosed))
                .frame(width: w, height: h)
            // Klares Glas (durchlässiger als .regular), Farbe kommt aus der Wellen-Schicht darüber.
            Color.clear
                .frame(width: w, height: h)
                .glassEffect(.clear, in: shape)
            rippleLayer
                .frame(width: Self.openWidth, height: openHeight, alignment: .trailing)
                .frame(width: w, height: h, alignment: .trailing)
                .clipShape(shape)
                .opacity(expanded ? Self.tintOpen : Self.tintClosed)
                .allowsHitTesting(false)
            icons
                .frame(width: Self.openWidth, height: openHeight, alignment: .trailing)
                .frame(width: w, height: h, alignment: .trailing)
                .clipShape(shape)
                .opacity(expanded ? 1 : 0)
                .animation(.easeInOut(duration: 0.2).delay(expanded ? 0.12 : 0), value: expanded)
                .allowsHitTesting(expanded)
        }
        // Leichter Puls der ganzen Kerbe beim Reiterwechsel, vom Rand aus.
        .keyframeAnimator(initialValue: 1.0, trigger: rippleID) { content, scale in
            content.scaleEffect(scale, anchor: .trailing)
        } keyframes: { _ in
            SpringKeyframe(pulseScale, duration: 0.16, spring: .snappy)
            SpringKeyframe(1.0, duration: 0.45, spring: .bouncy)
        }
        .shadow(color: .black.opacity(0.4), radius: 14, x: -3, y: 0)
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
        .onChange(of: selected) { old, new in
            // Wechsel aus anderen Gründen (nicht über den Picker): Welle aus der Mitte der Kerbe.
            guard rippleTarget != new else { return }
            startRipple(from: old, to: new, at: centerOrigin)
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

    /// Farbschicht in Koordinaten der aufgeklappten Kerbe: alte Farbe als Grund,
    /// neue Farbe als wachsender Kreis (weicher Rand) plus heller, verblassender Ring – wie ein Tropfen auf Wasser.
    private var rippleLayer: some View {
        Color.clear
            .keyframeAnimator(initialValue: 1.0, trigger: rippleID) { _, progress in
                RippleFill(base: Self.tint(for: rippleBase), target: Self.tint(for: rippleTarget),
                           origin: rippleOrigin, radius: rippleRadius, progress: progress)
            } keyframes: { _ in
                MoveKeyframe(0.0)
                CubicKeyframe(1.0, duration: reduceMotion ? 0.2 : Self.rippleDuration)
            }
    }

    private var icons: some View {
        VStack(spacing: Self.slotStep - Self.iconSize) {
            ForEach(ordered) { tab in
                let active = tab == selected
                Button {
                    choose(tab)
                } label: {
                    Image(systemName: tab.icon)
                        .font(.system(size: 20, weight: .semibold))
                        .foregroundStyle(.white.opacity(active ? 1 : 0.45))
                        .frame(width: Self.iconSize, height: Self.iconSize)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(tab.title)
                .accessibilityAddTraits(active ? .isSelected : [])
            }
        }
        .frame(width: Self.openWidth)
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
        hapticTrigger &+= 1
        guard tab != selected else {
            collapse()
            return
        }
        // Welle startet an der Stelle des angetippten Icons (Position vor dem Umsortieren).
        let index = ordered.firstIndex(of: tab) ?? 0
        startRipple(from: selected, to: tab, at: slotOrigin(index))
        selected = tab
        // Kurz offen lassen, damit die Farbwelle zu sehen ist, dann zuklappen.
        Task { @MainActor in
            try? await Task.sleep(for: Self.collapseAfterChoose)
            collapse()
        }
    }

    private func startRipple(from old: AppTab, to new: AppTab, at origin: CGPoint) {
        // Ohne implizite Animation setzen, sonst würden die Farben zusätzlich überblenden.
        var t = Transaction()
        t.disablesAnimations = true
        withTransaction(t) {
            rippleBase = old
            rippleTarget = new
            rippleOrigin = origin
            rippleRadius = farthestCorner(from: origin) + 10
            rippleID &+= 1
        }
        // Nach der Welle ist die neue Farbe der Ruhezustand.
        let id = rippleID
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(Self.rippleDuration + 0.05))
            guard id == rippleID else { return }
            withTransaction(t) { rippleBase = rippleTarget }
        }
    }

    /// Mittelpunkt des Icons in Slot `index` (Koordinaten der aufgeklappten Kerbe).
    private func slotOrigin(_ index: Int) -> CGPoint {
        let count = CGFloat(AppTab.allCases.count)
        let y = openHeight / 2 + (CGFloat(index) - (count - 1) / 2) * Self.slotStep
        return CGPoint(x: Self.openWidth / 2, y: y)
    }

    /// Mitte der aktuell sichtbaren Kerbe (eingeklappt: schmaler Griff am Rand).
    private var centerOrigin: CGPoint {
        let w = expanded ? Self.openWidth : Self.closedWidth
        return CGPoint(x: Self.openWidth - w / 2, y: openHeight / 2)
    }

    /// Radius, mit dem der Kreis die ganze sichtbare Kerbe sicher bedeckt.
    private func farthestCorner(from p: CGPoint) -> CGFloat {
        let w = expanded ? Self.openWidth : Self.closedWidth
        let h = expanded ? openHeight : Self.closedHeight
        let minX = Self.openWidth - w, minY = (openHeight - h) / 2
        let corners = [CGPoint(x: minX, y: minY), CGPoint(x: Self.openWidth, y: minY),
                       CGPoint(x: minX, y: minY + h), CGPoint(x: Self.openWidth, y: minY + h)]
        return corners.map { hypot($0.x - p.x, $0.y - p.y) }.max() ?? 1
    }

    /// Farbton der Kerbe je Reiter (kräftig genug, damit der Wechsel sichtbar ist).
    private static func tint(for tab: AppTab) -> Color {
        switch tab {
        case .overview: Color(hex: 0xA8B0BC)   // Silber/Grau
        case .events: Color(hex: 0x3F63A8)     // Navy-Blau, etwas heller als Theme.navyLight für dunklen Grund
        case .tasks: Theme.primary             // Blau
        case .notes: Color(hex: 0xB8901F)      // Gold
        }
    }
}


/// Eine Stufe der Farbwelle: Grundfarbe, neue Farbe als Kreis mit weichem Rand, verblassender heller Ring.
private struct RippleFill: View {
    let base: Color
    let target: Color
    let origin: CGPoint
    let radius: CGFloat
    let progress: Double

    var body: some View {
        let r = max(radius * progress, 0.01)
        ZStack {
            base
            target.mask {
                Circle()
                    .frame(width: r * 2, height: r * 2)
                    .position(origin)
                    .blur(radius: 6)
            }
            Circle()
                .stroke(Color.white.opacity(0.55 * (1 - progress)), lineWidth: 3)
                .frame(width: r * 2, height: r * 2)
                .position(origin)
                .blur(radius: 1.5)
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

import SwiftUI

/// Edge Picker am rechten Rand (Android-Vorbild).
/// Eingeklappt: schmaler Griff mit Farbton des aktiven Reiters.
/// Aufgeklappt: Glas-Kerbe mit allen Reitern in fester Reihenfolge (Übersicht, Termine, Aufgaben, Notizen, Kontakte).
/// Sichtbar sind `visibleSlots` Reiter; weitere (Kontakte) liegen darunter und werden durch Scrollen in der Kerbe erreicht.
/// Liegt als Overlay über der ganzen Szene; außerhalb des Griffs und der Kerbe sind Taps durchlässig.
struct EdgePicker: View {
    @Binding var selected: AppTab

    @State private var expanded = false
    /// Zählt Berührungen der Kerbe; jede Änderung startet den Auto-Zu-Timer neu.
    @State private var activity = 0
    @State private var hapticTrigger = 0
    @State private var keyboardVisible = false

    // Farbwelle beim Reiterwechsel: alte Farbe als Grund, neue breitet sich wie ein Wassertropfen
    // in konzentrischen Ringen vom Icon des neuen Reiters aus.
    @State private var rippleBase: AppTab
    @State private var rippleTarget: AppTab
    @State private var rippleOrigin: CGPoint = .zero
    @State private var rippleRadius: CGFloat = 1
    @State private var rippleID = 0
    /// Aktuelle Scroll-Position der Icon-Spalte (für den Ursprung der Farbwelle).
    @State private var scrollOffset: CGFloat = 0

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var scheme

    init(selected: Binding<AppTab>) {
        _selected = selected
        _rippleBase = State(initialValue: selected.wrappedValue)
        _rippleTarget = State(initialValue: selected.wrappedValue)
    }

    /// Feste Reihenfolge von oben nach unten (unabhängig vom aktiven Reiter).
    private static let order: [AppTab] = [.overview, .events, .tasks, .notes, .contacts]

    // Maße: eingeklappt schmale Kerbe, aufgeklappt hohe Kerbe mit allen Reitern.
    // Die Rundung (curve) ist aufgeklappt deutlich länger als die Breite, damit der S-Bogen weich ausläuft.
    private static let closedWidth: CGFloat = 16
    private static let closedHeight: CGFloat = 112
    private static let closedCurve: CGFloat = 40
    private static let openWidth: CGFloat = 58
    private static let openCurve: CGFloat = 100
    private static let slotStep: CGFloat = 54
    /// So viele Reiter passen in die aufgeklappte Kerbe; der Rest (Kontakte) ist nur per Scrollen erreichbar
    /// und lugt unten in der Rundung leicht hervor.
    private static let visibleSlots = 4
    private static let iconSize: CGFloat = 46
    /// Abstand vom oberen/unteren Ende der Kerbe bis zum Rand des ersten/letzten Slots.
    private static let edgePad: CGFloat = 66
    private static let bottomInset: CGFloat = 48
    private static let autoCollapseDelay: Duration = .seconds(2)
    /// Nach einem Reiterwechsel bleibt die Kerbe offen, bis Tropfen-Welle und Nachschwingen durch sind.
    private static let collapseAfterChoose: Duration = .milliseconds(900)
    /// Dauer der Tropfen-Welle (Ringe + Füllung).
    private static let rippleDuration: Double = 0.8
    private static let spring = Animation.spring(response: 0.5, dampingFraction: 0.82)

    // Aufklapp-Animation der Icons: Einblenden von rechts, aktiver Reiter mit kleinem Vorsprung.
    private static let iconSlideOffset: CGFloat = 24
    private static let iconDelayActive: Double = 0.05
    private static let iconDelayOthers: Double = 0.13
    private static let iconSpring = Animation.spring(response: 0.3, dampingFraction: 0.86)
    private static let iconHide = Animation.easeOut(duration: 0.1)

    // Lesbarkeit: Blur + Abdeckung (Theme.railScrim: dunkel Schwarz, hell Weiß) unter dem Glas
    // und Farbschicht darüber (aufgeklappt / eingeklappt). Icons: Theme.onRail / onRailInactive.
    // Nachgerechnet für alle vier Reiterfarben: aktiv ≥ 8,6 : 1, inaktiv ≥ 3,6 : 1 (hell und dunkel).
    private var dimOpen: Double { scheme == .dark ? 0.62 : 0.55 }
    private var dimClosed: Double { scheme == .dark ? 0.45 : 0.35 }
    private var tintOpen: Double { scheme == .dark ? 0.42 : 0.30 }
    private static let tintClosed: Double = 0.75

    /// Stärke des Nachschwingens nach der Welle (bei reduzierter Bewegung keins).
    private var pulseAmount: Double { reduceMotion ? 0 : 1 }

    /// Gerader Teil + Rundungen: Icon-Stapel plus je ein kleiner Rand oben und unten (Icons reichen in die Rundungszone).
    private var openHeight: CGFloat {
        Self.slotStep * CGFloat(min(Self.order.count, Self.visibleSlots)) + Self.edgePad * 2
    }

    var body: some View {
        let w = expanded ? Self.openWidth : Self.closedWidth
        let h = expanded ? openHeight : Self.closedHeight
        let curve = expanded ? Self.openCurve : Self.closedCurve
        let shape = EdgeNotchShape(curve: curve)

        // Feste Hülle in Höhe der aufgeklappten Kerbe: die eingeklappte Kerbe sitzt vertikal mittig darin
        // und wächst von dort nach links und oben/unten zur endgültigen Größe.
        ZStack(alignment: .trailing) {
            // Unschärfe: der Inhalt hinter der Kerbe wird stark weichgezeichnet (nur innerhalb der Kerbe).
            shape.fill(.regularMaterial)
                .frame(width: w, height: h)
            // Abdunklung, damit der Hintergrund kaum noch erkennbar und die Icons gut lesbar sind.
            shape.fill(Theme.railScrim.opacity(expanded ? dimOpen : dimClosed))
                .frame(width: w, height: h)
            // Klares Glas für Lichtkante und Tiefe, Farbe kommt aus der Wellen-Schicht darüber.
            Color.clear
                .frame(width: w, height: h)
                .glassEffect(.clear, in: shape)
            rippleLayer
                .frame(width: Self.openWidth, height: openHeight, alignment: .trailing)
                .frame(width: w, height: h, alignment: .trailing)
                .clipShape(shape)
                .opacity(expanded ? tintOpen : Self.tintClosed)
                .allowsHitTesting(false)
            icons
                .frame(width: Self.openWidth, height: openHeight, alignment: .trailing)
                .frame(width: w, height: h, alignment: .trailing)
                .clipShape(shape)
                .allowsHitTesting(expanded)
        }
        // Nachschwingen der ganzen Kerbe nach der Tropfen-Welle (gedämpft, vom Rand aus).
        .keyframeAnimator(initialValue: 1.0, trigger: rippleID) { content, scale in
            content.scaleEffect(scale, anchor: .trailing)
        } keyframes: { _ in
            // Bei reduzierter Bewegung Amplitude 0 (kein Nachschwingen).
            let a = pulseAmount
            MoveKeyframe(1.0)
            LinearKeyframe(1.0, duration: 0.42)      // warten, bis die Fläche fast gefüllt ist
            CubicKeyframe(1 + 0.04 * a, duration: 0.09)
            CubicKeyframe(1 - 0.02 * a, duration: 0.09)
            CubicKeyframe(1 + 0.018 * a, duration: 0.08)
            CubicKeyframe(1 - 0.006 * a, duration: 0.08)
            CubicKeyframe(1.0, duration: 0.08)
        }
        .shadow(color: Theme.shadow, radius: 14, x: -3, y: 0)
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

    /// Farbschicht in Koordinaten der aufgeklappten Kerbe: alte Farbe als Grund, neue Farbe als Tropfen
    /// mit konzentrischen Ringen; danach leichtes Nachpulsieren der Helligkeit.
    private var rippleLayer: some View {
        Color.clear
            .keyframeAnimator(initialValue: RippleState(), trigger: rippleID) { _, state in
                RippleFill(base: Self.tint(for: rippleBase), target: Self.tint(for: rippleTarget),
                           origin: rippleOrigin, radius: rippleRadius,
                           progress: state.progress, showRings: !reduceMotion)
                    .brightness(state.glow)
            } keyframes: { _ in
                KeyframeTrack(\.progress) {
                    MoveKeyframe(0.0)
                    LinearKeyframe(1.0, duration: reduceMotion ? 0.25 : Self.rippleDuration)
                }
                KeyframeTrack(\.glow) {
                    let a = pulseAmount
                    MoveKeyframe(0.0)
                    LinearKeyframe(0.0, duration: 0.42)
                    CubicKeyframe(0.12 * a, duration: 0.09)
                    CubicKeyframe(-0.04 * a, duration: 0.09)
                    CubicKeyframe(0.06 * a, duration: 0.08)
                    CubicKeyframe(-0.015 * a, duration: 0.08)
                    CubicKeyframe(0.0, duration: 0.08)
                }
            }
    }

    private var icons: some View {
        ScrollViewReader { proxy in
            ScrollView(.vertical) {
              VStack(spacing: 0) {
                Color.clear.frame(height: 0).id("top")
                VStack(spacing: Self.slotStep - Self.iconSize) {
                    ForEach(Self.order) { tab in
                        let active = tab == selected
                        Button {
                            choose(tab)
                        } label: {
                            Image(systemName: tab.icon)
                                .font(.system(size: 20, weight: .semibold))
                                .foregroundStyle(active ? Theme.onRail : Theme.onRailInactive)
                                .frame(width: Self.iconSize, height: Self.iconSize)
                                .contentShape(Rectangle())
                                // Feste Position; beim Aufklappen von rechts einblenden, aktiver Reiter startet zuerst.
                                .offset(x: expanded || reduceMotion ? 0 : Self.iconSlideOffset)
                                .opacity(expanded ? 1 : 0)
                                .animation(iconAnimation(active: active), value: expanded)
                        }
                        .buttonStyle(.plain)
                        .id(tab)
                        .accessibilityLabel(tab.title)
                        .accessibilityAddTraits(active ? .isSelected : [])
                    }
                }
                .frame(width: Self.openWidth)
                // Oben/unten Platz bis zur Rundung, damit die ersten vier Icons genau wie vorher sitzen.
                .padding(.vertical, Self.edgePad + (Self.slotStep - Self.iconSize) / 2)
                Color.clear.frame(height: 0).id("end")
              }
            }
            .scrollIndicators(.hidden)
            .scrollBounceBehavior(.basedOnSize)
            .scrollDisabled(!expanded)
            .onScrollGeometryChange(for: CGFloat.self) { $0.contentOffset.y } action: { _, y in
                scrollOffset = y
                if expanded { activity &+= 1 } // Scrollen hält die Kerbe offen
            }
            .onChange(of: expanded) { _, open in
                // Beim Aufklappen den aktiven Reiter in Sicht bringen (z. B. Kontakte), sonst nach oben.
                guard open else { return }
                let index = Self.order.firstIndex(of: selected) ?? 0
                var t = Transaction(); t.disablesAnimations = true
                withTransaction(t) {
                    // Ganz unten liegt der letzte Reiter genau auf dem vierten Platz.
                    proxy.scrollTo(index >= Self.visibleSlots ? "end" : "top", anchor: index >= Self.visibleSlots ? .bottom : .top)
                }
            }
        }
        .frame(width: Self.openWidth, height: openHeight)
    }

    /// Aufklappen: gestaffelte Feder (aktiver Reiter vorn, Rest gemeinsam danach); Zuklappen: schnell aus.
    private func iconAnimation(active: Bool) -> Animation {
        guard expanded else { return Self.iconHide }
        if reduceMotion { return .easeInOut(duration: 0.2) }
        return Self.iconSpring.delay(active ? Self.iconDelayActive : Self.iconDelayOthers)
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
        // Tropfen fällt auf das Icon des neu gewählten Reiters (feste Position).
        let index = Self.order.firstIndex(of: tab) ?? 0
        startRipple(from: selected, to: tab, at: slotOrigin(index))
        selected = tab
        // Offen lassen, bis Welle und Nachschwingen zu sehen waren, dann zuklappen.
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
        let y = Self.edgePad + (CGFloat(index) + 0.5) * Self.slotStep - scrollOffset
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
    /// Farben stehen in AppTab.tint (gemeinsam mit dem Composer).
    private static func tint(for tab: AppTab) -> Color { tab.tint }
}

/// Animationswerte der Farbwelle: Fortschritt (0…1) und Helligkeits-Nachpuls.
private struct RippleState {
    var progress: Double = 1
    var glow: Double = 0
}

/// Eine Stufe der Tropfen-Welle: Grundfarbe, neue Farbe als sich füllender Kreis,
/// davor 3 konzentrische, versetzt startende und ausblendende Ringe in der (aufgehellten) neuen Farbe.
private struct RippleFill: View {
    let base: Color
    let target: Color
    let origin: CGPoint
    let radius: CGFloat
    let progress: Double
    let showRings: Bool

    // Zeitplan in Anteilen des Gesamtfortschritts.
    private static let ringStarts: [Double] = [0.0, 0.12, 0.24]
    private static let ringLength: Double = 0.55
    private static let fillStart: Double = 0.08
    private static let fillLength: Double = 0.72

    /// Lokaler Fortschritt eines Abschnitts, geklemmt auf 0…1.
    private func local(_ start: Double, _ length: Double) -> Double {
        min(max((progress - start) / length, 0), 1)
    }

    /// Abbremsend wie eine Wasserwelle.
    private func easeOut(_ x: Double) -> Double { 1 - pow(1 - x, 3) }

    var body: some View {
        let fill = showRings ? easeOut(local(Self.fillStart, Self.fillLength)) : progress
        let r = max(radius * fill, 0.01)
        let ringColor = target.mix(with: Theme.decoLight, by: 0.45)
        ZStack {
            base
            target.mask {
                Circle()
                    .frame(width: r * 2, height: r * 2)
                    .position(origin)
                    .blur(radius: 6)
            }
            if showRings {
                ForEach(Self.ringStarts.indices, id: \.self) { i in
                    let lp = local(Self.ringStarts[i], Self.ringLength)
                    let rr = max(radius * 1.05 * easeOut(lp), 0.01)
                    Circle()
                        .stroke(ringColor.opacity(lp > 0 ? 0.9 * pow(1 - lp, 1.3) : 0),
                                lineWidth: 1 + 3 * (1 - lp))
                        .frame(width: rr * 2, height: rr * 2)
                        .position(origin)
                        .blur(radius: 1)
                }
            }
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

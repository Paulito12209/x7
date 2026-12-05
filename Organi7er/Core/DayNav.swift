import SwiftUI
import Observation

/// Gemeinsamer Tag für die Datumsleiste unten (neues Layout). Übersicht und Termine melden ihren gewählten Tag in `day`
/// und reagieren auf `step(_:)` (Pfeile) und `goToday()` (Tipp auf das Datum).
@Observable final class DayNav {
    /// Zuletzt vom sichtbaren Screen gemeldeter Tag (Beginn des Tages).
    var day: Date = Calendar.current.startOfDay(for: .now)
    private(set) var stepTick = 0
    private(set) var stepValue = 0
    private(set) var todayTick = 0

    func step(_ days: Int) { stepValue = days; stepTick &+= 1 }
    func goToday() { todayTick &+= 1 }
}

/// Form des Edge-Pickers: rechte Kante gerade am Geräterand, linke Kante als weicher, steiler S-Bogen
/// (oben und unten schwingt sie in `curve` pt Höhe von der Randlinie nach innen). Dazwischen senkrecht.
struct EdgePickerShape: Shape {
    var curve: CGFloat = 92

    func path(in r: CGRect) -> Path {
        let c = min(curve, r.height / 2)
        var p = Path()
        p.move(to: CGPoint(x: r.maxX, y: r.minY))
        p.addCurve(to: CGPoint(x: r.minX, y: r.minY + c),
                   control1: CGPoint(x: r.maxX, y: r.minY + c * 0.62),
                   control2: CGPoint(x: r.minX, y: r.minY + c * 0.38))
        p.addLine(to: CGPoint(x: r.minX, y: r.maxY - c))
        p.addCurve(to: CGPoint(x: r.maxX, y: r.maxY),
                   control1: CGPoint(x: r.minX, y: r.maxY - c * 0.38),
                   control2: CGPoint(x: r.maxX, y: r.maxY - c * 0.62))
        p.closeSubpath()
        return p
    }
}

/// Maße des oberen Containers (Hero) der Übersicht im neuen Layout. Feste Höhe für alle Geräte, ermittelt am iPhone SE (3. Gen.):
/// dort sind von der „Im Fokus“-Liste 8 pt der Kacheln über dem Composer zu sehen
/// (667 − 20 Statusleiste − 16 Randabstand − 52 Composer − 8 − 82 Abstand zu den Kacheln). Gemessen ab Oberkante Safe Area.
enum HeroLayout {
    /// 489 − 8: die Kacheln schauen 8 pt über den Glas-Unterbau des Composers (Oberkante 8 pt über dem Composer).
    static let height: CGFloat = 481
    static let cornerRadius: CGFloat = 36
    /// „Als Nächstes“-Karte: Abstand KW-Pille → Karte, Abstand Karte → Edge-Picker (rechts, links gleich viel vom Rand),
    /// Mindesthöhe (große Schrift). Die Höhe selbst ergibt sich daraus, dass die Karte senkrecht mittig zum Edge-Picker sitzt.
    static let cardTopGap: CGFloat = 16
    static let cardPickerGap: CGFloat = 8
    static let cardMinHeight: CGFloat = 180
    /// Seitenrand der Karte, links und rechts gleich: Edge-Picker in Ruhe + Abstand.
    static var cardInset: CGFloat { DayEdgePicker.restWidth + cardPickerGap }
}

/// Edge-Picker am rechten Rand (neues Layout): oben das Jahr, in der Mitte der Monat, unten der Tag (Kapsel), alle als
/// Punktmatrix-Zahlen und um 90° nach links gedreht. Jede Zeile einzeln nach oben/unten ziehen ändert nur diese Einheit.
/// Tipp auf die Tag-Kapsel springt auf heute. Hell: dunkle Leiste (`fillInverse`) mit hellen Zahlen, dunkel umgekehrt.
/// Unterkante liegt dort, wo die untere rechte Rundung des Hero am rechten Rand beginnt.
struct DayEdgePicker: View {
    @Environment(DayNav.self) private var nav
    @State private var haptic = 0
    @State private var dragging = false
    @State private var lastSteps = 0

    static let height: CGFloat = 300
    /// Abstand Oberkante Safe Area → Oberkante Picker.
    static var top: CGFloat { HeroLayout.height - HeroLayout.cornerRadius - height }
    /// Senkrechte Mitte des Pickers ab Oberkante Safe Area (die „Als Nächstes“-Karte richtet sich danach aus).
    static var mid: CGFloat { top + height / 2 }
    static let restWidth: CGFloat = 46
    private static let activeWidth: CGFloat = 96
    private static let stepDistance: CGFloat = 24

    private func shift(_ unit: Calendar.Component, _ n: Int) {
        let cal = Calendar.current
        guard let new = cal.date(byAdding: unit, value: n, to: nav.day),
              let d = cal.dateComponents([.day], from: cal.startOfDay(for: nav.day), to: cal.startOfDay(for: new)).day, d != 0 else { return }
        haptic &+= 1
        nav.step(d)
    }

    var body: some View {
        let w = dragging ? Self.activeWidth : Self.restWidth
        let cal = Calendar.current
        VStack(spacing: 4) {
            cell(.year, label: "Jahr", height: 56) {
                DotMatrixText(text: String(cal.component(.year, from: nav.day)), height: 11, color: Theme.onFillInverse)
            }
            cell(.month, label: "Monat", height: 52) {
                DotMatrixText(text: String(format: "%02d", cal.component(.month, from: nav.day)), height: 13, color: Theme.onFillInverse)
            }
            cell(.day, label: "Tag", height: 64) {
                // Kapsel umgekehrt zur Leiste: Fläche `onFillInverse`, Zahl `fillInverse` (17 : 1 in beiden Modi).
                DotMatrixText(text: String(cal.component(.day, from: nav.day)), height: 16, color: Theme.fillInverse)
                    .rotationEffect(.degrees(-90))
                    .frame(width: w - 8, height: 60)
                    .background(Theme.onFillInverse, in: Capsule())
            }
        }
        .frame(width: w, height: Self.height)
        .background {
            EdgePickerShape()
                .fill(Theme.fillInverse)
                .shadow(color: Theme.hairline, radius: 10, x: -2, y: 0)
        }
        .sensoryFeedback(.selection, trigger: haptic)
        .animation(.smooth(duration: 0.25), value: dragging)
    }

    private func cell<C: View>(_ unit: Calendar.Component, label: String, height: CGFloat, @ViewBuilder content: () -> C) -> some View {
        Group {
            if unit == .day { content() } else { content().rotationEffect(.degrees(-90)) }
        }
            .frame(maxWidth: .infinity, minHeight: height, maxHeight: height)
            .contentShape(Rectangle())
            .onTapGesture {
                if unit == .day { haptic &+= 1; nav.goToday() }
            }
            .gesture(
                DragGesture(minimumDistance: 6)
                    .onChanged { v in
                        if !dragging { withAnimation(.smooth(duration: 0.25)) { dragging = true } }
                        let steps = Int((v.translation.height / Self.stepDistance).rounded(.towardZero))
                        if steps != lastSteps {
                            shift(unit, steps - lastSteps)
                            lastSteps = steps
                        }
                    }
                    .onEnded { _ in
                        lastSteps = 0
                        withAnimation(.smooth(duration: 0.3)) { dragging = false }
                    }
            )
            .accessibilityElement()
            .accessibilityLabel(label)
            .accessibilityValue(value(unit))
            .accessibilityAdjustableAction { dir in shift(unit, dir == .increment ? 1 : -1) }
    }

    private func value(_ unit: Calendar.Component) -> String {
        let de = Locale(identifier: "de_DE")
        switch unit {
        case .year: return nav.day.formatted(.dateTime.year().locale(de))
        case .month: return nav.day.formatted(.dateTime.month(.wide).locale(de))
        default: return nav.day.formatted(.dateTime.weekday(.wide).day().locale(de))
        }
    }
}

/// „Heute“-Pille (neues Layout): schwebt 12 pt über dem Composer-Unterbau, solange nicht heute gewählt ist.
/// Ruhe: helle Fläche (`surface`) mit ausgegrautem Kreis rechts. Tipp: die ganze Pille kippt auf `fillInverse`
/// (hell schwarz, dunkel weiß), Schrift und Kreis werden `onFillInverse`, der Haken darin `fillInverse`.
/// Kurz darauf springt der Tag auf heute und die Pille gleitet weg.
struct TodayPill: View {
    var action: () -> Void
    @State private var checked = false

    var body: some View {
        Button {
            guard !checked else { return }
            withAnimation(.snappy(duration: 0.22)) { checked = true }
            Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(320))
                action()
            }
        } label: {
            HStack(spacing: 10) {
                Text("Heute")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(checked ? Theme.onFillInverse : Theme.onSurface)
                ZStack {
                    Circle().strokeBorder(Theme.textSoft, lineWidth: 1.5)
                        .opacity(checked ? 0 : 1)
                    Circle().fill(Theme.onFillInverse)
                        .scaleEffect(checked ? 1 : 0.3)
                        .opacity(checked ? 1 : 0)
                    Image(systemName: "checkmark")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(Theme.fillInverse)
                        .opacity(checked ? 1 : 0)
                }
                .frame(width: 20, height: 20)
            }
            .padding(.leading, 16)
            .padding(.trailing, 10)
            .frame(height: 40)
            .background(checked ? Theme.fillInverse : Theme.surface, in: Capsule())
            .overlay { Capsule().strokeBorder(Theme.hairlineSoft, lineWidth: 1).opacity(checked ? 0 : 1) }
            .shadow(color: Theme.hairline, radius: 8, y: 2)
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .sensoryFeedback(.success, trigger: checked) { _, new in new }
        .onAppear { checked = false }
        .accessibilityLabel("Heute")
        .accessibilityHint("Springt auf den heutigen Tag")
    }
}

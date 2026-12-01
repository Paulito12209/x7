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

/// Edge-Picker am rechten Rand (neues Layout): oben das Jahr, in der Mitte der Monat, unten der Tag (Kapsel mit Wochentag).
/// Jede Zeile einzeln nach oben/unten ziehen (oder tippen: obere Hälfte zurück, untere vor) ändert nur diese Einheit.
/// Tipp auf die Tag-Kapsel springt auf heute. Beim Ziehen wächst die Leiste von 46 auf 96 pt.
struct DayEdgePicker: View {
    @Environment(DayNav.self) private var nav
    @State private var haptic = 0
    @State private var dragging = false
    @State private var lastSteps = 0

    /// Höhe der früheren Datumsleiste: um diesen Wert rückt der Composer nach unten und wächst der Kopf der Übersicht.
    static let freedHeight: CGFloat = 44
    private static let restWidth: CGFloat = 46
    private static let activeWidth: CGFloat = 96
    private static let stepDistance: CGFloat = 24
    private static let de = Locale(identifier: "de_DE")

    private func shift(_ unit: Calendar.Component, _ n: Int) {
        let cal = Calendar.current
        guard let new = cal.date(byAdding: unit, value: n, to: nav.day),
              let d = cal.dateComponents([.day], from: cal.startOfDay(for: nav.day), to: cal.startOfDay(for: new)).day, d != 0 else { return }
        haptic &+= 1
        nav.step(d)
    }

    var body: some View {
        let w = dragging ? Self.activeWidth : Self.restWidth
        VStack(spacing: 2) {
            cell(.year, label: "Jahr", font: .system(size: 14, weight: .semibold), height: 40) {
                Text(nav.day.formatted(.dateTime.year().locale(Self.de))).foregroundStyle(Theme.textMuted).monospacedDigit()
            }
            cell(.month, label: "Monat", font: .system(size: 16, weight: .semibold), height: 44) {
                Text(nav.day.formatted(.dateTime.month(.abbreviated).locale(Self.de)).replacingOccurrences(of: ".", with: ""))
                    .foregroundStyle(Theme.text)
            }
            cell(.day, label: "Tag", font: .system(size: 20, weight: .bold), height: 66) {
                VStack(spacing: 0) {
                    Text(nav.day.formatted(.dateTime.weekday(.abbreviated).locale(Self.de)).replacingOccurrences(of: ".", with: ""))
                        .font(.system(size: 12, weight: .semibold))
                    Text(nav.day.formatted(.dateTime.day().locale(Self.de))).monospacedDigit()
                }
                .frame(width: w - 8, height: 62)
                .tokenFill(.accent, in: Capsule())
            }
        }
        .padding(.vertical, 60)
        .frame(width: w)
        .background {
            EdgePickerShape()
                .fill(Theme.surface)
                .overlay { EdgePickerShape().stroke(Theme.hairline, lineWidth: 1) }
                .shadow(color: Theme.hairlineSoft, radius: 8, x: -2, y: 0)
        }
        .sensoryFeedback(.selection, trigger: haptic)
        .animation(.smooth(duration: 0.25), value: dragging)
    }

    private func cell<C: View>(_ unit: Calendar.Component, label: String, font: Font, height: CGFloat, @ViewBuilder content: () -> C) -> some View {
        content()
            .font(font)
            .frame(maxWidth: .infinity, minHeight: height, maxHeight: height)
            .contentShape(Rectangle())
            .onTapGesture { location in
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
            .accessibilityLabel(label)
            .accessibilityValue(unit == .day ? nav.day.formatted(.dateTime.weekday(.wide).day().locale(Self.de)) : unit == .month ? nav.day.formatted(.dateTime.month(.wide).locale(Self.de)) : nav.day.formatted(.dateTime.year().locale(Self.de)))
            .accessibilityAdjustableAction { dir in shift(unit, dir == .increment ? 1 : -1) }
    }
}

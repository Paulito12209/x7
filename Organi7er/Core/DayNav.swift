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

/// Datumsleiste statt Reiter-Navigation (neues Layout): Pfeil links, Datum ohne Wochentag, Pfeil rechts.
/// Tipp auf das Datum springt auf heute. Icons und Schrift wie in `BottomNav` (kein Hintergrund, direkt auf dem Unterbau).
struct DateNav: View {
    @Environment(DayNav.self) private var nav
    @State private var haptic = 0

    static let height: CGFloat = 44

    var body: some View {
        HStack(spacing: 4) {
            arrow("chevron.left", label: "Vorheriger Tag") { nav.step(-1) }
            Button {
                haptic &+= 1
                nav.goToday()
            } label: {
                Text(nav.day.formatted(.dateTime.day().month(.abbreviated).year().locale(Locale(identifier: "de_DE"))))
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(Theme.text)
                    .padding(.horizontal, 8)
                    .frame(height: Self.height)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Datum")
            .accessibilityHint("Springt auf heute")
            arrow("chevron.right", label: "Nächster Tag") { nav.step(1) }
        }
        .frame(maxWidth: .infinity)
        .frame(height: Self.height)
        .sensoryFeedback(.selection, trigger: haptic)
    }

    private func arrow(_ symbol: String, label: String, action: @escaping () -> Void) -> some View {
        Button {
            haptic &+= 1
            action()
        } label: {
            Image(systemName: symbol)
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(Theme.textMuted)
                .frame(width: 44, height: Self.height)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }
}

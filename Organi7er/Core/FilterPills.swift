import SwiftUI

/// Ansichts-Filter (Entwürfe · Aktiv · Erledigt) für Termine und Aufgaben.
enum StatusFilter: String, CaseIterable, Identifiable {
    case draft, active, done
    var id: String { rawValue }
    var label: String { switch self { case .draft: "Entwürfe"; case .active: "Aktiv"; case .done: "Erledigt" } }
}

/// Gewählter Filter je Reiter. Liegt in AppRoot (dort sitzt der Tab-Container), die Screens lesen ihn.
/// Beobachtbares Objekt mit fester Referenz statt wechselnder Environment-Werte: Ein wechselnder Wert auf dem
/// Screen-Container lässt alle Screens neu rendern; das nahm dem Composer-Textfeld den Fokus (App hing).
@Observable final class StatusFilterStore {
    var events: StatusFilter = .active
    var tasks: StatusFilter = .active
}

extension EnvironmentValues {
    /// Abstand Geräterand → Oberkante des Tab-Containers (Termine, Aufgaben), für Inhalte, die darüber schweben
    /// (Rückgängig-Leiste). Setzt AppRoot, weil nur dort die Composer-Position je Gerät bekannt ist. Bleibt konstant.
    @Entry var tabContainerTop: CGFloat = 196
}

/// Tab-Container hinter dem Composer-Glas: volle Breite, vom Geräterand bis `extraHeight` über den Composer-Bereich,
/// obere Ecken gerundet, deckend getönt in der Reiterfarbe (`pair.fill`). Oben darin die Filter-Zeile, 8 pt über dem
/// Composer-Bereich. Nur die aktive Pille ist gezeichnet: Fläche `surface` mit `onSurface` (≥ 13 : 1).
/// Die übrigen Begriffe stehen direkt auf der Tönung in `pair.on`
/// (Termine Weiß auf `fillEvent` 5,9 : 1, Aufgaben Weiß auf `fillAccent` 6,7 / 5,2 : 1).
struct TabContainer: View {
    @Binding var selection: StatusFilter
    let pair: TokenPair
    /// Höhe des Composer-Bereichs (Liquid Glass) ab Geräterand.
    let areaHeight: CGFloat
    let radius: CGFloat

    /// Die aktive Pille gleitet beim Umschalten zum neuen Begriff, statt zu springen.
    @Namespace private var pillSpace

    /// Pillenhöhe und Abstände: 8 pt über dem Composer-Bereich, 8 pt bis zur Oberkante des Containers.
    static let pillHeight: CGFloat = 36
    static let gap: CGFloat = 8
    /// Überstand des Containers über den Composer-Bereich.
    static var extraHeight: CGFloat { gap + pillHeight + gap }

    var body: some View {
        VStack(spacing: 0) {
            pills.padding(.top, Self.gap)
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity)
        .frame(height: areaHeight + Self.extraHeight)
        .background(pair.fill, in: UnevenRoundedRectangle(topLeadingRadius: radius, topTrailingRadius: radius, style: .continuous))
    }

    private var pills: some View {
        HStack(spacing: 4) {
            ForEach(StatusFilter.allCases) { f in
                let active = selection == f
                Button {
                    withAnimation(.snappy) { selection = f }
                } label: {
                    Text(f.label)
                        .font(.subheadline.weight(.semibold))
                        .padding(.horizontal, 16)
                        .frame(height: Self.pillHeight)
                        .foregroundStyle(active ? Theme.onSurface : pair.on)
                        .background {
                            if active {
                                Capsule().fill(Theme.surface)
                                    .matchedGeometryEffect(id: "aktiv", in: pillSpace)
                            }
                        }
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(active ? .isSelected : [])
            }
        }
    }
}

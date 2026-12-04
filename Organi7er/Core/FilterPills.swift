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
/// obere Ecken gerundet, Liquid Glass (`.regular`, weicher als `.clear`) mit Silber-Tönung (`tabContainerTint`, hell 16 %, dunkel 20 %): Der Inhalt dahinter wird
/// weichgezeichnet, der Container hebt sich aber leise vom Inhalt und vom Composer-Bereich ab.
/// Nach oben wirft er einen 4-pt-Schein in der Reiterfarbe (reine Deko, keine Schrift darauf).
/// Oben darin die Filter-Zeile, 4 pt über dem Composer-Bereich. Nur die aktive Pille ist gezeichnet, volle Reiterfarbe
/// `pair.fill` mit `pair.on` (Termine Weiß auf `fillEvent` 5,9 : 1, Aufgaben Weiß auf `fillAccent` 6,7 / 5,2 : 1).
/// Die übrigen Begriffe treten mit `tabInactive` zurück (Regel 3: nie Weiß auf Glas). Kontrast über `bg` bzw. `surface`:
/// hell #E4E6E8 / #EDEEEF → 5,7 / 6,1 : 1, dunkel #25262A / #2C2E32 → 8,4 / 7,5 : 1.
struct TabContainer: View {
    @Binding var selection: StatusFilter
    let pair: TokenPair
    /// Höhe des Composer-Bereichs (Liquid Glass) ab Geräterand.
    let areaHeight: CGFloat
    let radius: CGFloat

    /// Die aktive Pille gleitet beim Umschalten zum neuen Begriff, statt zu springen.
    @Namespace private var pillSpace

    /// Pillenhöhe und Abstände: 4 pt über dem Composer-Bereich, 4 pt bis zur Oberkante des Containers.
    static let pillHeight: CGFloat = 28
    static let gap: CGFloat = 4
    /// Überstand des Containers über den Composer-Bereich.
    static var extraHeight: CGFloat { gap + pillHeight + gap }

    var body: some View {
        VStack(spacing: 0) {
            pills.padding(.top, Self.gap)
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity)
        .frame(height: areaHeight + Self.extraHeight)
        .glassEffect(.regular.tint(Theme.tabContainerTint), in: shape)
        .background { glow }
    }

    private var shape: UnevenRoundedRectangle {
        UnevenRoundedRectangle(topLeadingRadius: radius, topTrailingRadius: radius, style: .continuous)
    }

    /// Schein in der Reiterfarbe, auf 4 pt begrenzt, leicht nach oben versetzt. Das Innere der Form ist ausgestanzt,
    /// damit das klare Glas nicht eingefärbt wird; nach unten und zur Seite läuft der Schein aus dem Bildschirm.
    private var glow: some View {
        shape.fill(pair.fill)
            .shadow(color: pair.fill.opacity(0.56), radius: 4, y: -1.5)
            .mask {
                Rectangle()
                    .padding(-40)
                    .overlay { shape.blendMode(.destinationOut) }
                    .compositingGroup()
            }
            .allowsHitTesting(false)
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
                        .foregroundStyle(active ? pair.on : Theme.tabInactive)
                        .background {
                            if active {
                                Capsule().fill(pair.fill)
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

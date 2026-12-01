import SwiftUI

/// Menü-Symbol: sieben Punkte in zwei Reihen (Vorlage „i-menu“ im Mockup, Viewbox 24 × 24).
/// Oben zwei Paare verbundener Punkte, unten ein freier Punkt und ein verbundenes Paar.
struct MenuMark: View {
    var color: Color = Theme.text
    @Environment(\.colorScheme) private var scheme

    private static let links: [(CGPoint, CGPoint)] = [
        (CGPoint(x: 4, y: 8), CGPoint(x: 8, y: 8)),
        (CGPoint(x: 14, y: 8), CGPoint(x: 18, y: 8)),
        (CGPoint(x: 10, y: 16), CGPoint(x: 14, y: 16)),
    ]
    private static let dots: [CGPoint] = [
        CGPoint(x: 4, y: 8), CGPoint(x: 8, y: 8), CGPoint(x: 14, y: 8), CGPoint(x: 18, y: 8),
        CGPoint(x: 4, y: 16), CGPoint(x: 10, y: 16), CGPoint(x: 14, y: 16),
    ]

    var body: some View {
        Canvas { ctx, size in
            let _ = scheme   // Abhängigkeit, damit beim Hell-/Dunkelwechsel neu gezeichnet wird
            let k = size.width / 24
            var bars = Path()
            for (a, b) in Self.links {
                bars.move(to: CGPoint(x: a.x * k, y: a.y * k))
                bars.addLine(to: CGPoint(x: b.x * k, y: b.y * k))
            }
            ctx.stroke(bars, with: .color(color), style: StrokeStyle(lineWidth: 2 * k, lineCap: .round))
            for d in Self.dots {
                ctx.fill(Path(ellipseIn: CGRect(x: (d.x - 2) * k, y: (d.y - 2) * k, width: 4 * k, height: 4 * k)), with: .color(color))
            }
        }
        .frame(width: 24, height: 24)
        .accessibilityHidden(true)
    }
}

/// Schalter „neues Layout“ neben „x7“ (42 × 24 pt). Aus: bisheriges Layout.
struct LayoutSwitch: View {
    @Binding var isOn: Bool

    var body: some View {
        Button {
            withAnimation(.snappy(duration: 0.2)) { isOn.toggle() }
        } label: {
            Capsule()
                .fill(isOn ? Theme.fillAccent : Theme.fillSwitchOff)
                .frame(width: 42, height: 24)
                .overlay(alignment: .leading) {
                    Circle().fill(Theme.onFillAccent)
                        .frame(width: 18, height: 18)
                        .padding(3)
                        .offset(x: isOn ? 18 : 0)
                }
                .padding(.vertical, 10)          // Tippfläche mindestens 44 pt hoch
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Neues Layout")
        .accessibilityValue(isOn ? "An" : "Aus")
        .accessibilityAddTraits(.isToggle)
    }
}

/// Profil-Button rechts im Kopf: flache helle Fläche, kein Glas, kein Schatten.
private struct NewHeaderProfileButton: View {
    var action: () -> Void
    @AppStorage("profileImage") private var profileImage = Data()
    @AppStorage("profileName") private var profileName = ""

    var body: some View {
        Button(action: action) {
            Group {
                if !profileImage.isEmpty, let ui = UIImage(data: profileImage) {
                    Image(uiImage: ui).resizable().scaledToFill()
                } else if let initial = profileName.trimmingCharacters(in: .whitespacesAndNewlines).first {
                    Text(String(initial).uppercased()).font(.system(size: 18, weight: .semibold))
                } else {
                    Image(systemName: "person.fill").font(.system(size: 18, weight: .medium))
                }
            }
            .frame(width: 44, height: 44)
            .tokenFill(.surface, in: Circle())
            .clipShape(Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Profil")
    }
}

/// Fester Kopf des neuen Layouts. Liegt in `AppRoot` über dem Inhalt, der darunter wegscrollt.
/// Links Menü, in der Mitte „x7“ + Schalter (ab 40 pt Scrollweg stattdessen der Seitentitel), rechts Profil.
/// Hintergrund: im Ruhezustand keiner (der Hero läuft bis zum Geräterand, die Statusleiste liegt darauf),
/// beim Hochscrollen Blur mit `bg` zu 80 % über Statusleiste und Kopfzeile (kein Auslaufen).
struct NewHeaderBar: View {
    let title: String
    var openMenu: () -> Void
    var openProfile: () -> Void

    @Environment(SearchPull.self) private var search
    @AppStorage("newLayout") private var newLayout = true
    /// Höhe der Statusleiste (Oberkante dieser Kopfzeile auf dem Bildschirm).
    @State private var topInset: CGFloat = 0
    /// Höhe der Kopfzeile ohne Statusleiste: 44 pt Inhalt + 2 × 6 pt.
    private static let rowHeight: CGFloat = 56

    var body: some View {
        let collapsed = search.headerCollapsed
        HStack(spacing: 8) {
            Button(action: openMenu) {
                MenuMark(color: collapsed ? Theme.text : Theme.onHeroSilver)
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Menü öffnen")
            .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { LogoAnchor.rect = $0 }

            ZStack {
                HStack(spacing: 10) {
                    Text("x7")
                        .font(.system(size: 22, weight: .bold)).tracking(-0.4)
                        // Ruhezustand: die Kopfzeile liegt auf dem dunklen Hero, dort helle Schrift (beide Modi).
                        .foregroundStyle(collapsed ? Theme.text : Theme.onHeroSilver)
                    LayoutSwitch(isOn: $newLayout)
                }
                .opacity(collapsed ? 0 : 1)
                .offset(y: collapsed ? -8 : 0)
                .allowsHitTesting(!collapsed)
                .accessibilityHidden(collapsed)

                Text(title)
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(Theme.text)
                    .lineLimit(1)
                    .opacity(collapsed ? 1 : 0)
                    .offset(y: collapsed ? 0 : 6)
                    .accessibilityHidden(!collapsed)
            }
            .animation(.easeOut(duration: 0.25), value: collapsed)
            .frame(maxWidth: .infinity)

            NewHeaderProfileButton(action: openProfile)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 6) // Inhalt (44 pt) mittig in der Kopfzeile
        .background(alignment: .top) {
            // Wie Outlook: im Ruhezustand liegt die Statusleiste direkt auf dem Hero (kein eigenes Band, keine Kante).
            // Beim Hochscrollen (`collapsed`) erscheint der Blur über Statusleiste und Kopfzeile. Kein Auslaufen.
            ZStack {
                Rectangle().fill(.ultraThinMaterial)
                Theme.bg.opacity(0.8)
            }
            .opacity(collapsed ? 1 : 0)
            .frame(height: topInset + Self.rowHeight)
            .offset(y: -topInset)
            .animation(.easeOut(duration: 0.25), value: collapsed)
            .allowsHitTesting(false)
        }
        .overlay(alignment: .top) {
            // Misst die Oberkante der Kopfzeile = Höhe der Statusleiste.
            Color.clear.frame(height: 0)
                .onGeometryChange(for: CGFloat.self) { $0.frame(in: .global).minY } action: { topInset = max($0, 0) }
        }
    }
}

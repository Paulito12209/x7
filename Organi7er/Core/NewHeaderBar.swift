import SwiftUI

/// Punkte mit fließenden Verbindungen (wie Tropfen, die sich berühren): Kreise plus eine schmale, nach innen gewölbte
/// Taille zwischen verbundenen Punkten. Koordinaten in einem 25 × 25-Raster; Punktdurchmesser 5 pt.
struct DotMarkShape: Shape {
    struct Dot { var x: CGFloat; var y: CGFloat; var r: CGFloat = 2.5 }
    var dots: [Dot]
    /// Verbundene Paare (Indizes in `dots`, gleiche Zeile).
    var links: [(Int, Int)]
    /// Halbe Dicke der Taille als Anteil des Radius.
    var neck: CGFloat = 0.42
    /// Zusätzlicher Radius-Faktor je Punkt (für das Schimmern), sonst 1.
    var scale: [CGFloat] = []

    static let grid: CGFloat = 25

    func path(in rect: CGRect) -> Path {
        let k = min(rect.width, rect.height) / Self.grid
        let ox = rect.midX - Self.grid * k / 2, oy = rect.midY - Self.grid * k / 2
        func pt(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: ox + x * k, y: oy + y * k) }
        func rad(_ i: Int) -> CGFloat { dots[i].r * (scale.indices.contains(i) ? scale[i] : 1) * k }
        // Teile per `union` verbinden: Überlappungen bleiben gefüllt, egal in welcher Richtung die Teilpfade laufen.
        var out = Path()
        for (i, d) in dots.enumerated() {
            let c = pt(d.x, d.y), r = rad(i)
            out = out.union(Path(ellipseIn: CGRect(x: c.x - r, y: c.y - r, width: 2 * r, height: 2 * r)))
        }
        for (a, b) in links {
            var p = Path()
            // Taille in beliebiger Richtung: u = Achse A → B, v = senkrecht dazu.
            let A = pt(dots[a].x, dots[a].y), B = pt(dots[b].x, dots[b].y)
            let ra = rad(a), rb = rad(b)
            let dx = B.x - A.x, dy = B.y - A.y, len = max(hypot(dx, dy), 0.001)
            let u = CGPoint(x: dx / len, y: dy / len), v = CGPoint(x: -u.y, y: u.x)
            func at(_ o: CGPoint, _ cu: CGFloat, _ cv: CGFloat) -> CGPoint {
                CGPoint(x: o.x + u.x * cu + v.x * cv, y: o.y + u.y * cu + v.y * cv)
            }
            let r = min(ra, rb), n = r * neck
            let th = CGFloat.pi * 0.3   // Ansatz der Taille: 54° neben der Achse
            let M = CGPoint(x: (A.x + B.x) / 2, y: (A.y + B.y) / 2)
            // Quadratische Kurve: Scheitel genau `n` neben der Achse -> Kontrollpunkt bei 2n − r·sinθ.
            let c = 2 * n - r * sin(th)
            let p1 = at(A, ra * cos(th), -ra * sin(th)), p2 = at(B, -rb * cos(th), -rb * sin(th))
            let p3 = at(B, -rb * cos(th), rb * sin(th)), p4 = at(A, ra * cos(th), ra * sin(th))
            p.move(to: p1)
            p.addQuadCurve(to: p2, control: at(M, 0, -c))
            p.addLine(to: p3)
            p.addQuadCurve(to: p4, control: at(M, 0, c))
            p.closeSubpath()
            out = out.union(p)
        }
        return out
    }

    /// Menü: oben zwei verbundene Paare, unten ein freier Punkt und ein Paar.
    static let menu = DotMarkShape(
        dots: [Dot(x: 2.5, y: 8.25), Dot(x: 8.7, y: 8.25), Dot(x: 15.8, y: 8.25), Dot(x: 22.0, y: 8.25),
               Dot(x: 2.5, y: 16.75), Dot(x: 9.6, y: 16.75), Dot(x: 15.8, y: 16.75)],
        links: [(0, 1), (2, 3), (5, 6)])

    /// Diktat (eigenes Symbol, gleiche 7 Punkte): Sechseck um einen einzelnen Mittelpunkt. Oben ein waagrechtes Paar,
    /// links und rechts je ein Punkt, der schräg nach unten mit dem Punkt darunter verbunden ist. Abstand zur Mitte 7 pt.
    static let dictation: DotMarkShape = {
        let c: CGFloat = 12.5, R: CGFloat = 7, h = R * 0.866
        return DotMarkShape(
            dots: [Dot(x: c - R / 2, y: c - h), Dot(x: c + R / 2, y: c - h),   // oben links, oben rechts
                   Dot(x: c - R, y: c), Dot(x: c + R, y: c),                   // links, rechts
                   Dot(x: c - R / 2, y: c + h), Dot(x: c + R / 2, y: c + h),   // unten links, unten rechts
                   Dot(x: c, y: c)],                                            // Mitte, frei
            links: [(0, 1), (2, 4), (3, 5)])
    }()
}

/// Menü-Symbol (Punkte mit fließenden Verbindungen, 25 × 25 pt).
struct MenuMark: View {
    var color: Color = Theme.text

    var body: some View {
        DotMarkShape.menu
            .fill(color)
            .frame(width: 25, height: 25)
            .accessibilityHidden(true)
    }
}

/// Diktat-Symbol: gedrehte Menüform mit Mittelpunkt in dunklem, flüssigem Silber. Ein langsam wandernder Glanz und ein
/// leichtes Atmen der Punkte (je Punkt versetzt) lassen es schimmern. `active` (Diktat läuft) atmet etwas kräftiger.
struct DictationMark: View {
    var active = false
    /// „Bewegung reduzieren“: Schimmer anhalten (spart außerdem die 30 Bilder/s im Dauerlauf).
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30, paused: reduceMotion)) { tl in
            let t = tl.date.timeIntervalSinceReferenceDate
            let base = DotMarkShape.dictation
            let amp: CGFloat = active ? 0.09 : 0.045
            let scale = base.dots.indices.map { i in 1 + amp * CGFloat(sin(t * 2 * .pi / 2.4 + Double(i) * 0.9)) }
            // Glanz wandert in 4 s einmal diagonal über das Symbol.
            let phase = CGFloat((t / 4).truncatingRemainder(dividingBy: 1))
            let sx = -1 + 2 * phase
            DotMarkShape(dots: base.dots, links: base.links, scale: scale)
                .fill(LinearGradient(
                    stops: [.init(color: Theme.silverInkDeep, location: 0),
                            .init(color: Theme.silverInkLight, location: 0.5),
                            .init(color: Theme.silverInkDeep, location: 1)],
                    startPoint: UnitPoint(x: sx, y: sx),
                    endPoint: UnitPoint(x: sx + 1.4, y: sx + 1.4)))
        }
        .frame(width: 25, height: 25)
        .accessibilityHidden(true)
    }
}

/// Schalter „neues Layout“ im Menü unter den Reitern (42 × 24 pt). Aus: bisheriges Layout.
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
                .padding(.vertical, 8)           // Container 40 pt hoch (24 + 2 × 8)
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
                if let ui = ImageCache.image(profileImage) {
                    Image(uiImage: ui).resizable().scaledToFill()
                } else if let initial = profileName.trimmingCharacters(in: .whitespacesAndNewlines).first {
                    Text(String(initial).uppercased()).font(.system(size: 18, weight: .semibold))
                } else {
                    Image(systemName: "person.fill").font(.system(size: 18, weight: .medium))
                }
            }
            .frame(width: 40, height: 40)
            .tokenFill(.surface, in: Circle())
            .clipShape(Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Profil")
    }
}

/// Fester Kopf des neuen Layouts. Liegt in `AppRoot` über dem Inhalt, der darunter wegscrollt.
/// Links Menü, in der Mitte „x7“ (ab 40 pt Scrollweg stattdessen der Seitentitel), rechts Profil.
/// Hintergrund: im Ruhezustand keiner (der Hero läuft bis zum Geräterand, die Statusleiste liegt darauf),
/// beim Hochscrollen Blur mit `bg` zu 80 % über Statusleiste und Kopfzeile (kein Auslaufen).
struct NewHeaderBar: View {
    let title: String
    var openMenu: () -> Void
    var openProfile: () -> Void

    @Environment(SearchPull.self) private var search
    /// Höhe der Statusleiste (Oberkante dieser Kopfzeile auf dem Bildschirm).
    @State private var topInset: CGFloat = 0
    /// Höhe der Kopfzeile ohne Statusleiste: 40 pt Inhalt + 2 × 6 pt.
    private static let rowHeight: CGFloat = 52

    var body: some View {
        let collapsed = search.headerCollapsed
        HStack(spacing: 8) {
            Button(action: openMenu) {
                MenuMark(color: collapsed ? Theme.text : Theme.onHeroSilver)
                    .frame(width: 40, height: 40)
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
        .padding(.vertical, 6) // Inhalt (40 pt) mittig in der Kopfzeile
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
        // 4 pt näher an die Statusleiste, damit es so nativ wie möglich aussieht. Zuletzt, damit Blur und Messung mitwandern.
        .offset(y: -4)
    }
}

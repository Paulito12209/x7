import SwiftUI

/// Silber-Fläche für Composer-Zeile und Diktat-Knopf, die auf dem Liquid-Glass-Composer-Bereich liegen
/// (kein Glas auf Glas, kein Rand, kein äußerer Schatten; 2-pt-Innenschatten). Fläche `fillComposerTop/Bottom` → Schrift `onFillComposer`.
/// Darauf ein sehr dezentes Punktraster (Anklang an die Hero-Landschaft).
/// `glow`: ein heller Schein wandert langsam und zufällig wirkend durch die Fläche (Diktat-Knopf).
struct SilverSurface<S: InsettableShape>: ViewModifier {
    let shape: S
    /// Verlauf oben → unten (Diktat-Knopf). Ohne: einfarbig `fillComposerTop` (Composer-Zeile, wirkt sonst wie Schatten von oben).
    var gradient = false
    var glow = false

    func body(content: Content) -> some View {
        content
            .background {
                ZStack {
                    // Innerer Schatten (2 pt): Rand leicht dunkler, nach innen die volle Fläche.
                    if gradient {
                        shape.fill(LinearGradient(colors: [Theme.fillComposerTop, Theme.fillComposerBottom], startPoint: .top, endPoint: .bottom)
                            .shadow(.inner(color: Theme.shadow, radius: 2)))
                    } else {
                        shape.fill(Theme.fillComposerTop.shadow(.inner(color: Theme.shadow, radius: 2)))
                    }
                    if glow { ComposerGlow() }
                    ComposerDots()
                }
                .clipShape(shape)
            }
    }
}

/// Punktraster: 1-pt-Punkte im 6-pt-Abstand, Deckkraft folgt einer flachen Welle und nimmt nach unten zu.
private struct ComposerDots: View {
    @Environment(\.colorScheme) private var colorScheme // Canvas neu zeichnen beim Umschalten (CLAUDE.md Regel 5)

    var body: some View {
        Canvas { ctx, size in
            _ = colorScheme
            let step: CGFloat = 6
            var y = step / 2
            while y < size.height {
                var x = step / 2
                while x < size.width {
                    let wave = 0.5 + 0.5 * sin(x / size.width * .pi * 2.2 + y / max(size.height, 1) * 1.6)
                    let alpha = (0.25 + 0.75 * (y / max(size.height, 1))) * (0.35 + 0.65 * wave)
                    ctx.opacity = alpha
                    ctx.fill(Path(ellipseIn: CGRect(x: x - 0.5, y: y - 0.5, width: 1, height: 1)), with: .color(Theme.dotComposer))
                    x += step
                }
                y += step
            }
        }
        .allowsHitTesting(false)
    }
}

/// Weicher heller Fleck, der langsam auf einer Lissajous-artigen Bahn wandert (wirkt zufällig, wiederholt sich kaum).
/// „Bewegung reduzieren“: steht still in der oberen linken Hälfte.
private struct ComposerGlow: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        GeometryReader { geo in
            TimelineView(.animation(minimumInterval: 1.0 / 30, paused: reduceMotion)) { tl in
                let t = reduceMotion ? 0 : tl.date.timeIntervalSinceReferenceDate
                let x = 0.5 + 0.24 * sin(t * 0.53) + 0.10 * sin(t * 1.37 + 1.3)
                let y = 0.45 + 0.22 * sin(t * 0.71 + 0.8) + 0.10 * sin(t * 1.13 + 2.1)
                let d = geo.size.width * 0.9
                RadialGradient(colors: [Theme.glowComposer, Theme.glowComposer.opacity(0)],
                               center: .center, startRadius: 0, endRadius: d / 2)
                    .frame(width: d, height: d)
                    .position(x: geo.size.width * x, y: geo.size.height * y)
            }
        }
        .allowsHitTesting(false)
    }
}

extension View {
    func silverSurface<S: InsettableShape>(in shape: S, gradient: Bool = false, glow: Bool = false) -> some View {
        modifier(SilverSurface(shape: shape, gradient: gradient, glow: glow))
    }
}

import SwiftUI

/// Die „7“ aus Kugeln und Stegen (108er-Raster, identisch zum Android-Icon).
struct SevenMark: View {
    var color: Color = Theme.text
    private static let dots: [CGPoint] = [
        .init(x: 41.11, y: 29.58), .init(x: 53.89, y: 29.58), .init(x: 66.84, y: 29.58),
        .init(x: 62.97, y: 41.84), .init(x: 59.4, y: 54),
        .init(x: 56.61, y: 66.27), .init(x: 56.1, y: 78.42),
    ]
    var body: some View {
        Canvas { ctx, size in
            let k = size.width / 108
            for (a, b) in [(0, 1), (3, 4), (5, 6)] {
                var p = Path()
                p.move(to: .init(x: Self.dots[a].x * k, y: Self.dots[a].y * k))
                p.addLine(to: .init(x: Self.dots[b].x * k, y: Self.dots[b].y * k))
                ctx.stroke(p, with: .color(color), lineWidth: 3.64 * k)
            }
            for d in Self.dots {
                let r = 5.34 * k
                ctx.fill(Path(ellipseIn: .init(x: d.x * k - r, y: d.y * k - r, width: 2 * r, height: 2 * r)), with: .color(color))
            }
        }
        .aspectRatio(1, contentMode: .fit)
    }
}

/// Position des Kopfzeilen-Logos (globale Koordinaten); der Ladebildschirm landet exakt dort.
enum LogoAnchor { nonisolated(unsafe) static var rect: CGRect = .zero }

/// Logo-Kachel der Kopfzeile: weiße Kachel, schwarze „7“.
struct LogoTile: View {
    var body: some View {
        // Kontrast-Umkehr: im Hellmodus dunkle Kachel mit heller „7“, im Dunkelmodus weiße Kachel mit dunkler „7“.
        SevenMark(color: Theme.onFillInverse).padding(6)
            .frame(width: 42, height: 42)
            .background(Theme.fillInverse, in: .rect(cornerRadius: 12.6))
            .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { LogoAnchor.rect = $0 }
            .accessibilityLabel("X7")
    }
}

import SwiftUI

/// Ziffern in Punktmatrix-Optik (5×7-Raster je Ziffer, wie eine LED-Anzeige), per `Canvas` gezeichnet.
/// `height` ist die sichtbare Höhe der Ziffern in pt (≈ 0,7 × Schriftgröße der Schrift, die sie ersetzen).
/// Farbe wird erst beim Zeichnen aufgelöst (liest `colorScheme`), damit der Hell-/Dunkelwechsel neu zeichnet.
struct DotMatrixText: View {
    let text: String
    var height: CGFloat = 29.6
    var color: Color = Theme.text

    @Environment(\.colorScheme) private var colorScheme

    private static let cols = 5
    private static let rows = 7
    /// Punktdurchmesser als Anteil des Rasterabstands, Lücke zwischen Ziffern in Rasterspalten.
    private static let glyphGap: CGFloat = 1.5

    private static let glyphs: [Character: [String]] = [
        "0": ["01110", "10001", "10011", "10101", "11001", "10001", "01110"],
        "1": ["00100", "01100", "00100", "00100", "00100", "00100", "01110"],
        "2": ["01110", "10001", "00001", "00010", "00100", "01000", "11111"],
        "3": ["11110", "00001", "00001", "01110", "00001", "00001", "11110"],
        "4": ["00010", "00110", "01010", "10010", "11111", "00010", "00010"],
        "5": ["11111", "10000", "11110", "00001", "00001", "10001", "01110"],
        "6": ["00110", "01000", "10000", "11110", "10001", "10001", "01110"],
        "7": ["11111", "00001", "00010", "00100", "01000", "01000", "01000"],
        "8": ["01110", "10001", "10001", "01110", "10001", "10001", "01110"],
        "9": ["01110", "10001", "10001", "01111", "00001", "00010", "01100"],
        ":": ["0", "0", "1", "0", "1", "0", "0"],   // schmal: eine Spalte
        "-": ["00000", "00000", "00000", "01110", "00000", "00000", "00000"],
    ]

    private var chars: [Character] { text.filter { Self.glyphs[$0] != nil } }
    /// Kleine Größen: größere Punkte, sonst wird das Raster zu fein.
    private var dotRatio: CGFloat { height < 12 ? 0.86 : 0.72 }
    private var pitch: CGFloat { height / (CGFloat(Self.rows - 1) + dotRatio) }

    /// Spalten eines Zeichens (Ziffern 5, Doppelpunkt 1).
    private static func width(_ ch: Character) -> Int { glyphs[ch]?.first?.count ?? cols }

    private var size: CGSize {
        let n = CGFloat(chars.count)
        guard n > 0 else { return .zero }
        let columns = CGFloat(chars.reduce(0) { $0 + Self.width($1) })
        let w = (columns + (n - 1) * Self.glyphGap - 1) * pitch + pitch * dotRatio
        return CGSize(width: w, height: height)
    }

    var body: some View {
        let s = size
        let pitch = pitch
        let d = pitch * dotRatio
        Canvas { ctx, _ in
            let _ = colorScheme   // Abhängigkeit, damit beim Umschalten neu gezeichnet wird
            var x0: CGFloat = 0
            for ch in chars {
                guard let g = Self.glyphs[ch] else { continue }
                for (r, row) in g.enumerated() {
                    for (c, bit) in row.enumerated() where bit == "1" {
                        let rect = CGRect(x: x0 + CGFloat(c) * pitch, y: CGFloat(r) * pitch, width: d, height: d)
                        ctx.fill(Path(ellipseIn: rect), with: .color(color))
                    }
                }
                x0 += (CGFloat(Self.width(ch)) + Self.glyphGap) * pitch
            }
        }
        .frame(width: s.width, height: s.height)
        .accessibilityLabel(text)
    }
}

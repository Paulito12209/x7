import SwiftUI

/// Ladebildschirm wie Android (< 4 s): die „7“ pulsiert, wandert hoch und nach links auf das Kopfzeilen-Logo,
/// wird zur Kachel, daneben wird „X7“ getippt und wieder weggeradiert, dann blendet alles aus.
struct SplashView: View {
    var onFinished: () -> Void
    @State private var start = Date()
    private let word = Array("X7")
    private let pulseCycle = 0.75, typeMs = 0.12, eraseMs = 0.08, hold = 0.7, fadeT = 0.22
    private let markSize: CGFloat = 200

    private func seg(_ t: Double, _ from: Double, _ dur: Double) -> Double { min(max((t - from) / dur, 0), 1) }
    private func ease(_ x: Double) -> Double { x * x * (3 - 2 * x) }

    var body: some View {
        TimelineView(.animation) { tl in
            let t = tl.date.timeIntervalSince(start)
            let n = Double(word.count)
            let pulseEnd = 2 * pulseCycle
            let pulse = t < pulseEnd ? 1 + 0.10 * (0.5 - 0.5 * cos(2 * .pi * t / pulseCycle)) : 1
            let up = ease(seg(t, pulseEnd, 0.4)), left = ease(seg(t, pulseEnd + 0.4, 0.4))
            let tile = seg(t, pulseEnd + 0.55, 0.25)
            let typeStart = pulseEnd + 0.8, typeEnd = typeStart + n * typeMs
            let flashStart = typeEnd + 0.1, eraseStart = flashStart + hold, eraseEnd = eraseStart + n * eraseMs
            let typed: Int = t < typeStart ? 0 : t < eraseStart ? min(word.count, Int((t - typeStart) / typeMs) + 1) : max(0, word.count - Int((t - eraseStart) / eraseMs) - 1)
            let flash = t < flashStart ? 0 : t < flashStart + 0.12 ? seg(t, flashStart, 0.12) : t < flashStart + 0.26 ? 1 - seg(t, flashStart + 0.12, 0.14) : 0
            let fade = 1 - seg(t, eraseEnd + 0.04, fadeT)
            GeometryReader { geo in
                let g = geo.frame(in: .global)
                let target = LogoAnchor.rect == .zero ? CGRect(x: g.minX + 18, y: g.minY + 70, width: 42, height: 42) : LogoAnchor.rect
                let finalScale = target.width / markSize
                let shrink = 0.5 * up + 0.5 * left
                let s = pulse * (1 - (1 - finalScale) * shrink)
                ZStack {
                    // Folgt dem Modus und landet exakt auf der Logo-Kachel (fillInverse / onFillInverse).
                    Theme.bg
                    ZStack {
                        RoundedRectangle(cornerRadius: markSize * 0.3).fill(Theme.fillInverse.opacity(tile))
                        SevenMark(color: tile > 0.5 ? Theme.onFillInverse : Theme.text)
                    }
                    .frame(width: markSize, height: markSize)
                    .scaleEffect(s)
                    .position(x: g.width / 2 + (target.midX - g.minX - g.width / 2) * left,
                              y: g.height / 2 + (target.midY - g.minY - g.height / 2) * up)
                    Text(String(word.prefix(typed)))
                        .font(.system(size: 22, weight: .medium))
                        .foregroundStyle(flash > 0 ? Theme.textSoft.opacity(0.6 + 0.4 * (1 - flash)) : Theme.text)
                        .frame(height: target.height)
                        .position(x: target.maxX - g.minX + 12 + 30, y: target.midY - g.minY)
                }
                .opacity(fade)
            }
            .ignoresSafeArea()
            .allowsHitTesting(fade > 0.01)
            .onChange(of: t > eraseEnd + 0.04 + fadeT) { _, done in if done { onFinished() } }
        }
    }
}

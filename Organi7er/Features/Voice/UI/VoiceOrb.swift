import SwiftUI

/// Großer animierter Orb. Verhalten je Zustand: idle ruhig, listening atmet mit „Pegel“,
/// thinking dreht schnell, speaking pulsiert stark.
struct VoiceOrb: View {
    var state: VoiceState

    private let palette: [Color] = [
        Color(hex: 0xFF4FA3), Color(hex: 0x8B5CF6), Color(hex: 0x3B82F6),
        Color(hex: 0xFF9F1C), Color(hex: 0x22C55E), Color(hex: 0xFF4FA3)
    ]

    var body: some View {
        TimelineView(.animation) { context in
            let t = context.date.timeIntervalSinceReferenceDate
            let (speed, amp, base): (Double, Double, Double) = switch state {
            case .idle: (10, 0.02, 0.9)
            case .listening: (40, 0.08, 1.0)
            case .thinking: (220, 0.04, 0.92)
            case .speaking: (90, 0.16, 1.05)
            }
            // Zusammengesetzte Sinus-Wellen wirken wie ein Pegel.
            let level = (sin(t * 3.1) + sin(t * 5.3 + 1) * 0.6 + sin(t * 1.7 + 2) * 0.4) / 2.0
            let scale = base + amp * level
            ZStack {
                Circle()
                    .fill(AngularGradient(colors: palette, center: .center, angle: .degrees(t * speed)))
                    .blur(radius: 36)
                    .opacity(0.7)
                    .scaleEffect(scale * 1.15)
                Circle()
                    .fill(AngularGradient(colors: palette, center: .center, angle: .degrees(-t * speed * 0.7)))
                    .blur(radius: 10)
                    .scaleEffect(scale * 0.8)
                    .glassEffect(.clear, in: .circle)
                if state == .thinking {
                    Circle()
                        .trim(from: 0, to: 0.25)
                        .stroke(Theme.text.opacity(0.8), style: StrokeStyle(lineWidth: 3, lineCap: .round))
                        .rotationEffect(.degrees(t * 280))
                        .scaleEffect(0.95)
                }
            }
            .animation(.smooth(duration: 0.4), value: state)
        }
        .frame(width: 240, height: 240)
        .accessibilityHidden(true)
    }
}

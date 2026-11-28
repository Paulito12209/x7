import SwiftUI

/// Such-Overlay: wächst aus der Such-Pille zur ganzen Seite. Der Inhalt blendet erst danach
/// von 0 auf 100 % Deckkraft ein. Die Schriftgröße wird nie animiert (siehe PLAN-SUCHE.md).
struct SearchOverlay: View {
    @Environment(SearchPull.self) private var search
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        GeometryReader { geo in
            let full = geo.frame(in: .global)
            let pill = search.pillFrame == .zero
                ? CGRect(x: full.maxX - 150, y: full.minY + 60, width: 140, height: 42)
                : search.pillFrame
            let originX = pill.minX - full.minX
            let originY = pill.minY - full.minY
            let startFill = search.openedByPull ? Theme.fillSearchPull : Theme.fillPill

            ZStack(alignment: .topLeading) {
                // Fläche: reine Form, kein Glas während des Morphs.
                RoundedRectangle(cornerRadius: search.expanded ? 0 : pill.height / 2, style: .continuous)
                    .fill(Theme.bg)
                    .overlay {
                        RoundedRectangle(cornerRadius: search.expanded ? 0 : pill.height / 2, style: .continuous)
                            .fill(startFill)
                            .opacity(search.tint)
                    }
                    .frame(width: search.expanded ? full.width : pill.width,
                           height: search.expanded ? full.height : pill.height)
                    .offset(x: search.expanded ? 0 : originX, y: search.expanded ? 0 : originY)
                    // Beim Schließen durchsichtig werdend schrumpfen: die Seite scheint sofort durch.
                    .opacity(search.surfaceVisible ? 1 : 0)

                // Inhalt in Endgröße, nur die Deckkraft wird animiert.
                SearchContent()
                    .frame(width: full.width, height: full.height, alignment: .top)
                    .opacity(search.contentVisible ? 1 : 0)
                    .allowsHitTesting(search.phase == .open)
            }
            .frame(width: full.width, height: full.height, alignment: .topLeading)
        }
        .ignoresSafeArea()
        .opacity(search.phase == .closed ? 0 : 1)
        .allowsHitTesting(search.isActive)
        .onAppear { search.safeTop = Self.topInset }
        .onChange(of: reduceMotion, initial: true) { _, new in search.reduceMotion = new }
    }

    /// Oberer Sicherheitsbereich des Fensters. Nur beim Erscheinen gelesen, nie im `body`.
    private static var topInset: CGFloat {
        UIApplication.shared.connectedScenes
            .compactMap { ($0 as? UIWindowScene)?.keyWindow }
            .first?.safeAreaInsets.top ?? 47
    }
}

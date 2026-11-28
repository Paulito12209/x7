import SwiftUI

/// Beschriftung für Auswahl-Menüs rechts neben Titeln und Abschnittsüberschriften:
/// nur Wort + kleines Chevron-Symbol (auf/ab), keine Pille, keine Fläche.
/// Nutzung: `Menu { … } label: { InlineMenuLabel("Alle") }`.
struct InlineMenuLabel: View {
    let text: String
    init(_ text: String) { self.text = text }

    var body: some View {
        HStack(spacing: 4) {
            Text(text)
                .font(.system(size: 15, weight: .medium))
            Image(systemName: "chevron.up.chevron.down")
                .font(.system(size: 11, weight: .semibold))
        }
        .foregroundStyle(Theme.textMuted)
        .contentShape(Rectangle())
    }
}

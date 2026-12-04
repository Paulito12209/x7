import SwiftUI

extension TextField where Label == Text {
    /// Textfeld mit lesbarem Platzhalter in `textPlaceholder` (hell ≥ 4,9 : 1, dunkel auch auf der Sheet-Zelle
    /// #2C2C2E noch 5,2 : 1). Das Systemgrau als Platzhalter erreicht im Dunkelmodus nur etwa 2,5 : 1.
    init(themed title: String, text: Binding<String>, axis: Axis = .horizontal) {
        self.init(title, text: text, prompt: Text(title).foregroundStyle(Theme.textPlaceholder), axis: axis)
    }
}

/// Suchfeld der Reiterseiten (Notizen, Kontakte): Lupe, Eingabe, Löschen-Knopf, Liquid-Glass-Kapsel.
/// Platzhalter und Icons in `textSoft` (dunkel 6,4 : 1, hell 5,3 : 1 auf `bg`), Eingabe in `text`.
struct SearchField: View {
    let prompt: String
    @Binding var text: String

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass").foregroundStyle(Theme.textSoft)
            TextField(prompt, text: $text, prompt: Text(prompt).foregroundStyle(Theme.textSoft))
                .foregroundStyle(Theme.text)
                .submitLabel(.search)
            if !text.isEmpty {
                Button { text = "" } label: {
                    Image(systemName: "xmark.circle.fill").foregroundStyle(Theme.textSoft)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Suche leeren")
            }
        }
        .padding(.horizontal, 14)
        .frame(height: 44)
        .glassEffect(.regular, in: .capsule)
    }
}

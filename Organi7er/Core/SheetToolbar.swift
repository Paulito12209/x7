import SwiftUI

/// Toolbar-Knöpfe der Sheets als Symbole statt Text, damit der Titel auch auf schmalen Geräten (iPhone SE)
/// ganz lesbar bleibt. Der Text bleibt als Bedienungshilfe-Beschriftung (VoiceOver).
/// Farben auf Liquid Glass (Regel 3): ✕ in `text`, ✓ in `textAccent` (beide ≥ 4,5 : 1 auf hellem wie dunklem Glas).

/// ✕ links: schließt ohne zu speichern (Abbrechen, Verwerfen).
struct SheetCancelItem: ToolbarContent {
    var label = "Abbrechen"
    let action: () -> Void

    var body: some ToolbarContent {
        ToolbarItem(placement: .cancellationAction) {
            Button(action: action) {
                Image(systemName: "xmark").fontWeight(.semibold).foregroundStyle(Theme.text)
            }
            .accessibilityLabel(label)
        }
    }
}

/// ✓ rechts: übernimmt (Speichern, Planen, Fertig).
struct SheetConfirmItem: ToolbarContent {
    var label = "Speichern"
    var disabled = false
    let action: () -> Void

    var body: some ToolbarContent {
        ToolbarItem(placement: .confirmationAction) {
            Button(action: action) {
                Image(systemName: "checkmark").fontWeight(.semibold)
                    .foregroundStyle(disabled ? Theme.textSoft : Theme.textAccent)
            }
            .disabled(disabled)
            .accessibilityLabel(label)
        }
    }
}

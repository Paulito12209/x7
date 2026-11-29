import SwiftUI

enum AppTab: Int, CaseIterable, Identifiable {
    case overview, events, tasks, notes, contacts
    var id: Int { rawValue }
    var title: String { ["Übersicht", "Termine", "Aufgaben", "Notizen", "Kontakte"][rawValue] }
    var icon: String { ["square.grid.2x2", "calendar", "checklist", "doc.text", "person.2"][rawValue] }
    var iconFilled: String { ["square.grid.2x2.fill", "calendar", "checklist", "doc.text.fill", "person.2.fill"][rawValue] }
    /// Typ, den der Composer auf diesem Reiter vorauswählt.
    var defaultEntry: EntryType { [.note, .event, .task, .note, .event][rawValue] }
    /// Ausgangsfarbe je Reiter (Edge Picker und Composer-Verlauf).
    /// Fläche + Schrift der Reiterfarbe (Senden-Button, Edge Picker).
    var pair: TokenPair {
        switch self {
        case .overview: .silver   // Dunkel-Silber
        case .events: .event      // Navy-Blau
        case .tasks: .accent      // Blau
        case .notes: .gold        // Gold (Schrift Navy)
        case .contacts: .contact  // Grün
        }
    }
    var tint: Color { pair.fill }
}

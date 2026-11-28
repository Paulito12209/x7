import SwiftUI

enum AppTab: Int, CaseIterable, Identifiable {
    case overview, events, tasks, notes
    var id: Int { rawValue }
    var title: String { ["Übersicht", "Termine", "Aufgaben", "Notizen"][rawValue] }
    var icon: String { ["house", "calendar", "checklist", "doc.text"][rawValue] }
    var iconFilled: String { ["house.fill", "calendar", "checklist", "doc.text.fill"][rawValue] }
    /// Typ, den der Composer auf diesem Reiter vorauswählt.
    var defaultEntry: EntryType { [.note, .event, .task, .note][rawValue] }
    /// Ausgangsfarbe je Reiter (Edge Picker und Composer-Verlauf).
    /// Fläche + Schrift der Reiterfarbe (Senden-Button, Edge Picker).
    var pair: TokenPair {
        switch self {
        case .overview: .silver   // Dunkel-Silber
        case .events: .event      // Navy-Blau
        case .tasks: .accent      // Blau
        case .notes: .gold        // Gold (Schrift Navy)
        }
    }
    var tint: Color { pair.fill }
}

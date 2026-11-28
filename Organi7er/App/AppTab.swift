import SwiftUI

enum AppTab: Int, CaseIterable, Identifiable {
    case overview, events, tasks, notes, contacts
    var id: Int { rawValue }
    var title: String { ["Übersicht", "Termine", "Aufgaben", "Notizen", "Kontakte"][rawValue] }
    var icon: String { ["house", "calendar", "checklist", "doc.text", "person.2"][rawValue] }
    var iconFilled: String { ["house.fill", "calendar", "checklist", "doc.text.fill", "person.2.fill"][rawValue] }
    /// Typ, den der Composer auf diesem Reiter vorauswählt.
    var defaultEntry: EntryType { [.note, .event, .task, .note, .event][rawValue] }
    /// Ausgangsfarbe je Reiter (Edge Picker und Composer-Verlauf).
    var tint: Color {
        switch self {
        case .overview: Color(hex: 0x4B5159)   // Dunkel-Silber (heller: 0x5E656E)
        case .events: Color(hex: 0x3F63A8)     // Navy-Blau, etwas heller als Theme.navyLight für dunklen Grund
        case .tasks: Theme.primary             // Blau
        case .notes: Color(hex: 0xB8901F)      // Gold
        case .contacts: Color(hex: 0x2F8F5B)   // Grün
        }
    }
}

import SwiftUI

enum AppTab: Int, CaseIterable, Identifiable {
    case overview, events, tasks, notes
    var id: Int { rawValue }
    var title: String { ["Übersicht", "Termine", "Aufgaben", "Notizen"][rawValue] }
    var icon: String { ["house", "calendar", "checklist", "doc.text"][rawValue] }
    var iconFilled: String { ["house.fill", "calendar", "checklist", "doc.text.fill"][rawValue] }
    /// Typ, den der Composer auf diesem Reiter vorauswählt.
    var defaultEntry: EntryType { [.note, .event, .task, .note][rawValue] }
}

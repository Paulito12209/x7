import SwiftUI
import SwiftData

enum Status: String, Codable, CaseIterable { case draft, active, done }
enum EventSubStatus: String, Codable { case tentative, postponed, cancelled
    var label: String { switch self { case .tentative: "Vorläufig"; case .postponed: "Verschoben"; case .cancelled: "Abgesagt" } } }
enum TaskSubStatus: String, Codable { case inProgress, blocked, postponed
    var label: String { switch self { case .inProgress: "In Arbeit"; case .blocked: "Geblockt"; case .postponed: "Verschoben" } } }
enum Priority: String, Codable { case normal, high }

/// Typ eines schnell erfassten Eintrags (Composer, Neu-Menü).
enum EntryType: String, CaseIterable, Identifiable {
    case event, task, note
    var id: String { rawValue }
    var label: String { switch self { case .event: "Termin"; case .task: "Aufgabe"; case .note: "Notiz" } }
    var placeholder: String { "Neue" + (self == .event ? "r Termin …" : self == .task ? " Aufgabe …" : " Notiz …") }
    var icon: String { switch self { case .event: "calendar"; case .task: "checkmark.circle"; case .note: "note.text" } }
    /// Typfarbe als Icon/Text auf bg/surface (≥ 3 : 1 in beiden Modi).
    var ink: Color { switch self { case .event: Theme.iconEvent; case .task: Theme.textAccent; case .note: Theme.iconNote } }
}

@Model final class CalendarEntity {
    var name: String
    var colorHex: String
    init(name: String, colorHex: String) { self.name = name; self.colorHex = colorHex }
}

@Model final class Event {
    var title: String
    var start: Date?
    var end: Date?
    var allDay: Bool = false
    var location: String = ""
    var calendarName: String = "Arbeit"
    var note: String = ""
    var status: Status = Status.active
    var subStatus: EventSubStatus?
    var focused: Bool = false
    var openedAt: Date?
    var isBirthday: Bool = false
    var link: String = ""
    @Attribute(.externalStorage) var imageData: Data?
    var createdAt: Date = Date()
    init(title: String, start: Date? = nil, end: Date? = nil, location: String = "", calendarName: String = "Arbeit", status: Status = .active) {
        self.title = title; self.start = start; self.end = end; self.location = location
        self.calendarName = calendarName; self.status = status
    }
}

@Model final class TaskItem {
    var title: String
    var note: String = ""
    var dueAt: Date?
    var priority: Priority = Priority.normal
    var status: Status = Status.active
    var subStatus: TaskSubStatus?
    var doneAt: Date?
    var listName: String = ""
    var focused: Bool = false
    var openedAt: Date?
    var createdAt: Date = Date()
    init(title: String, dueAt: Date? = nil, priority: Priority = .normal, status: Status = .active) {
        self.title = title; self.dueAt = dueAt; self.priority = priority; self.status = status
    }
}

@Model final class Note {
    var title: String
    var body: String = ""
    var reminderAt: Date?
    var status: Status = Status.active
    @Attribute(.externalStorage) var imageData: [Data] = []
    var focused: Bool = false
    var openedAt: Date?
    var createdAt: Date = Date()
    init(title: String, body: String = "", status: Status = .active) {
        self.title = title; self.body = body; self.status = status
    }
}

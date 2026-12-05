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
    /// Automatisch aus dem Geburtstag eines Kontakts angelegt (BirthdaySync verwaltet ihn: verschiebt, löscht).
    var autoBirthday: Bool = false
    var link: String = ""
    @Attribute(.externalStorage) var imageData: Data?
    var contact: Contact?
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
    var contact: Contact?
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
    var contact: Contact?
    var createdAt: Date = Date()
    init(title: String, body: String = "", status: Status = .active) {
        self.title = title; self.body = body; self.status = status
    }
}

/// Person, mit der Termine, Aufgaben und Notizen verknüpft werden können („Günter besuchen“).
/// Funktioniert ohne Zugriff auf Apple-Kontakte. `cnIdentifier` ist nur gesetzt, wenn der Kontakt von dort übernommen wurde.
@Model final class Contact {
    var name: String
    /// Weitere Namen für die Erkennung im Composer, z. B. „Mama“, „Mutti“.
    var aliases: [String] = []
    /// Verknüpfung mit Apple-Kontakte (CNContact.identifier), falls importiert.
    var cnIdentifier: String?
    /// Geburtstag; ohne bekanntes Jahr steht das Jahr auf 1604 (wie bei Apple) und `birthdayHasYear` ist false.
    var birthday: Date?
    var birthdayHasYear: Bool = true
    /// Geburtstag automatisch als ganztägigen Termin im Kalender führen.
    var birthdayEvent: Bool = true
    /// Ersatzfarbe für Karten, wenn kein Bild vorhanden ist.
    var colorHex: String = "3F63A8"
    /// Profilfoto aus Apple-Kontakte (wird beim Abgleich aktualisiert).
    @Attribute(.externalStorage) var photoData: Data?
    /// Eigenes Hintergrundbild aus der Fotomediathek. Hat Vorrang vor `photoData` und wird nie überschrieben.
    @Attribute(.externalStorage) var backgroundData: Data?
    var note: String = ""
    var createdAt: Date = Date()

    @Relationship(deleteRule: .nullify, inverse: \Event.contact) var events: [Event] = []
    @Relationship(deleteRule: .nullify, inverse: \TaskItem.contact) var tasks: [TaskItem] = []
    @Relationship(deleteRule: .nullify, inverse: \Note.contact) var notes: [Note] = []

    init(name: String, aliases: [String] = []) { self.name = name; self.aliases = aliases }

    /// Bild für Karten: eigenes Hintergrundbild, sonst Kontaktfoto.
    var cardImageData: Data? { backgroundData ?? photoData }
    var initials: String {
        name.split(separator: " ").prefix(2).compactMap(\.first).map(String.init).joined().uppercased()
    }
    var color: Color { Theme.userColor(hex: colorHex) }
    /// Schrift/Icon auf `color` (Weiß oder Navy, je nach Kontrast).
    var onColor: Color { Theme.onUserColor(hex: colorHex) }

    /// Farben zur Auswahl für neue Kontakte.
    static let palette = ["3F63A8", "B8901F", "2F8F5B", "A8483F", "7A4FB0", "3F8FA8", "8A6A4A"]
}

extension Event {
    /// Letzter Tag, an dem der Termin stattfindet (mehrtägig). Ganztägig: `end` ist der letzte Tag selbst.
    /// Mit Uhrzeit: endet er genau um 0:00, zählt der Folgetag nicht mehr mit.
    func lastDay(_ cal: Calendar = .current) -> Date? {
        guard let s = start else { return nil }
        guard let e = end, e > s else { return cal.startOfDay(for: s) }
        return cal.startOfDay(for: allDay ? e : e.addingTimeInterval(-1))
    }

    /// Liegt `day` im Termin (auch mehrtägig)?
    func occurs(on day: Date, _ cal: Calendar = .current) -> Bool {
        guard let s = start, let last = lastDay(cal) else { return false }
        let d = cal.startOfDay(for: day)
        return cal.startOfDay(for: s) <= d && d <= last
    }

    /// Geht über mehr als einen Tag.
    var isMultiDay: Bool {
        guard let s = start, let last = lastDay() else { return false }
        return last > Calendar.current.startOfDay(for: s)
    }
}

extension Contact {
    /// Nächster Geburtstag ab `date` (Beginn des Tages), unabhängig vom Geburtsjahr.
    func nextBirthday(after date: Date) -> Date? {
        guard let birthday else { return nil }
        let cal = Calendar.current
        let md = cal.dateComponents([.month, .day], from: birthday)
        return cal.nextDate(after: cal.startOfDay(for: date).addingTimeInterval(-1), matching: md, matchingPolicy: .nextTime)
    }

    /// Tage bis zum nächsten Geburtstag (0 = heute).
    func daysUntilBirthday(from date: Date) -> Int? {
        guard let next = nextBirthday(after: date) else { return nil }
        let cal = Calendar.current
        return cal.dateComponents([.day], from: cal.startOfDay(for: date), to: next).day
    }
}

// MARK: - Vorschaubild

/// Bild, das ein Eintrag überall als Hintergrund zeigt (Karte, Kachel, Zeile, Fokus, Hero):
/// zuerst das eigene Bild des Eintrags, sonst das Bild des verknüpften Kontakts.
extension Event {
    var previewImage: Data? { imageData ?? contact?.cardImageData }
}

extension TaskItem {
    var previewImage: Data? { contact?.cardImageData }
}

extension Note {
    var previewImage: Data? { imageData.first ?? contact?.cardImageData }
}

import Foundation
import SwiftData

/// Deutsche Beispieldaten für den ersten Start. Termine, Aufgaben und Notizen sind relativ zu heute.
enum SampleData {
    private static let seededKey = "sampleDataSeeded"
    private static let contactsSeededKey = "sampleContactsSeeded"

    /// Beispielkontakte mit Cover (Bild in `Resources/SampleCovers`). Name, Bilddatei, Farbe.
    static let sampleContacts: [(name: String, image: String, color: String)] = [
        ("Günter", "guenter", "3F63A8"),
        ("Piero", "piero", "B8901F"),
    ]
    /// Welche Beispieleinträge mit welchem Kontakt verknüpft werden (Titel → Kontaktname).
    private static let contactLinks: [String: String] = [
        "Günters Geburtstag": "Günter",
        "Geschenkideen sammeln": "Günter",
        "Pieros Geburtstag": "Piero",
        "Abendessen mit Freunden": "Piero",
        "Buchtipps": "Piero",
    ]

    static let calendarNames = ["Arbeit", "Privat", "Gesundheit"]
    static let eventTitles = ["Sprint-Review", "Team-Standup", "Kundentermin Planung", "Zahnarzt", "Yoga", "Projekt-Kickoff", "Abendessen mit Freunden", "Günters Geburtstag", "Pauls Geburtstag", "Pieros Geburtstag"]
    static let taskTitles = ["Steuerunterlagen abgeben", "Präsentation finalisieren", "Einkauf für Wochenende", "Angebot an Kunden senden", "Fitnessstudio kündigen", "Quartalsbericht schreiben", "Urlaubsplanung", "Geschenkideen sammeln", "Dokumente scannen", "Postfach aufräumen"]
    static let noteTitles = ["Einkaufsliste", "Sprint-Review Stichpunkte", "Buchtipps", "Rezept Linsensuppe", "Projektidee", "Packliste Wochenende"]

    /// Beim ersten Start einmalig anlegen. Das Flag bleibt auch nach dem Löschen gesetzt.
    static func seedIfNeeded(_ context: ModelContext) {
        let defaults = UserDefaults.standard
        guard !defaults.bool(forKey: seededKey) else { return }
        defaults.set(true, forKey: seededKey)
        seed(context)
        try? context.save()
    }

    /// Legt Günter und Piero einmalig an (auch in bestehenden Installationen) und verknüpft passende Beispieleinträge.
    /// Vorhandene Kontakte gleichen Namens werden übernommen; ein fehlendes Hintergrundbild wird ergänzt.
    static func seedContactsIfNeeded(_ context: ModelContext) {
        let defaults = UserDefaults.standard
        guard !defaults.bool(forKey: contactsSeededKey) else { return }
        defaults.set(true, forKey: contactsSeededKey)

        let existing = (try? context.fetch(FetchDescriptor<Contact>())) ?? []
        var byName: [String: Contact] = [:]
        for sample in sampleContacts {
            let c = existing.first { $0.name.caseInsensitiveCompare(sample.name) == .orderedSame } ?? {
                let c = Contact(name: sample.name)
                c.colorHex = sample.color
                context.insert(c)
                return c
            }()
            if c.backgroundData == nil, let url = Bundle.main.url(forResource: sample.image, withExtension: "jpg") {
                c.backgroundData = try? Data(contentsOf: url)
            }
            byName[sample.name] = c
        }

        func link(_ title: String) -> Contact? { contactLinks[title].flatMap { byName[$0] } }
        for e in (try? context.fetch(FetchDescriptor<Event>())) ?? [] where e.contact == nil { e.contact = link(e.title) }
        for t in (try? context.fetch(FetchDescriptor<TaskItem>())) ?? [] where t.contact == nil { t.contact = link(t.title) }
        for n in (try? context.fetch(FetchDescriptor<Note>())) ?? [] where n.contact == nil { n.contact = link(n.title) }
        try? context.save()
    }

    /// Entfernt nur die Beispieldatensätze (anhand ihrer Titel), eigene Einträge bleiben erhalten.
    static func deleteAll(_ context: ModelContext) {
        let events = (try? context.fetch(FetchDescriptor<Event>())) ?? []
        for e in events where eventTitles.contains(e.title) { context.delete(e) }

        let tasks = (try? context.fetch(FetchDescriptor<TaskItem>())) ?? []
        for t in tasks where taskTitles.contains(t.title) { context.delete(t) }

        let notes = (try? context.fetch(FetchDescriptor<Note>())) ?? []
        for n in notes where noteTitles.contains(n.title) { context.delete(n) }

        let calendars = (try? context.fetch(FetchDescriptor<CalendarEntity>())) ?? []
        for c in calendars where calendarNames.contains(c.name) { context.delete(c) }

        try? context.save()
    }

    // MARK: - Inhalt

    private static func seed(_ context: ModelContext) {
        // Kalender
        context.insert(CalendarEntity(name: "Arbeit", colorHex: "#3B82F6"))
        context.insert(CalendarEntity(name: "Privat", colorHex: "#FFD500"))
        context.insert(CalendarEntity(name: "Gesundheit", colorHex: "#22C55E"))

        // Termine
        context.insert(Event(title: "Team-Standup", start: at(0, 9), end: at(0, 9, 15), calendarName: "Arbeit"))
        context.insert(Event(title: "Sprint-Review", start: at(0, 10), end: at(0, 11), location: "Raum Kepler", calendarName: "Arbeit"))
        context.insert(Event(title: "Yoga", start: at(0, 18, 30), end: at(0, 19, 30), calendarName: "Gesundheit"))
        context.insert(Event(title: "Kundentermin Planung", start: at(2, 14), end: at(2, 15), location: "Videocall", calendarName: "Arbeit"))
        context.insert(Event(title: "Zahnarzt", start: at(1, 8, 30), end: at(1, 9, 15), location: "Praxis Weber", calendarName: "Gesundheit"))
        let kickoff = Event(title: "Projekt-Kickoff", start: at(5, 11), end: at(5, 12), location: "Büro, Raum 3", calendarName: "Arbeit")
        kickoff.subStatus = .tentative
        context.insert(kickoff)
        context.insert(Event(title: "Abendessen mit Freunden", start: at(4, 19), end: at(4, 22), location: "Bei Mia", calendarName: "Privat"))

        // Geburtstage: ganztägig, Kalender Privat. Günter und Paul stehen im Fokus.
        context.insert(birthday("Günters Geburtstag", date(month: 12, day: 6), focus: true))
        context.insert(birthday("Pauls Geburtstag", date(month: 12, day: 13), focus: true))
        context.insert(birthday("Pieros Geburtstag", nextFriday()))

        // Aufgaben
        context.insert(TaskItem(title: "Steuerunterlagen abgeben", dueAt: at(-1, 17), priority: .normal, status: .active))
        let praes = TaskItem(title: "Präsentation finalisieren", dueAt: at(0, 16), priority: .high, status: .active)
        praes.listName = "Arbeit"
        context.insert(praes)
        let einkauf = TaskItem(title: "Einkauf für Wochenende", dueAt: at(0, 18), status: .active)
        einkauf.listName = "Privat"
        context.insert(einkauf)
        let angebot = TaskItem(title: "Angebot an Kunden senden", dueAt: at(2, 12), status: .active)
        angebot.subStatus = .blocked
        angebot.listName = "Arbeit"
        context.insert(angebot)
        let quartal = TaskItem(title: "Quartalsbericht schreiben", dueAt: at(3, 17), status: .active)
        quartal.subStatus = .inProgress
        quartal.listName = "Arbeit"
        context.insert(quartal)
        let fitness = TaskItem(title: "Fitnessstudio kündigen", dueAt: at(4, 10), status: .active)
        fitness.subStatus = .postponed
        fitness.listName = "Privat"
        context.insert(fitness)
        context.insert(TaskItem(title: "Urlaubsplanung", status: .draft))
        context.insert(TaskItem(title: "Geschenkideen sammeln", status: .draft))
        let scan = TaskItem(title: "Dokumente scannen", status: .done)
        scan.doneAt = at(-1, 15)
        context.insert(scan)
        let post = TaskItem(title: "Postfach aufräumen", status: .done)
        post.doneAt = at(-2, 20)
        context.insert(post)

        // Notizen
        context.insert(note("Einkaufsliste", "Milch, Brot, Eier, Kaffee, Haferflocken", .active, daysAgo: 0, hour: 8))
        let stichpunkte = note("Sprint-Review Stichpunkte", "Velocity stabil. Login-Bug offen. Demo für Donnerstag vorbereiten.", .active, daysAgo: 1, hour: 16)
        stichpunkte.focused = true
        context.insert(stichpunkte)
        context.insert(note("Buchtipps", "Das Café am Rande der Welt. Gewohnheiten, die bleiben.", .active, daysAgo: 3, hour: 21))
        context.insert(note("Rezept Linsensuppe", "Linsen 20 Min. köcheln, Möhren und Sellerie dazu, zum Schluss Essig.", .active, daysAgo: 5, hour: 12))
        context.insert(note("Projektidee", "Ein Abo-Tracker für Kleinbeträge. Erstmal skizzieren.", .draft, daysAgo: 8, hour: 10))
        context.insert(note("Packliste Wochenende", "Regenjacke, Ladekabel, Sonnencreme", .done, daysAgo: 6, hour: 19))
    }

    private static func note(_ title: String, _ body: String, _ status: Status, daysAgo: Int, hour: Int) -> Note {
        let n = Note(title: title, body: body, status: status)
        n.createdAt = at(-daysAgo, hour)
        return n
    }

    /// Ganztägiger Geburtstag im Kalender Privat.
    private static func birthday(_ title: String, _ day: Date, focus: Bool = false) -> Event {
        let e = Event(title: title, start: day, calendarName: "Privat")
        e.allDay = true
        e.isBirthday = true
        e.focused = focus
        return e
    }

    /// Geburtstag im laufenden Jahr, Tageszeit 0:00.
    private static func date(month: Int, day: Int) -> Date {
        let cal = Calendar.current
        let year = cal.component(.year, from: Date())
        return cal.date(from: DateComponents(year: year, month: month, day: day)) ?? Date()
    }

    /// Nächster Freitag ab morgen (heute ist nie der Zieltag, auch wenn heute Freitag ist).
    private static func nextFriday() -> Date {
        let cal = Calendar.current
        let today = cal.startOfDay(for: Date())
        let weekday = cal.component(.weekday, from: today) // 1 So … 6 Fr … 7 Sa
        let delta = (6 - weekday + 7) % 7
        return cal.date(byAdding: .day, value: delta == 0 ? 7 : delta, to: today) ?? today
    }

    /// Datum relativ zu heute (dayOffset in Tagen) mit Uhrzeit.
    private static func at(_ dayOffset: Int, _ hour: Int, _ minute: Int = 0) -> Date {
        let cal = Calendar.current
        let day = cal.date(byAdding: .day, value: dayOffset, to: cal.startOfDay(for: Date())) ?? Date()
        return cal.date(bySettingHour: hour, minute: minute, second: 0, of: day) ?? day
    }
}

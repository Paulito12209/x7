import Foundation
import SwiftData

/// Hält für jeden Kontakt mit Geburtstag genau einen automatischen Termin („Mamas Geburtstag“) auf dem
/// nächsten Geburtstag. Vergangene werden aufs nächste Jahr verschoben, abgeschaltete/gelöschte entfernt.
/// Von Hand angelegte Geburtstagstermine (`autoBirthday == false`) bleiben unangetastet; liegt schon einer
/// am selben Tag, wird kein zusätzlicher angelegt.
enum BirthdaySync {
    @MainActor
    static func run(_ context: ModelContext, now: Date = Date()) {
        let cal = Calendar.current
        let contacts = (try? context.fetch(FetchDescriptor<Contact>())) ?? []
        // Automatische Termine ohne Kontakt (Kontakt gelöscht) aufräumen.
        let orphans = (try? context.fetch(FetchDescriptor<Event>(predicate: #Predicate { $0.autoBirthday && $0.contact == nil }))) ?? []
        orphans.forEach(context.delete)

        for c in contacts {
            let autos = c.events.filter(\.autoBirthday)
            let name = c.name.trimmingCharacters(in: .whitespaces)
            guard c.birthdayEvent, !name.isEmpty, let next = c.nextBirthday(after: now) else {
                autos.forEach(context.delete)
                continue
            }
            let title = titleFor(name)
            let note = c.birthdayHasYear ? age(c, on: next).map { "wird \($0)" } ?? "" : ""
            // Schon ein von Hand angelegter Geburtstagstermin an dem Tag? Dann keinen eigenen.
            let manual = c.events.contains { !$0.autoBirthday && $0.isBirthday && $0.start.map { cal.isDate($0, inSameDayAs: next) } == true }
            if manual {
                autos.forEach(context.delete)
                continue
            }
            if let e = autos.first {
                if e.start.map({ !cal.isDate($0, inSameDayAs: next) }) ?? true { e.start = next }
                if e.title != title { e.title = title }
                if e.note != note { e.note = note }
                autos.dropFirst().forEach(context.delete)
            } else {
                let e = Event(title: title, start: next, calendarName: "Privat")
                e.allDay = true
                e.isBirthday = true
                e.autoBirthday = true
                e.note = note
                e.contact = c
                context.insert(e)
            }
        }
    }

    /// „Mamas Geburtstag“, „Günthers Geburtstag“, aber „Hans’ Geburtstag“.
    static func titleFor(_ name: String) -> String {
        let last = name.last.map { String($0).lowercased() } ?? ""
        return ["s", "ß", "x", "z"].contains(last) ? "\(name)’ Geburtstag" : "\(name)s Geburtstag"
    }

    private static func age(_ c: Contact, on day: Date) -> Int? {
        guard let b = c.birthday else { return nil }
        let cal = Calendar.current
        return cal.dateComponents([.year], from: cal.startOfDay(for: b), to: cal.startOfDay(for: day)).year
    }
}

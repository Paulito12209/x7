import SwiftUI
import SwiftData

@main
struct Organi7erApp: App {
    var body: some Scene {
        WindowGroup { AppRoot().preferredColorScheme(.dark) }
            .modelContainer(for: [CalendarEntity.self, Event.self, TaskItem.self, Note.self, Contact.self])
    }
}

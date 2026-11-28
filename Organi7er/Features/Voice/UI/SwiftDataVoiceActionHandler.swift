import Foundation
import SwiftData

/// Setzt die Assistenten-Tools (Notiz/Aufgabe/Termin) gegen SwiftData um.
final class SwiftDataVoiceActionHandler: VoiceActionHandler, @unchecked Sendable {
    private let container: ModelContainer
    init(container: ModelContainer) { self.container = container }

    @MainActor private func insert(_ model: any PersistentModel) {
        let ctx = container.mainContext
        ctx.insert(model)
        try? ctx.save()
    }

    func createNote(_ draft: VoiceNoteDraft) async throws -> String {
        await insert(Note(title: draft.title, body: draft.body))
        return "Notiz „\(draft.title)“ angelegt."
    }

    func createTask(_ draft: VoiceTaskDraft) async throws -> String {
        await insert(TaskItem(title: draft.title, dueAt: draft.dueDate))
        return "Aufgabe „\(draft.title)“ angelegt."
    }

    func createEvent(_ draft: VoiceEventDraft) async throws -> String {
        await insert(Event(title: draft.title, start: draft.start, end: draft.end))
        return "Termin „\(draft.title)“ angelegt."
    }
}

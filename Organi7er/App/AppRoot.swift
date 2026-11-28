import SwiftUI
import SwiftData

/// Gerüst: Inhalt des gewählten Reiters, Edge Picker rechts, Composer unten.
/// Kopfzeile (Titel + Glas-Pille oben rechts) zeichnet jeder Screen selbst über `ScreenHeader` (Core/ScreenHeader.swift).
struct AppRoot: View {
    @Environment(\.modelContext) private var context
    @State private var tab: AppTab = .overview
    @State private var showSettings = false
    @State private var showSearch = false
    @State private var splashDone = false

    var body: some View {
        ZStack {
            Theme.bg.ignoresSafeArea()
            Group {
                switch tab {
                case .overview: OverviewScreen(openSearch: { showSearch = true }, openSettings: { showSettings = true })
                case .events: CalendarScreen(openSearch: { showSearch = true }, openSettings: { showSettings = true })
                case .tasks: TasksScreen(openSearch: { showSearch = true }, openSettings: { showSettings = true })
                case .notes: NotesScreen(openSearch: { showSearch = true }, openSettings: { showSettings = true })
                }
            }
            .safeAreaPadding(.bottom, 84)
        }
        .overlay(alignment: .trailing) { EdgePicker(selected: $tab) }
        .overlay(alignment: .bottom) {
            ComposerBar(type: tab.defaultEntry) { type, text in
                QuickCapture.save(type: type, text: text, in: context)
            } onSubmitDetailed: { QuickCapture.save($0, in: context) }
            .padding(.horizontal, 12).padding(.bottom, 8)
        }
        .overlay { if !splashDone { SplashView { splashDone = true } } }
        .sheet(isPresented: $showSearch) { SearchScreen() }
        .sheet(isPresented: $showSettings) { SettingsScreen() }
        .task { SampleData.seedIfNeeded(context) }
    }
}

enum QuickCapture {
    static func save(_ d: ComposerDraft, in context: ModelContext) {
        let t = d.title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.isEmpty else { return }
        let photo = d.photos.first?.jpegData(compressionQuality: 0.8)
        switch d.type {
        case .event:
            let e = Event(title: t, start: d.date, status: d.date == nil ? .draft : .active)
            e.note = d.details; e.link = d.link; e.imageData = photo
            context.insert(e)
        case .task:
            let task = TaskItem(title: t, dueAt: d.date, status: d.date == nil ? .draft : .active)
            task.note = d.details
            context.insert(task)
        case .note:
            let n = Note(title: t, body: d.details)
            n.imageData = d.photos.compactMap { $0.jpegData(compressionQuality: 0.8) }
            context.insert(n)
        }
    }

    static func save(type: EntryType, text: String, in context: ModelContext) {
        let t = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.isEmpty else { return }
        switch type {
        case .event: context.insert(Event(title: t, status: .draft))
        case .task: context.insert(TaskItem(title: t, status: .draft))
        case .note: context.insert(Note(title: t))
        }
    }
}

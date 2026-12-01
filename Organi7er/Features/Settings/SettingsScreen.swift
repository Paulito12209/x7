import SwiftUI
import SwiftData
import PhotosUI
import UIKit
import UniformTypeIdentifiers

/// Einstellungen, portiert aus Android feature/settings/Settings.kt und ProfileHeader.kt.
/// Werte liegen in @AppStorage, Kalender, Sicherung und Beispieldaten arbeiten auf SwiftData.
struct SettingsScreen: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context

    @Query(sort: \CalendarEntity.name) private var calendars: [CalendarEntity]
    @Query private var events: [Event]
    @Query private var tasks: [TaskItem]
    @Query private var notes: [Note]

    @AppStorage("profileName") private var profileName = ""
    @AppStorage("profileImage") private var profileImage = Data()
    @AppStorage("appearanceMode") private var appearance = 0          // 0 System, 1 Hell, 2 Dunkel
    @AppStorage("newLayout") private var newLayout = true              // neues Layout (Kopf, Menü, Übersicht)
    @AppStorage("weekStartsOn") private var weekStart = 2              // Calendar-Weekday: 1 So, 2 Mo
    @AppStorage("reminderLeadMinutes") private var leadMinutes = 15
    @AppStorage("morningBriefingOn") private var briefingOn = true
    @AppStorage("morningBriefingMinutes") private var briefingMinutes = 7 * 60 + 30
    @AppStorage("draftReminderOn") private var draftReminder = true

    @State private var showProfile = false
    @State private var showCalendars = false
    @State private var confirmClear = false
    @State private var exportDocument = SeBackupDocument()
    @State private var exporting = false
    @State private var importing = false
    @State private var notice = ""
    @State private var showNotice = false

    private var briefingTime: Binding<Date> {
        Binding(
            get: {
                Calendar.current.date(bySettingHour: briefingMinutes / 60, minute: briefingMinutes % 60, second: 0, of: Date()) ?? Date()
            },
            set: {
                let c = Calendar.current.dateComponents([.hour, .minute], from: $0)
                briefingMinutes = (c.hour ?? 7) * 60 + (c.minute ?? 30)
            }
        )
    }

    private var appVersion: String {
        let v = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0"
        let b = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "1"
        return "\(v) (\(b))"
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    SeProfileHeader(name: profileName, imageData: profileImage.isEmpty ? nil : profileImage) {
                        showProfile = true
                    }
                }
                .listRowInsets(EdgeInsets())
                .listRowBackground(Color.clear)

                Section("Darstellung") {
                    Picker("Modus", selection: $appearance) {
                        Text("System").tag(0)
                        Text("Hell").tag(1)
                        Text("Dunkel").tag(2)
                    }
                    .pickerStyle(.segmented)
                    Toggle("Neues Layout", isOn: $newLayout)
                }

                Section("Kalender") {
                    Picker("Woche beginnt am", selection: $weekStart) {
                        Text("Montag").tag(2)
                        Text("Sonntag").tag(1)
                    }
                    Button { showCalendars = true } label: {
                        HStack {
                            Label("Kalender verwalten", systemImage: "calendar").foregroundStyle(Theme.textAccent)
                            Spacer()
                            Text("\(calendars.count) Kalender").foregroundStyle(Theme.textSoft)
                        }
                    }
                }

                Section("Erinnerungen") {
                    Picker("Vor Terminen", selection: $leadMinutes) {
                        ForEach([5, 10, 15, 30, 60], id: \.self) { Text($0 == 60 ? "1 Std" : "\($0) Min").tag($0) }
                    }
                    Toggle("Morgen-Briefing", isOn: $briefingOn)
                    if briefingOn {
                        DatePicker("Uhrzeit", selection: briefingTime, displayedComponents: .hourAndMinute)
                    }
                    Toggle("Entwürfe nach 7 Tagen erinnern", isOn: $draftReminder)
                }

                VoiceSettingsSection()

                Section("Daten") {
                    Button { prepareExport() } label: {
                        Label("Sicherung exportieren", systemImage: "square.and.arrow.up").foregroundStyle(Theme.textAccent)
                    }
                    Button { importing = true } label: {
                        Label("Sicherung importieren", systemImage: "square.and.arrow.down").foregroundStyle(Theme.textAccent)
                    }
                    Button(role: .destructive) { confirmClear = true } label: {
                        Label("Beispieldaten löschen", systemImage: "trash")
                    }
                }

                Section("Info") {
                    LabeledContent("Version", value: appVersion)
                }
            }
            .scrollContentBackground(.hidden)
            // Abstand Kopfzeile (Unterkante „Fertig“) → Profilbanner: 32 pt (vorher ≈ 45 pt; gemessen: Abstand ≈ Rand + 10,5 pt).
            .contentMargins(.top, 21.5, for: .scrollContent)
            .background(Theme.bg)
            .listRowBackground(Theme.surface)
            .tint(Theme.tint)
            .navigationTitle("Einstellungen")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Fertig") { dismiss() }.fontWeight(.semibold)
                }
            }
            .sheet(isPresented: $showProfile) {
                SeProfileSheet(name: $profileName, image: $profileImage).appAppearance()
            }
            .sheet(isPresented: $showCalendars) {
                SeCalendarsSheet().appAppearance()
            }
            .confirmationDialog("Beispieldaten löschen?", isPresented: $confirmClear, titleVisibility: .visible) {
                Button("Löschen", role: .destructive) { SampleData.deleteAll(context) }
                Button("Abbrechen", role: .cancel) {}
            } message: {
                Text("Nur die mit der App mitgelieferten Beispiele werden entfernt. Eigene Einträge bleiben.")
            }
            .fileExporter(isPresented: $exporting, document: exportDocument, contentType: .json, defaultFilename: exportName) { result in
                notice = (try? result.get()) != nil ? "Sicherung gespeichert" : "Sicherung fehlgeschlagen"
                showNotice = true
            }
            .fileImporter(isPresented: $importing, allowedContentTypes: [.json, .plainText, .data]) { result in
                importBackup(result)
            }
            .alert("Sicherung", isPresented: $showNotice) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(notice)
            }
        }
    }

    // MARK: - Sicherung (JSON, ohne Bilder – wie in Android)

    private var exportName: String {
        let f = DateFormatter()
        f.dateFormat = "yyyy-MM-dd"
        return "organi7er-\(f.string(from: Date()))"
    }

    private func prepareExport() {
        let file = SeBackupFile(
            createdAt: Date(),
            calendars: calendars.map { SeCalendar(name: $0.name, colorHex: $0.colorHex) },
            events: events.map { e in
                SeEvent(title: e.title, start: e.start, end: e.end, allDay: e.allDay, location: e.location,
                        calendarName: e.calendarName, note: e.note, status: e.status, subStatus: e.subStatus,
                        focused: e.focused, isBirthday: e.isBirthday, link: e.link, createdAt: e.createdAt)
            },
            tasks: tasks.map { t in
                SeTask(title: t.title, note: t.note, dueAt: t.dueAt, priority: t.priority, status: t.status,
                       subStatus: t.subStatus, doneAt: t.doneAt, listName: t.listName, focused: t.focused, createdAt: t.createdAt)
            },
            notes: notes.map { n in
                SeNote(title: n.title, body: n.body, reminderAt: n.reminderAt, status: n.status, focused: n.focused, createdAt: n.createdAt)
            }
        )
        do {
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
            encoder.dateEncodingStrategy = .iso8601
            exportDocument = SeBackupDocument(data: try encoder.encode(file))
            exporting = true
        } catch {
            notice = "Sicherung fehlgeschlagen"
            showNotice = true
        }
    }

    /// Ersetzt alle Termine, Aufgaben, Notizen und Kalender durch die Sicherung.
    private func importBackup(_ result: Result<URL, Error>) {
        do {
            let url = try result.get()
            let scoped = url.startAccessingSecurityScopedResource()
            defer { if scoped { url.stopAccessingSecurityScopedResource() } }
            let data = try Data(contentsOf: url)
            let decoder = JSONDecoder()
            decoder.dateDecodingStrategy = .iso8601
            let file = try decoder.decode(SeBackupFile.self, from: data)

            for e in events { context.delete(e) }
            for t in tasks { context.delete(t) }
            for n in notes { context.delete(n) }
            for c in calendars { context.delete(c) }

            for c in file.calendars {
                context.insert(CalendarEntity(name: c.name, colorHex: c.colorHex))
            }
            for s in file.events {
                let e = Event(title: s.title, start: s.start, end: s.end, location: s.location, calendarName: s.calendarName, status: s.status)
                e.allDay = s.allDay
                e.note = s.note
                e.subStatus = s.subStatus
                e.focused = s.focused
                e.isBirthday = s.isBirthday
                e.link = s.link
                e.createdAt = s.createdAt
                context.insert(e)
            }
            for s in file.tasks {
                let t = TaskItem(title: s.title, dueAt: s.dueAt, priority: s.priority, status: s.status)
                t.note = s.note
                t.subStatus = s.subStatus
                t.doneAt = s.doneAt
                t.listName = s.listName
                t.focused = s.focused
                t.createdAt = s.createdAt
                context.insert(t)
            }
            for s in file.notes {
                let n = Note(title: s.title, body: s.body, status: s.status)
                n.reminderAt = s.reminderAt
                n.focused = s.focused
                n.createdAt = s.createdAt
                context.insert(n)
            }
            try? context.save()
            notice = "\(file.events.count + file.tasks.count + file.notes.count) Einträge wiederhergestellt"
        } catch {
            notice = "Keine gültige Organi7er-Sicherung"
        }
        showNotice = true
    }
}

// MARK: - Profilkopf (Riffelglas-Hintergrund, Kreisbild, Name)

/// Foto-Kopfbereich: bleibt bewusst in beiden Modi dunkel (Medien-Fläche mit Abdunklung), Schrift = Theme.onMedia.
private struct SeProfileHeader: View {
    let name: String
    let imageData: Data?
    let onEdit: () -> Void

    var body: some View {
        // Das Bild liegt als Hintergrund: es bestimmt nicht die Größe, sonst wird der Inhalt (Titel, Name) abgeschnitten.
        VStack(spacing: 0) {
            Text("Organi7er")
                .font(.system(size: 22, weight: .semibold))
                .tracking(2.6)
                .foregroundStyle(Theme.onMedia)
                .padding(.top, 14)
            Spacer(minLength: 0)
            Button(action: onEdit) {
                avatar
            }
            .buttonStyle(.plain)
            Text(name.trimmingCharacters(in: .whitespaces).isEmpty ? "Dein Profil" : name)
                .font(.system(size: 32, weight: .semibold))
                .foregroundStyle(Theme.onMedia)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .padding(.horizontal, 20)
                .padding(.top, 14)
            Text(imageData == nil ? "Profilbild hinzufügen" : "Profil bearbeiten")
                .font(.body)
                .foregroundStyle(Theme.onMedia.opacity(0.78))
                .padding(.top, 2)
                .padding(.bottom, 28)
        }
        .frame(maxWidth: .infinity)
        .frame(height: 380)
        .background { SeFluted(imageData: imageData) }
        .clipped()
    }

    private var avatar: some View {
        ZStack {
            Circle().fill(Theme.mediaAvatar)
            if let imageData, let image = UIImage(data: imageData) {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .clipped()
            } else {
                Text(Self.initials(name))
                    .font(.system(size: 44, weight: .semibold))
                    .foregroundStyle(Theme.onMedia)
            }
        }
        .frame(width: 124, height: 124)
        .clipShape(Circle())
        .overlay(Circle().strokeBorder(Theme.onMedia.opacity(0.85), lineWidth: 3))
        .accessibilityLabel("Profil bearbeiten")
    }

    static func initials(_ name: String) -> String {
        let text = name.split(separator: " ").prefix(2).compactMap { $0.first }.map { String($0).uppercased() }.joined()
        return text.isEmpty ? "7" : text
    }
}

/// Riffelglas: Bild (oder neutraler Verlauf) mit senkrechten Streifen, die Licht und Schatten an den Kanten zeigen.
private struct SeFluted: View {
    let imageData: Data?
    private let strips = 22

    var body: some View {
        ZStack {
            if let imageData, let image = UIImage(data: imageData) {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .clipped()
            } else {
                LinearGradient(colors: Theme.mediaFlutedColors,
                               startPoint: .topLeading, endPoint: .bottomTrailing)
            }
            HStack(spacing: 0) {
                ForEach(0..<strips, id: \.self) { _ in
                    LinearGradient(stops: [
                        .init(color: Theme.onMedia.opacity(0.28), location: 0),
                        .init(color: .clear, location: 0.18),
                        .init(color: .clear, location: 0.75),
                        .init(color: Theme.mediaScrim.opacity(0.22), location: 1)
                    ], startPoint: .leading, endPoint: .trailing)
                }
            }
            Theme.mediaScrim.opacity(0.28)
            // Oben und unten zusätzlich abdunkeln, damit die weiße Schrift auch auf hellen Profilfotos lesbar bleibt.
            LinearGradient(stops: [
                .init(color: Theme.mediaScrim.opacity(0.35), location: 0),
                .init(color: .clear, location: 0.25),
                .init(color: .clear, location: 0.55),
                .init(color: Theme.mediaScrim.opacity(0.55), location: 1)
            ], startPoint: .top, endPoint: .bottom)
        }
        .clipped()
    }
}

// MARK: - Profil bearbeiten

private struct SeProfileSheet: View {
    @Binding var name: String
    @Binding var image: Data
    @Environment(\.dismiss) private var dismiss
    @State private var pick: PhotosPickerItem?

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Dein Name", text: $name)
                }
                Section {
                    PhotosPicker(selection: $pick, matching: .images) {
                        Label(image.isEmpty ? "Profilbild wählen" : "Profilbild ändern", systemImage: "photo")
                    }
                    if !image.isEmpty {
                        Button("Profilbild entfernen", role: .destructive) { image = Data() }
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .background(Theme.bg)
            .listRowBackground(Theme.surface)
            .tint(Theme.tint)
            .navigationTitle("Profil")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Fertig") { dismiss() }.fontWeight(.semibold)
                }
            }
            .onChange(of: pick) { _, item in
                guard let item else { return }
                Task { @MainActor in
                    if let raw = try? await item.loadTransferable(type: Data.self) {
                        image = SeImage.compressed(raw)
                    }
                    pick = nil
                }
            }
        }
        .presentationDetents([.medium, .large])
    }
}

enum SeImage {
    /// Verkleinert das Profilbild (längste Seite 800 pt) und speichert es als JPEG, damit UserDefaults klein bleibt.
    static func compressed(_ data: Data, maxSide: CGFloat = 800) -> Data {
        guard let image = UIImage(data: data) else { return data }
        let longest = max(image.size.width, image.size.height, 1)
        let scale = min(1, maxSide / longest)
        let size = CGSize(width: image.size.width * scale, height: image.size.height * scale)
        let renderer = UIGraphicsImageRenderer(size: size)
        return renderer.jpegData(withCompressionQuality: 0.8) { _ in
            image.draw(in: CGRect(origin: .zero, size: size))
        }
    }
}

// MARK: - Kalender verwalten

private struct SeCalendarsSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @Query(sort: \CalendarEntity.name) private var calendars: [CalendarEntity]
    @State private var newName = ""

    private static let palette = ["#3B82F6", "#FFD500", "#22C55E", "#EF4444", "#A855F7", "#F97316"]

    private static func next(_ hex: String) -> String {
        let index = palette.firstIndex(of: hex) ?? -1
        return palette[(index + 1) % palette.count]
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Kalender") {
                    ForEach(calendars) { cal in
                        HStack(spacing: 12) {
                            Button { cal.colorHex = Self.next(cal.colorHex) } label: {
                                Circle()
                                    .fill(seColor(cal.colorHex))
                                    .frame(width: 22, height: 22)
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel("Farbe wechseln")
                            Text(cal.name).foregroundStyle(Theme.text)
                            Spacer()
                            if calendars.count > 1 {
                                Button("Entfernen", role: .destructive) { context.delete(cal) }
                                    .buttonStyle(.borderless)
                            }
                        }
                    }
                }
                Section("Neuer Kalender") {
                    TextField("Name, z. B. Familie", text: $newName)
                    Button("Hinzufügen") { add() }
                        .disabled(newName.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
            .scrollContentBackground(.hidden)
            .background(Theme.bg)
            .listRowBackground(Theme.surface)
            .tint(Theme.tint)
            .navigationTitle("Kalender")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Fertig") { dismiss() }.fontWeight(.semibold)
                }
            }
        }
        .presentationDetents([.medium, .large])
    }

    private func add() {
        let name = newName.trimmingCharacters(in: .whitespaces)
        guard !name.isEmpty else { return }
        context.insert(CalendarEntity(name: name, colorHex: Self.palette[calendars.count % Self.palette.count]))
        newName = ""
    }
}

private func seColor(_ hex: String) -> Color {
    Theme.userColor(hex: hex)
}

// MARK: - Sicherungsdatei

struct SeBackupFile: Codable {
    var version = 1
    var createdAt: Date
    var calendars: [SeCalendar]
    var events: [SeEvent]
    var tasks: [SeTask]
    var notes: [SeNote]
}

struct SeCalendar: Codable {
    var name: String
    var colorHex: String
}

struct SeEvent: Codable {
    var title: String
    var start: Date?
    var end: Date?
    var allDay: Bool
    var location: String
    var calendarName: String
    var note: String
    var status: Status
    var subStatus: EventSubStatus?
    var focused: Bool
    var isBirthday: Bool
    var link: String
    var createdAt: Date
}

struct SeTask: Codable {
    var title: String
    var note: String
    var dueAt: Date?
    var priority: Priority
    var status: Status
    var subStatus: TaskSubStatus?
    var doneAt: Date?
    var listName: String
    var focused: Bool
    var createdAt: Date
}

struct SeNote: Codable {
    var title: String
    var body: String
    var reminderAt: Date?
    var status: Status
    var focused: Bool
    var createdAt: Date
}

struct SeBackupDocument: FileDocument {
    static var readableContentTypes: [UTType] { [.json] }

    var data: Data

    init(data: Data = Data()) {
        self.data = data
    }

    init(configuration: ReadConfiguration) throws {
        data = configuration.file.regularFileContents ?? Data()
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: data)
    }
}

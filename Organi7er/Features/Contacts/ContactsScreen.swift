import SwiftUI
import SwiftData
import PhotosUI
import UIKit

/// Kontakte-Reiter: eigene Kontaktliste der App (Name, Aliase, Geburtstag, Hintergrundbild).
/// Neu anlegen über den Composer; Menü „Importieren“: aus Apple-Kontakte übernehmen, Fotos/Geburtstage abgleichen (siehe ContactImport.swift).
struct ContactsScreen: View {
    /// Ändert sich bei erneutem Tipp auf den aktiven Reiter: nach oben scrollen.
    var scrollToTopTick = 0
    var openSearch: () -> Void = {}
    var openSettings: () -> Void = {}

    @Environment(\.modelContext) private var context
    @Query(sort: \Contact.name) private var contacts: [Contact]
    @State private var search = ""
    @State private var selected: Contact?
    /// Kurze Rückmeldung nach Import/Abgleich.
    @State private var notice: String?

    private var visible: [Contact] {
        let q = search.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return contacts }
        return contacts.filter { c in
            c.name.localizedStandardContains(q) || c.aliases.contains { $0.localizedStandardContains(q) }
        }
    }

    var body: some View {
        VStack(spacing: 12) {
            ScreenHeader(title: "Kontakte", openSearch: openSearch, openSettings: openSettings, titleTrailing: { importMenu })
            searchRow
            ScrollView {
                if visible.isEmpty {
                    Text(contacts.isEmpty ? "Noch keine Kontakte. Lege unten im Composer jemanden an oder übernimm Kontakte aus Apple-Kontakte." : "Nichts gefunden.")
                        .font(.subheadline)
                        .foregroundStyle(Theme.textSoft)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, Theme.margin)
                        .padding(.top, 20)
                } else {
                    LazyVStack(spacing: 2) {
                        ForEach(Array(visible.enumerated()), id: \.element.persistentModelID) { index, contact in
                            Button { selected = contact } label: {
                                CtRow(contact: contact)
                                    .background(Theme.surface, in: rowShape(first: index == 0, last: index == visible.count - 1))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.horizontal, Theme.margin)
                    .padding(.bottom, 16)
                }
            }
            .scrollIndicators(.hidden)
            .pullToSearch()
            .scrollsToTop(on: scrollToTopTick)
        }
        .sheet(item: $selected) { CtContactDetail(contact: $0).appAppearance() }
        .alert(notice ?? "", isPresented: Binding(get: { notice != nil }, set: { if !$0 { notice = nil } })) {
            Button("OK", role: .cancel) {}
        }
    }

    private var searchRow: some View {
        HStack(spacing: 10) {
            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass").foregroundStyle(Theme.textSoft)
                TextField("Kontakt suchen", text: $search)
                    .foregroundStyle(Theme.text)
                    .submitLabel(.search)
                if !search.isEmpty {
                    Button { search = "" } label: {
                        Image(systemName: "xmark.circle.fill").foregroundStyle(Theme.textSoft)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Suche leeren")
                }
            }
            .padding(.horizontal, 14)
            .frame(height: 44)
            .glassEffect(.regular, in: .capsule)

        }
        .padding(.horizontal, Theme.margin)
    }

    /// Text-Button neben dem Titel: Import aus Apple-Kontakte (und Abgleich, sobald Kontakte importiert wurden).
    private var importMenu: some View {
        Menu {
            Button("Aus Apple-Kontakte übernehmen", systemImage: "person.crop.circle.badge.plus", action: importContacts)
            if contacts.contains(where: { $0.cnIdentifier != nil }) {
                Button("Fotos & Geburtstage abgleichen", systemImage: "arrow.triangle.2.circlepath", action: syncContacts)
            }
        } label: {
            HStack(spacing: 4) {
                Image(systemName: "person.crop.circle.badge.plus")
                    .font(.system(size: 13, weight: .semibold))
                Text("Importieren")
                    .font(.system(size: 15, weight: .medium))
            }
            .foregroundStyle(Theme.textMuted)
            .contentShape(Rectangle())
        }
        .accessibilityLabel("Aus Apple-Kontakte importieren")
    }

    private func importContacts() {
        ContactImport.pick(into: context) { added in
            BirthdaySync.run(context)
            if added > 0 { notice = added == 1 ? "1 Kontakt übernommen." : "\(added) Kontakte übernommen." }
        }
    }

    private func syncContacts() {
        Task {
            if let n = await ContactImport.requestAndSync(context) {
                BirthdaySync.run(context)
                notice = n == 0 ? "Alles aktuell." : "\(n) Kontakt(e) aktualisiert."
            } else {
                notice = "Ohne Zugriff auf Kontakte kein Abgleich. Du kannst ihn in den Einstellungen unter Apps › X7 › Kontakte erlauben."
            }
        }
    }

    /// Gemeinsame Kontur wie bei den Notizen: oben und unten rund, dazwischen schmale Fugen.
    private func rowShape(first: Bool, last: Bool) -> UnevenRoundedRectangle {
        UnevenRoundedRectangle(topLeadingRadius: first ? 16 : 4, bottomLeadingRadius: last ? 16 : 4,
                               bottomTrailingRadius: last ? 16 : 4, topTrailingRadius: first ? 16 : 4, style: .continuous)
    }
}

// MARK: - Zeile

private struct CtRow: View {
    let contact: Contact

    private var linkedCount: Int { contact.events.count + contact.tasks.count + contact.notes.count }

    var body: some View {
        HStack(spacing: 12) {
            ContactAvatar(contact: contact, size: 44)
            VStack(alignment: .leading, spacing: 2) {
                Text(contact.name.isEmpty ? "Ohne Namen" : contact.name)
                    .font(.body.weight(.medium))
                    .foregroundStyle(Theme.text)
                if let sub = subtitle {
                    Text(sub).font(.footnote).foregroundStyle(Theme.textSoft).lineLimit(1)
                }
            }
            Spacer()
            if linkedCount > 0 {
                Text("\(linkedCount)")
                    .font(.footnote.weight(.semibold)).monospacedDigit()
                    .foregroundStyle(Theme.textMuted)
                    .padding(.horizontal, 8).padding(.vertical, 3)
                    .background(Theme.bg, in: .capsule)
            }
            Image(systemName: "chevron.right").font(.footnote).foregroundStyle(Theme.textSoft)
        }
        .padding(.horizontal, 14).padding(.vertical, 10)
        .contentShape(Rectangle())
    }

    private var subtitle: String? {
        var parts: [String] = []
        if !contact.aliases.isEmpty { parts.append(contact.aliases.joined(separator: ", ")) }
        if let b = contact.birthday { parts.append("🎂 " + ContactBirthday.text(b, hasYear: contact.birthdayHasYear)) }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }
}

// MARK: - Avatar (wiederverwendbar, z. B. später im Composer-Chip und auf Karten)

struct ContactAvatar: View {
    let contact: Contact
    var size: CGFloat = 44

    var body: some View {
        Group {
            if let data = contact.photoData ?? contact.backgroundData, let img = UIImage(data: data) {
                Image(uiImage: img).resizable().scaledToFill()
            } else {
                ZStack {
                    contact.color
                    Text(contact.initials.isEmpty ? "?" : contact.initials)
                        .font(.system(size: size * 0.38, weight: .semibold))
                        .foregroundStyle(contact.onColor)
                }
            }
        }
        .frame(width: size, height: size)
        .clipShape(.circle)
    }
}

/// Kartenhintergrund mit dem Bild eines Kontakts: Bild füllend, dunkler Verlauf für lesbare weiße Schrift.
/// Wird nur gezeigt, wenn der Kontakt ein Bild hat (`contact.cardImageData`).
struct ContactBackdrop: View {
    let data: Data
    /// Abdunklung unten/links (0…1); höher = Text besser lesbar, Bild dunkler.
    var dim: Double = 0.62

    var body: some View {
        Color.clear
            .overlay {
                if let img = UIImage(data: data) { Image(uiImage: img).resizable().scaledToFill() }
            }
            .overlay {
                LinearGradient(stops: [
                    .init(color: Theme.mediaScrim.opacity(dim * 0.55), location: 0),
                    .init(color: Theme.mediaScrim.opacity(dim * 0.35), location: 0.45),
                    .init(color: Theme.mediaScrim.opacity(dim), location: 1),
                ], startPoint: .top, endPoint: .bottom)
            }
            .clipped()
    }
}

enum ContactBirthday {
    static func text(_ date: Date, hasYear: Bool) -> String {
        let style = Date.FormatStyle.dateTime.day().month(.wide).locale(Locale(identifier: "de_DE"))
        return hasYear ? date.formatted(style.year()) : date.formatted(style)
    }
}

// MARK: - Detail / Bearbeiten

struct CtContactDetail: View {
    @Bindable var contact: Contact
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @State private var aliasText = ""
    @State private var confirmDelete = false
    @State private var pickerItem: PhotosPickerItem?

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    backgroundPreview
                        .listRowInsets(EdgeInsets())
                        .listRowBackground(Color.clear)
                }
                Section("Name") {
                    TextField("Name, z. B. Günther", text: $contact.name)
                    TextField("Weitere Namen, z. B. Mama, Mutti", text: $aliasText)
                        .onChange(of: aliasText) { _, new in
                            contact.aliases = new.split(separator: ",")
                                .map { $0.trimmingCharacters(in: .whitespaces) }
                                .filter { !$0.isEmpty }
                        }
                }
                Section {
                    Toggle("Geburtstag", isOn: Binding(
                        get: { contact.birthday != nil },
                        set: { contact.birthday = $0 ? (contact.birthday ?? Date()) : nil }
                    ))
                    if contact.birthday != nil {
                        DatePicker("Datum", selection: Binding(
                            get: { contact.birthday ?? Date() },
                            set: { contact.birthday = $0 }
                        ), displayedComponents: .date)
                        Toggle("Jahr bekannt", isOn: $contact.birthdayHasYear)
                        Toggle("Als Termin im Kalender", isOn: $contact.birthdayEvent)
                    }
                }
                Section("Farbe") {
                    HStack(spacing: 12) {
                        ForEach(Contact.palette, id: \.self) { hex in
                            Button { contact.colorHex = hex } label: {
                                Circle().fill(Theme.userColor(hex: hex))
                                    .frame(width: 30, height: 30)
                                    .overlay {
                                        if contact.colorHex == hex {
                                            Image(systemName: "checkmark").font(.footnote.weight(.bold)).foregroundStyle(Theme.onUserColor(hex: hex))
                                        }
                                    }
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel("Farbe \(hex)")
                        }
                    }
                }
                if !linked.isEmpty {
                    Section("Verknüpft") {
                        ForEach(linked, id: \.id) { item in
                            Label(item.title, systemImage: item.icon)
                        }
                    }
                }
                Section("Notiz") {
                    TextField("z. B. mag Rosen", text: $contact.note, axis: .vertical)
                }
            }
            .scrollContentBackground(.hidden)
            .background(Theme.bg)
            .navigationTitle(contact.name.isEmpty ? "Neuer Kontakt" : contact.name)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button(role: .destructive) { confirmDelete = true } label: { Image(systemName: "trash") }
                        .accessibilityLabel("Kontakt löschen")
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Fertig") { dismiss() }.fontWeight(.semibold)
                }
            }
            .confirmationDialog("Diesen Kontakt löschen?", isPresented: $confirmDelete, titleVisibility: .visible) {
                Button("Löschen", role: .destructive) {
                    contact.events.filter(\.autoBirthday).forEach(context.delete) // eigene Geburtstagstermine mit weg
                    context.delete(contact)
                    dismiss()
                }
                Button("Abbrechen", role: .cancel) {}
            } message: {
                Text("Verknüpfte Termine, Aufgaben und Notizen bleiben erhalten.")
            }
        }
        .onAppear { aliasText = contact.aliases.joined(separator: ", ") }
        .onDisappear {
            // Leer angelegter Kontakt ohne Namen wird wieder entfernt.
            if contact.name.trimmingCharacters(in: .whitespaces).isEmpty && contact.modelContext != nil {
                context.delete(contact)
            }
            BirthdaySync.run(context) // Geburtstag geändert/entfernt → Termin anpassen
        }
        .onChange(of: pickerItem) { _, item in
            guard let item else { return }
            Task {
                if let data = try? await item.loadTransferable(type: Data.self),
                   let img = UIImage(data: data), let jpg = img.jpegData(compressionQuality: 0.8) {
                    contact.backgroundData = jpg
                }
                pickerItem = nil
            }
        }
    }

    /// Vorschau, wie das Bild später auf Karten erscheint, mit Knöpfen zum Ändern/Entfernen.
    private var backgroundPreview: some View {
        ZStack(alignment: .bottomLeading) {
            Group {
                if let data = contact.cardImageData, let img = UIImage(data: data) {
                    Image(uiImage: img).resizable().scaledToFill()
                } else {
                    LinearGradient(colors: [contact.color, contact.color.opacity(0.4)], startPoint: .topLeading, endPoint: .bottomTrailing)
                        .overlay { Text(contact.initials).font(.system(size: 56, weight: .semibold)).foregroundStyle(contact.onColor.opacity(0.9)) }
                }
            }
            .frame(height: 180).frame(maxWidth: .infinity)
            .clipped()

            HStack(spacing: 8) {
                PhotosPicker(selection: $pickerItem, matching: .images) {
                    Label(contact.backgroundData == nil ? "Hintergrundbild" : "Bild ändern", systemImage: "photo")
                        .font(.footnote.weight(.semibold))
                        .padding(.horizontal, 12).frame(height: 34)
                        .glassEffect(.regular.interactive(), in: .capsule)
                }
                if contact.backgroundData != nil {
                    Button { contact.backgroundData = nil } label: {
                        Image(systemName: "xmark").font(.footnote.weight(.semibold)).frame(width: 34, height: 34)
                            .glassEffect(.regular.interactive(), in: .circle)
                    }
                    .accessibilityLabel("Hintergrundbild entfernen")
                }
            }
            .foregroundStyle(Theme.onMedia) // Glas-Knöpfe über Foto/Farbfläche, bewusst immer hell
            .environment(\.colorScheme, .dark) // color-check: ok – Glas über Medien bleibt dunkel, damit Weiß lesbar ist
            .padding(12)
        }
        .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
    }

    private struct LinkedItem { let id: PersistentIdentifier; let title: String; let icon: String }
    private var linked: [LinkedItem] {
        contact.events.map { LinkedItem(id: $0.persistentModelID, title: $0.title, icon: EntryType.event.icon) }
        + contact.tasks.map { LinkedItem(id: $0.persistentModelID, title: $0.title, icon: EntryType.task.icon) }
        + contact.notes.map { LinkedItem(id: $0.persistentModelID, title: $0.title, icon: EntryType.note.icon) }
    }
}

import SwiftUI
import SwiftData

// Wiederverwendbare Bausteine, um Termine, Aufgaben und Notizen mit einem Kontakt zu verknüpfen.
// - `EntryCover`: Coverbereich oben in der Detailansicht, übernimmt das Hintergrundbild des Kontakts.
// - `ContactLinkRow`: Zeile „Verknüpft“ mit Avatar/Name, öffnet die Auswahl.
// - `ContactPickerSheet`: Kontaktauswahl mit Suche.

/// Cover oben in der Detailansicht. Mit Kontakt: dessen Hintergrundbild (sonst Kontaktfoto, sonst Kontaktfarbe),
/// unten links Avatar und Name. Ohne Kontakt: optional ein eigenes Bild des Eintrags (z. B. Terminbild).
struct EntryCover: View {
    let contact: Contact?
    var fallbackImage: Data? = nil
    var height: CGFloat = 180

    var body: some View {
        if let contact {
            MediaHalo { coverContent(contact) }
                .accessibilityElement(children: .combine)
                .transition(.opacity)
        } else if let img = ImageCache.image(fallbackImage) {
            MediaHalo {
                Image(uiImage: img).resizable().scaledToFill()
                    .frame(height: height).frame(maxWidth: .infinity)
                    .clipped()
            }
            .accessibilityLabel("Bild zum Eintrag")
        }
    }

    private func coverContent(_ contact: Contact) -> some View {
            ZStack(alignment: .bottomLeading) {
                if let data = contact.cardImageData {
                    ContactBackdrop(data: data, focusY: 0.3)
                } else {
                    contact.color
                }
                HStack(spacing: 10) {
                    ContactAvatar(contact: contact, size: 36)
                    VStack(alignment: .leading, spacing: 1) {
                        Text("Verknüpft mit").font(.caption.weight(.medium))
                        Text(contact.name).font(.headline).lineLimit(1)
                    }
                    .mediaTextShadow(contact.cardImageData != nil) // lesbar auf jedem Foto
                }
                // Auf abgedunkeltem Foto `onMedia`, auf reiner Kontaktfarbe `onColor` (Weiß oder Navy je nach Kontrast).
                .foregroundStyle(contact.cardImageData != nil ? Theme.onMedia : contact.onColor)
                .padding(14)
            }
            .frame(height: height).frame(maxWidth: .infinity)
    }

    /// Ob überhaupt etwas angezeigt wird (für Form-Abschnitte).
    static func isVisible(contact: Contact?, fallbackImage: Data?) -> Bool {
        contact != nil || ImageCache.image(fallbackImage) != nil
    }
}

/// Zeile im Bereich „Verknüpft“. Tippen öffnet die Kontaktauswahl, ✕ löst die Verknüpfung.
/// `ink`/`muted`: Schriftfarben passend zum Untergrund (Form: `text`/`textSoft`, Notizpapier: `onPaper`/`onPaperMuted`).
struct ContactLinkRow: View {
    @Binding var contact: Contact?
    var ink: Color = Theme.text
    var muted: Color = Theme.textSoft
    @State private var picking = false

    var body: some View {
        HStack(spacing: 12) {
            Button { picking = true } label: {
                HStack(spacing: 12) {
                    if let contact {
                        ContactAvatar(contact: contact, size: 32)
                        Text(contact.name).foregroundStyle(ink).lineLimit(1)
                    } else {
                        Image(systemName: "person.crop.circle.badge.plus")
                            .font(.system(size: 22))
                            .frame(width: 32, height: 32)
                            .foregroundStyle(muted)
                        Text("Kontakt verknüpfen").foregroundStyle(ink)
                    }
                    Spacer(minLength: 0)
                    if contact == nil {
                        Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(muted)
                    }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(contact.map { "Verknüpft mit \($0.name), ändern" } ?? "Kontakt verknüpfen")

            if contact != nil {
                Button { withAnimation(.snappy) { contact = nil } } label: {
                    Image(systemName: "xmark.circle.fill").font(.system(size: 20)).foregroundStyle(muted)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Verknüpfung lösen")
            }
        }
        .sheet(isPresented: $picking) {
            ContactPickerSheet(selected: contact) { picked in
                withAnimation(.snappy) { contact = picked }
            }
            .appAppearance()
        }
    }
}

/// Auswahl eines Kontakts mit Suche (Name und weitere Namen).
struct ContactPickerSheet: View {
    let selected: Contact?
    let onPick: (Contact) -> Void

    @Environment(\.dismiss) private var dismiss
    @Query(sort: \Contact.name) private var contacts: [Contact]
    @State private var search = ""

    private var visible: [Contact] {
        let q = search.trimmingCharacters(in: .whitespacesAndNewlines)
        let named = contacts.filter { !$0.name.trimmingCharacters(in: .whitespaces).isEmpty }
        guard !q.isEmpty else { return named }
        return named.filter { c in
            c.name.localizedStandardContains(q) || c.aliases.contains { $0.localizedStandardContains(q) }
        }
    }

    var body: some View {
        NavigationStack {
            List {
                if visible.isEmpty {
                    Text(contacts.isEmpty ? "Noch keine Kontakte. Lege sie im Reiter Kontakte an." : "Kein Kontakt gefunden.")
                        .foregroundStyle(Theme.textSoft)
                        .listRowBackground(Theme.surface)
                }
                ForEach(visible) { c in
                    Button {
                        onPick(c)
                        dismiss()
                    } label: {
                        HStack(spacing: 12) {
                            ContactAvatar(contact: c, size: 36)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(c.name).foregroundStyle(Theme.text)
                                if !c.aliases.isEmpty {
                                    Text(c.aliases.joined(separator: ", ")).font(.footnote).foregroundStyle(Theme.textSoft).lineLimit(1)
                                }
                            }
                            Spacer(minLength: 0)
                            if c.persistentModelID == selected?.persistentModelID {
                                Image(systemName: "checkmark").fontWeight(.semibold).foregroundStyle(Theme.textAccent)
                            }
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .listRowBackground(Theme.surface)
                }
            }
            .scrollContentBackground(.hidden)
            .background(Theme.bg)
            .safeAreaInset(edge: .top) {
                SearchField(prompt: "Kontakt suchen", text: $search)
                    .padding(.horizontal, 16).padding(.bottom, 6)
            }
            .navigationTitle("Kontakt verknüpfen")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { SheetCancelItem { dismiss() } }
        }
        .presentationDetents([.medium, .large])
    }
}

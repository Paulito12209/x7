import SwiftUI
import UIKit
import PhotosUI
import AVFoundation
import Speech
import SwiftData

/// Ergebnis des erweiterten Composers (Karte): Typ, Titel, Details, Datum, Link, Fotos.
struct ComposerDraft {
    var type: EntryType
    var title: String
    var details: String
    var date: Date?
    /// false = ganztägig (nur Datum)
    var hasTime: Bool = false
    var link: String
    var photos: [UIImage]
    /// Im Text erkannter Kontakt („Günther besuchen“), nil = keiner oder vom Nutzer entfernt.
    var contact: Contact? = nil
}

/// Eingabe unten (Liquid Glass).
/// Ruhezustand (kein Fokus): schmale Pille, alle Elemente auf einer Mittellinie:
///   [Kamera] [Textfeld mit Platzhalter] [Waveform bzw. Senden]
/// Fokus (Tastatur aktiv) oder Diktat: Glas-Karte über abgedunkeltem Hintergrund:
///   Titel-Textfeld (mehrzeilig), optional Details- und Link-Feld,
///   Werkzeugzeile: [+] [Details] [Datum] [Link] … [Typ ⌄] [Waveform bzw. Senden]
/// Der Typ wird in @AppStorage("composerType") gespeichert; der Parameter `type` wird nicht mehr genutzt.
struct ComposerBar: View {
    var type: EntryType? = nil
    var onSubmit: (EntryType, String) -> Void
    var onPhoto: (UIImage) -> Void = { _ in }
    /// Erweiterte Übergabe. Ist sie gesetzt, wird sie statt `onSubmit` aufgerufen.
    var onSubmitDetailed: ((ComposerDraft) -> Void)? = nil
    /// Steuert die Abdunklung (Backdrop) in AppRoot. Wird schon beim ersten Antippen true,
    /// noch bevor die Tastatur erscheint. Setzt AppRoot sie auf false, schließt der Composer.
    var isActive: Binding<Bool> = .constant(false)
    /// Datum-Panel offen (Panel selbst zeichnet AppRoot an der Stelle der Tastatur).
    var showDate: Binding<Bool> = .constant(false)
    /// Gewähltes Datum (gehört AppRoot, weil dort auch das Panel liegt).
    var date: Binding<Date?> = .constant(nil)
    /// Uhrzeit bewusst hinzugefügt? (false = ganztägig, nur Datum)
    var hasTime: Binding<Bool> = .constant(false)
    /// Zähler von AppRoot: jede Erhöhung = „Tastatur zurückholen“ (Fertig/Entfernen im Datum-Panel).
    var keyboardTick: Int = 0
    /// Kontakte-Reiter: nur Textfeld + Senden, legt per `onSubmitContact` einen Kontakt an.
    /// Der gespeicherte Typ (`composerType`) bleibt unberührt.
    var contactMode: Bool = false
    var onSubmitContact: (String) -> Void = { _ in }
    /// Neues Layout: Such-Button links neben dem Composer.
    var onSearch: () -> Void = {}

    private enum Field: Hashable { case title, details, link }

    @AppStorage("composerType") private var storedType: String = EntryType.event.rawValue
    /// Neues Layout: [Suche] [Composer: Text, Kamera, Fotos, Plus] [KI/Brainstorm], Composer 8 pt flacher, Knöpfe 4 pt kleiner.
    @AppStorage("newLayout") private var newLayout = true
    @Environment(SearchPull.self) private var search
    @State private var text = ""
    @State private var details = ""
    @State private var link = ""
    @State private var photos: [UIImage] = []
    @State private var showDetails = false
    @State private var showLink = false
    @State private var dictationBase = ""
    @State private var dictation = Dictation()
    @State private var showCamera = false
    @State private var showBrainstorm = false
    @State private var showGallery = false
    @State private var photoItem: PhotosPickerItem?
    @FocusState private var field: Field?
    @Query(sort: \Contact.name) private var contacts: [Contact]
    /// Kontakte, die der Nutzer per ✕ für diesen Entwurf abgelehnt hat (bis der Text geleert wird).
    @State private var rejectedContacts: Set<PersistentIdentifier> = []
    /// Kontakt, für den schon ein Geburtstagsdatum vorgeschlagen wurde (nur einmal pro Entwurf).
    @State private var birthdaySuggestedFor: PersistentIdentifier?

    init(type: EntryType? = nil,
         onSubmit: @escaping (EntryType, String) -> Void,
         onPhoto: @escaping (UIImage) -> Void = { _ in },
         onSubmitDetailed: ((ComposerDraft) -> Void)? = nil,
         isActive: Binding<Bool> = .constant(false),
         showDate: Binding<Bool> = .constant(false),
         date: Binding<Date?> = .constant(nil),
         hasTime: Binding<Bool> = .constant(false),
         keyboardTick: Int = 0,
         contactMode: Bool = false,
         onSubmitContact: @escaping (String) -> Void = { _ in },
         onSearch: @escaping () -> Void = {}) {
        self.onSearch = onSearch
        self.contactMode = contactMode
        self.onSubmitContact = onSubmitContact
        self.hasTime = hasTime
        self.keyboardTick = keyboardTick
        self.type = type
        self.onSubmit = onSubmit
        self.onPhoto = onPhoto
        self.onSubmitDetailed = onSubmitDetailed
        self.isActive = isActive
        self.showDate = showDate
        self.date = date
    }

    /// Gespeicherter Typ (Standard: Termin).
    private var entryType: EntryType {
        get { EntryType(rawValue: storedType) ?? .event }
        nonmutating set { storedType = newValue.rawValue }
    }

    private var typeBinding: Binding<EntryType> {
        Binding(get: { entryType }, set: { entryType = $0 })
    }

    /// Im Titel erkannter Kontakt, sofern nicht abgelehnt.
    private var matchedContact: Contact? {
        guard !contactMode, let c = ContactMatcher.match(in: text, contacts: contacts.filter { !rejectedContacts.contains($0.persistentModelID) })
        else { return nil }
        return c
    }

    private var hasText: Bool { !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
    private var listening: Bool { dictation.isListening }
    /// Karte statt Pille: Tastatur aktiv, Diktat läuft oder ein Dialog (Datum, Kamera, Galerie) ist offen.
    private var expanded: Bool { field != nil || listening || showDate.wrappedValue || showCamera || showGallery }
    /// In Ruhe Kapsel (Radius = halbe Höhe 64 pt), aufgeklappt Karte mit 28 pt.
    private var shape: RoundedRectangle { RoundedRectangle(cornerRadius: expanded ? 28 : 32, style: .continuous) }

    /// Ruhezustand im neuen Layout: kleinere Knöpfe (40 statt 44 pt).
    /// Neues Layout: alle Knöpfe und der Composer 52 pt hoch, Icons 18 pt.
    private var compact: Bool { newLayout && !expanded }
    /// Neues Layout: Knopfflächen im Composer 40 pt (Icon 18 pt, ohne sichtbare Fläche), Composer 52 pt hoch.
    private var buttonSize: CGFloat { newLayout ? 36 : 44 }
    /// Icons im Composer (Kamera, Fotos, Plus, Senden): 16 pt. Die Such- und Wave-Knöpfe außen behalten 18 pt.
    private var composerIcon: CGFloat { newLayout ? 16 : 22 }
    private var circleSize: CGFloat { 52 }
    private var iconSize: CGFloat { newLayout ? 18 : 22 }

    var body: some View {
        if newLayout {
            HStack(spacing: 8) {
                if !expanded { sideCircle(label: "Suchen", action: onSearch) {
                        Image(systemName: "magnifyingglass")
                            .font(.system(size: iconSize, weight: .medium))
                            .foregroundStyle(Theme.onSurface)
                    }
                    .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { search.pillFrame = $0 }
                    .transition(.opacity.combined(with: .scale(scale: 0.8))) }
                card
                if !expanded { sideCircle(label: "Diktat und Brainstorm", action: { showBrainstorm = true }) { DictationMark(active: listening) }
                    .transition(.opacity.combined(with: .scale(scale: 0.8))) }
            }
            .animation(.smooth(duration: 0.3), value: expanded)
        } else {
            card
        }
    }

    /// Runder weißer Knopf neben dem Composer (Suche links, Diktat/KI rechts). Liegt auf dem Glas-Unterbau, deshalb
    /// volle Fläche `surface` statt eigenem Glas.
    private func sideCircle<Content: View>(label: String, action: @escaping () -> Void, @ViewBuilder content: () -> Content) -> some View {
        Button(action: action) {
            content()
                .frame(width: circleSize, height: circleSize)
                .modifier(FrostedSurface(shape: Circle()))
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }

    /// Platzhalter im neuen Layout: Verb + Art, je nach gewähltem Typ.
    private var newPlaceholder: String {
        if contactMode { return "Kontakt anlegen" }
        switch entryType {
        case .event: return "Termin anlegen"
        case .task: return "Aufgabe anlegen"
        case .note: return "Notiz anlegen"
        }
    }

    private var card: some View {
        VStack(alignment: .leading, spacing: 10) {
            // Eingabezeile. Das Titel-Textfeld bleibt an derselben Stelle, damit der Fokus beim Umschalten erhalten bleibt.
            HStack(alignment: .center, spacing: compact ? 4 : 8) {
                if !expanded && !contactMode && !newLayout { cameraButton }

                TextField("", text: $text, prompt: Text(listening ? "hört zu …" : (newLayout ? newPlaceholder : (contactMode ? "Neuer Kontakt …" : entryType.placeholder))).foregroundStyle(listening ? Theme.textAccent : Theme.textPlaceholder), axis: .vertical)
                    .lineLimit(1...6)
                    .textFieldStyle(.plain)
                    .font(compact ? .system(size: 15) : .body)
                    .foregroundStyle(Theme.text)
                    .tint(Theme.tint)
                    .autocorrectionDisabled() // blendet die Vorschlagsleiste über der Tastatur aus
                    .focused($field, equals: .title)
                    .submitLabel(.send)
                    .onSubmit(submit)
                    .frame(maxWidth: .infinity, minHeight: newLayout ? 52 : 44, alignment: .leading)
                    // Ruhezustand: unsichtbare Fläche über dem Textfeld. Beim Berühren erscheint der Backdrop sofort,
                    // beim Loslassen wird das Textfeld fokussiert (Tastatur kommt).
                    .overlay {
                        if field == nil {
                            Color.clear
                                .contentShape(Rectangle())
                                .gesture(DragGesture(minimumDistance: 0)
                                    .onChanged { _ in activate() }
                                    .onEnded { _ in field = .title })
                        }
                    }

                if !expanded {
                    if newLayout && !contactMode && !hasText {
                        // Rechts im Composer: Kamera, Fotos (direkt aus der Mediathek), Plus (Popup).
                        HStack(spacing: 0) {
                            cameraButton
                            photosButton
                            attachMenu
                        }
                    } else {
                        trailingButton
                    }
                }
            }

            if expanded {
                if !contactMode && (showDetails || !details.isEmpty) {
                    TextField("", text: $details, prompt: Text("Details …").foregroundStyle(Theme.textSoft), axis: .vertical)
                        .lineLimit(1...8)
                        .textFieldStyle(.plain)
                        .font(.subheadline)
                        .foregroundStyle(Theme.textMuted)
                        .tint(Theme.tint)
                        .autocorrectionDisabled()
                        .focused($field, equals: .details)
                        .padding(.horizontal, 6)
                }
                if !contactMode && (showLink || !link.isEmpty) {
                    TextField("", text: $link, prompt: Text("https://…").foregroundStyle(Theme.textSoft))
                        .textFieldStyle(.plain)
                        .font(.subheadline)
                        .foregroundStyle(Theme.textMuted)
                        .tint(Theme.tint)
                        .keyboardType(.URL)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .focused($field, equals: .link)
                        .padding(.horizontal, 6)
                }
                if let contact = matchedContact {
                    contactChip(contact)
                        .transition(.scale(scale: 0.85, anchor: .leading).combined(with: .opacity))
                }
                toolRow
            }
        }
        .padding(.leading, expanded ? 14 : (newLayout ? 16 : 10))
        .padding(.trailing, expanded ? 14 : (newLayout ? 4 : 10))
        .padding(.vertical, expanded ? 14 : (newLayout ? 0 : 6))
        .frame(minHeight: expanded ? 0 : (newLayout ? 52 : 64)) // Ruhehöhe: neues Layout 52 pt, sonst 56 + 8 pt
        // Eigener Blur unter dem Glas: Überschriften dahinter werden weichgezeichnet statt verzerrt, der Platzhalter bleibt lesbar.
        .modifier(ComposerCardSurface(newLayout: newLayout, shape: shape))
        .animation(.smooth(duration: 0.3), value: expanded)
        .animation(.snappy, value: listening)
        .animation(.snappy, value: hasText)
        .animation(.snappy, value: showDetails)
        .animation(.snappy, value: showLink)
        .animation(.snappy, value: matchedContact?.persistentModelID)
        .onChange(of: text) { _, new in
            if new.isEmpty { rejectedContacts = []; birthdaySuggestedFor = nil }
            suggestBirthdayIfNeeded()
        }
        .photosPicker(isPresented: $showGallery, selection: $photoItem, matching: .images)
        .onChange(of: photoItem) { _, item in loadPhoto(item) }
        .onChange(of: field) { _, new in
            if new != nil {
                showDate.wrappedValue = false // Tastatur kommt zurück -> Datum-Panel weg
                Self.hideSuggestionBar()
            }
        }
        // showDate bleibt bis zum Fokus true (siehe onChange(of: field)) -> Composer bleibt durchgehend aufgeklappt.
        .onChange(of: keyboardTick) { _, _ in field = .title }
        .onChange(of: expanded) { _, new in
            if new { activate() } else { setActive(false) }
        }
        .onChange(of: isActive.wrappedValue) { _, new in if !new && expanded { dismiss() } }
        .fullScreenCover(isPresented: $showBrainstorm) { BrainstormScreen().appAppearance() }
        .fullScreenCover(isPresented: $showCamera) {
            CameraPicker { image in
                showCamera = false
                if let image { addPhoto(image) }
            }
            .ignoresSafeArea()
            .appAppearance()
        }
    }

    // MARK: - Hintergrund

    private func activate() {
        guard !isActive.wrappedValue else { return }
        setActive(true)
        // Falls die Berührung nicht zum Fokus führt (z. B. Wischen), Backdrop wieder ausblenden.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) {
            if !expanded { setActive(false) }
        }
    }

    private func setActive(_ value: Bool) {
        guard isActive.wrappedValue != value else { return }
        withAnimation(.easeOut(duration: 0.18)) { isActive.wrappedValue = value }
    }

    /// Entfernt die (leere) Vorschlagsleiste über der Tastatur, damit der Composer tiefer sitzt.
    private static func hideSuggestionBar() {
        DispatchQueue.main.async {
            guard let r = UIResponder.currentFirstResponder() else { return }
            // Die Leiste verschwindet nur, wenn nichts mehr darin angezeigt werden kann:
            // keine Korrektur, keine Rechtschreibprüfung, keine Inline-Vorhersage, keine Schreibwerkzeuge.
            if let tv = r as? UITextView {
                tv.autocorrectionType = .no
                tv.spellCheckingType = .no
                tv.inlinePredictionType = .no
                tv.writingToolsBehavior = .none
                tv.smartInsertDeleteType = .no
            } else if let tf = r as? UITextField {
                tf.autocorrectionType = .no
                tf.spellCheckingType = .no
                tf.inlinePredictionType = .no
                tf.writingToolsBehavior = .none
                tf.smartInsertDeleteType = .no
            }
            r.inputAssistantItem.leadingBarButtonGroups = []
            r.inputAssistantItem.trailingBarButtonGroups = []
            r.reloadInputViews()
        }
    }

    private func dismiss() {
        field = nil
        showDate.wrappedValue = false
        dictation.stop()
    }

    // MARK: - Werkzeugzeile (Karte)

    private var toolRow: some View {
        HStack(spacing: 0) {
            if contactMode {
                Spacer(minLength: 4)
                trailingButton
            } else {
            plusMenu
            toolIcon("Details hinzufügen", icon: "text.alignleft", active: !details.isEmpty) {
                showDetails.toggle()
                if showDetails { field = .details }
            }
            if entryType != .note {
                dateIcon
            }
            toolIcon("Verknüpfung hinzufügen", icon: "link", active: !link.isEmpty) {
                showLink.toggle()
                if showLink { field = .link }
            }
            if !photos.isEmpty {
                toolIcon("\(photos.count) Foto(s)", icon: "photo", active: true) {}
            }
            Spacer(minLength: 4)
            HStack(spacing: 10) { // Abstand zwischen Typ-Pille und Waveform/Senden
                typeMenu
                trailingButton
            }
            }
        }
    }

    private var dateIcon: some View {
        toolIcon("Datum hinzufügen", icon: hasTime.wrappedValue && entryType == .event ? "calendar.badge.clock" : "calendar", active: date.wrappedValue != nil) {
            if date.wrappedValue == nil { date.wrappedValue = Date() }
            field = nil // Tastatur ausblenden, AppRoot zeigt stattdessen das Datum-Panel
            showDate.wrappedValue = true
        }
    }

    /// Nacktes Icon ohne Hintergrund. Aktiv = Theme.text, inaktiv = Theme.textSoft (≥ 4,5 : 1 auf Glas).
    private func toolIcon(_ label: String, icon: String, active: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.title3)
                .foregroundStyle(active ? Theme.text : Theme.textSoft)
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }

    // MARK: - Kontakt

    /// Chip mit Bild und Name des erkannten Kontakts; ✕ löst die Verknüpfung für diesen Entwurf.
    private func contactChip(_ contact: Contact) -> some View {
        HStack(spacing: 8) {
            ContactAvatar(contact: contact, size: 26)
            Text(contact.name)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Theme.text)
                .lineLimit(1)
            Button {
                rejectedContacts.insert(contact.persistentModelID)
            } label: {
                Image(systemName: "xmark")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(Theme.textMuted)
                    .frame(width: 26, height: 26)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Verknüpfung mit \(contact.name) entfernen")
        }
        .padding(.leading, 4).padding(.trailing, 2).padding(.vertical, 3)
        .glassEffect(.regular.tint(contact.color.opacity(0.35)), in: .capsule)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Verknüpft mit \(contact.name)")
    }

    /// „Günther Geburtstag“: Ist der Geburtstag bekannt und noch kein Datum gesetzt, nächsten Geburtstag eintragen (ganztägig).
    private func suggestBirthdayIfNeeded() {
        guard !contactMode, entryType != .note, date.wrappedValue == nil,
              let c = matchedContact, birthdaySuggestedFor != c.persistentModelID,
              ContactMatcher.mentionsBirthday(text),
              let next = c.nextBirthday(after: Date()) else { return }
        birthdaySuggestedFor = c.persistentModelID
        date.wrappedValue = next
        hasTime.wrappedValue = false
    }

    // MARK: - Teile

    private var cameraButton: some View {
        Button { showCamera = true } label: {
            glyph("camera")
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Foto aufnehmen")
    }

    /// Neues Layout: öffnet direkt die Fotomediathek, das Bild wird angehängt.
    private var photosButton: some View {
        Button { showGallery = true } label: { glyph("photo") }
            .buttonStyle(.plain)
            .accessibilityLabel("Foto aus Mediathek anhängen")
    }

    /// Neues Layout: Plus öffnet ein Popup. Die Einträge sind vorerst ohne Funktion.
    private var attachMenu: some View {
        Menu {
            Button("Dateien", systemImage: "doc") {}
            Button("Erwähnung", systemImage: "at") {}
        } label: {
            glyph("plus")
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Hinzufügen")
    }

    private var plusMenu: some View {
        Menu {
            Button("Foto aufnehmen", systemImage: "camera") { showCamera = true }
            Button("Aus Galerie", systemImage: "photo.on.rectangle") { showGallery = true }
        } label: {
            glyph("plus")
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Anhängen")
    }

    /// Typ-Pille: nur im expandierten Zustand sichtbar (in der Werkzeugzeile).
    private var typeMenu: some View {
        Menu {
            Picker("Typ", selection: typeBinding) {
                ForEach(EntryType.allCases) { t in
                    Label(t.label, systemImage: t.icon).tag(t)
                }
            }
        } label: {
            HStack(spacing: 4) {
                Text(entryType.label)
                    .font(.subheadline.weight(.semibold))
                Image(systemName: "chevron.down")
                    .font(.caption2.weight(.bold))
            }
            .foregroundStyle(Theme.text)
            .padding(.horizontal, 12)
            .frame(height: 44)
            .glassEffect(.regular.interactive(), in: .capsule)
        }
        .buttonStyle(.plain)
        .fixedSize()
    }

    /// Senden-Button = Reiterfarbe der gewählten Kategorie als volle Fläche + passende Schrift
    /// (Weiß auf Navy-Blau/Blau, Navy auf Gold). Volle Fläche statt getöntem Glas,
    /// weil getöntes Glas im Hellmodus aufhellt und Weiß dann unlesbar würde.
    private var sendPair: TokenPair {
        if contactMode { return AppTab.contacts.pair }
        switch entryType {
        case .event: return AppTab.events.pair
        case .task: return AppTab.tasks.pair
        case .note: return AppTab.notes.pair
        }
    }

    private var trailingButton: some View {
        Button {
            if hasText { submit() } else if listening { toggleDictation() } else { showBrainstorm = true }
        } label: {
            Image(systemName: hasText ? "arrow.up" : "waveform")
                .font(newLayout ? .system(size: composerIcon, weight: .semibold) : .title3.weight(.semibold))
                .symbolEffect(.variableColor.iterative, options: .repeating, isActive: listening && !hasText)
                .contentTransition(.symbolEffect(.replace))
                .foregroundStyle(hasText ? sendPair.on : Theme.text)
                .frame(width: buttonSize, height: buttonSize)
                .background(hasText ? sendPair.fill : Color.clear, in: Circle())
                .contentShape(Circle())
                .animation(.smooth(duration: 0.3), value: contactMode ? EntryType.event : entryType) // Farbe wechselt weich mit der Kategorie
        }
        .buttonStyle(.plain)
        .accessibilityLabel(hasText ? "Senden" : (listening ? "Diktat stoppen" : "Brainstorm starten"))
    }

    private func glyph(_ symbol: String) -> some View {
        Image(systemName: symbol)
            .font(newLayout ? .system(size: composerIcon, weight: .semibold) : .title3.weight(.semibold))
            .foregroundStyle(Theme.text)
            .frame(width: buttonSize, height: buttonSize)
            .contentShape(Circle())
    }

    // MARK: - Aktionen

    private func submit() {
        let title = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !title.isEmpty else { return }
        dictation.stop()
        if contactMode {
            onSubmitContact(title)
        } else if let onSubmitDetailed {
            onSubmitDetailed(ComposerDraft(
                type: entryType,
                title: title,
                details: details.trimmingCharacters(in: .whitespacesAndNewlines),
                date: date.wrappedValue,
                hasTime: hasTime.wrappedValue,
                link: link.trimmingCharacters(in: .whitespacesAndNewlines),
                photos: photos,
                contact: matchedContact))
        } else {
            onSubmit(entryType, title)
        }
        text = ""
        details = ""
        link = ""
        date.wrappedValue = nil
        hasTime.wrappedValue = false
        showDate.wrappedValue = false
        photos = []
        rejectedContacts = []
        birthdaySuggestedFor = nil
        showDetails = false
        showLink = false
        field = nil
    }

    private func toggleDictation() {
        if listening {
            dictation.stop()
            return
        }
        dictationBase = text
        dictation.onText = { partial in
            text = dictationBase.isEmpty ? partial : dictationBase + " " + partial
        }
        dictation.start()
    }

    private func addPhoto(_ image: UIImage) {
        photos.append(image)
        onPhoto(image)
    }

    private func loadPhoto(_ item: PhotosPickerItem?) {
        guard let item else { return }
        Task {
            if let data = try? await item.loadTransferable(type: Data.self),
               let image = UIImage(data: data) {
                addPhoto(image)
            }
            photoItem = nil
        }
    }
}

extension UIResponder {
    private static weak var captured: UIResponder?
    /// Aktueller First Responder (z. B. das fokussierte Textfeld).
    static func currentFirstResponder() -> UIResponder? {
        captured = nil
        UIApplication.shared.sendAction(#selector(captureFirstResponder), to: nil, from: nil, for: nil)
        return captured
    }
    @objc private func captureFirstResponder() { UIResponder.captured = self }
}

// MARK: - Diktat

/// Spracherkennung (de-DE) mit AVAudioEngine. Fehler werden still behandelt.
@MainActor @Observable
final class Dictation {
    private(set) var isListening = false
    @ObservationIgnored var onText: ((String) -> Void)?
    @ObservationIgnored private let recognizer = SFSpeechRecognizer(locale: Locale(identifier: "de-DE"))
    @ObservationIgnored private let engine = AVAudioEngine()
    @ObservationIgnored private var request: SFSpeechAudioBufferRecognitionRequest?
    @ObservationIgnored private var task: SFSpeechRecognitionTask?

    func start() {
        Task {
            // Berechtigungs-Callbacks kommen auf Hintergrund-Threads -> nonisolated kapseln.
            guard await Self.requestPermissions() else { return }
            begin()
        }
    }

    nonisolated private static func requestPermissions() async -> Bool {
        let speech = await withCheckedContinuation { (c: CheckedContinuation<Bool, Never>) in
            SFSpeechRecognizer.requestAuthorization { c.resume(returning: $0 == .authorized) }
        }
        guard speech else { return false }
        return await withCheckedContinuation { (c: CheckedContinuation<Bool, Never>) in
            AVAudioApplication.requestRecordPermission { c.resume(returning: $0) }
        }
    }

    /// Der Ergebnis-Callback kommt auf einer Hintergrund-Queue -> nonisolated.
    nonisolated private static func makeTask(recognizer: SFSpeechRecognizer, request: SFSpeechAudioBufferRecognitionRequest, handler: @escaping @Sendable (String?, Bool) -> Void) -> SFSpeechRecognitionTask {
        recognizer.recognitionTask(with: request) { result, error in
            handler(result?.bestTranscription.formattedString, error != nil || (result?.isFinal ?? false))
        }
    }

    /// Der Tap läuft auf dem Audio-Thread -> darf nicht @MainActor-isoliert sein.
    nonisolated private static func installTap(on input: AVAudioInputNode, request: SFSpeechAudioBufferRecognitionRequest) {
        input.removeTap(onBus: 0)
        let format = input.outputFormat(forBus: 0)
        input.installTap(onBus: 0, bufferSize: 1024, format: format) { buffer, _ in
            request.append(buffer)
        }
    }

    func stop() {
        guard isListening || request != nil else { return }
        engine.stop()
        engine.inputNode.removeTap(onBus: 0)
        request?.endAudio()
        task?.cancel()
        request = nil
        task = nil
        isListening = false
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }

    private func begin() {
        guard !isListening, let recognizer, recognizer.isAvailable else { return }
        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.record, mode: .measurement, options: [])
            try session.setActive(true, options: .notifyOthersOnDeactivation)

            let request = SFSpeechAudioBufferRecognitionRequest()
            request.shouldReportPartialResults = true
            self.request = request

            Self.installTap(on: engine.inputNode, request: request)
            engine.prepare()
            try engine.start()
            isListening = true

            task = Self.makeTask(recognizer: recognizer, request: request) { [weak self] transcript, finished in
                Task { @MainActor in
                    guard let self else { return }
                    if let transcript { self.onText?(transcript) }
                    if finished { self.stop() }
                }
            }
        } catch {
            stop()
        }
    }
}

// MARK: - Regenbogen-Schimmer (Brainstorm)

/// Weicher, langsam wandernder Regenbogen am unteren Rand der Pille bzw. Karte.
struct RainbowShimmer: View {
    var intense: Bool

    private let palette: [Color] = Theme.decoRainbow // Rosa, Violett, Blau, Orange, Grün, Rosa

    var body: some View {
        TimelineView(.animation) { context in
            let t = context.date.timeIntervalSinceReferenceDate
            let degrees = t * (intense ? 120 : 20)
            GeometryReader { geo in
                AngularGradient(
                    gradient: Gradient(colors: palette),
                    center: .center,
                    startAngle: .degrees(degrees),
                    endAngle: .degrees(degrees + 360)
                )
                .frame(height: geo.size.height * 0.9)
                .blur(radius: intense ? 12 : 16)
                .opacity(intense ? 0.85 : 0.28)
                .frame(maxHeight: .infinity, alignment: .bottom)
            }
        }
        .allowsHitTesting(false)
    }
}

// MARK: - Kamera

/// UIImagePickerController (Kamera, Fallback Fotomediathek) für fullScreenCover.
struct CameraPicker: UIViewControllerRepresentable {
    var onFinish: (UIImage?) -> Void

    func makeUIViewController(context: Context) -> UIImagePickerController {
        let picker = UIImagePickerController()
        picker.sourceType = UIImagePickerController.isSourceTypeAvailable(.camera) ? .camera : .photoLibrary
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ uiViewController: UIImagePickerController, context: Context) {}

    func makeCoordinator() -> Coordinator { Coordinator(onFinish: onFinish) }

    @MainActor
    final class Coordinator: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
        let onFinish: (UIImage?) -> Void

        init(onFinish: @escaping (UIImage?) -> Void) { self.onFinish = onFinish }

        func imagePickerController(_ picker: UIImagePickerController,
                                   didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]) {
            onFinish(info[.originalImage] as? UIImage)
        }

        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) {
            onFinish(nil)
        }
    }
}

#Preview("Composer – dunkel") {
    ZStack(alignment: .bottom) {
        Theme.bg.ignoresSafeArea()
        ComposerBar(onSubmit: { type, text in
            print(type, text)
        })
        .padding(.horizontal, 12)
        .padding(.bottom, 8)
    }
    .preferredColorScheme(.dark)
}

#Preview("Composer – Karte, dunkel") {
    ZStack(alignment: .bottom) {
        Theme.bg.ignoresSafeArea()
        ComposerBar(onSubmit: { _, _ in }, onSubmitDetailed: { draft in
            print(draft.title, draft.details)
        })
        .padding(.horizontal, 12)
        .padding(.bottom, 8)
    }
    .preferredColorScheme(.dark)
}


// MARK: - Datum-Panel (an der Stelle der Tastatur)

/// Eigener Datum-Picker unterhalb des Composers (Höhe bestimmt AppRoot, mindestens Tastaturhöhe).
/// Kopfzeile wie ein natives Sheet: [Entfernen] Titel [✓]. Darunter links der grafische Kalender,
/// rechts eine schmale Spalte: Uhr-Button (nur Termine) und gedrehte Schnellauswahl-Pillen.
struct ComposerDatePanel: View {
    @Binding var date: Date?
    @Binding var hasTime: Bool
    /// Meldet die natürliche Höhe des Panels an AppRoot (damit der Composer nie überdeckt wird).
    @Binding var contentHeight: CGFloat
    var withTime: Bool
    var tint: Color
    var onRemove: () -> Void
    var onDone: () -> Void

    // Stellschrauben
    private let corner: CGFloat = 34        // Rundung der oberen Panel-Ecken (wie Tastatur)
    private let inset: CGFloat = 12         // Innenabstand links/rechts/oben der Kopfzeile (Buttons sitzen ~konzentrisch: 34 - 22 = 12)
    private let buttonSize: CGFloat = 44    // Sheet-Toolbar-Buttons: 44 pt hoch, Kreis 44×44
    private let cardRadius: CGFloat = 22    // Rundung der Inhalts-Container
    private let columnWidth: CGFloat = 60   // Breite des rechten Containers
    /// Tastatur-Grau: iOS-Tastatur hell im Hellmodus, dunkel im Dunkelmodus
    private let keyboardGray = Theme.keyboardGray
    /// Karten-Hintergrund: echter Blur (.thinMaterial) + leichte Aufhellung (im Hellmodus leichte Abdunklung)
    private let cardLift = Theme.hairlineSoft
    private func cardBackground<S: Shape>(_ shape: S) -> some View {
        shape.fill(.thinMaterial).overlay(shape.fill(cardLift))
    }

    @State private var showTime = false
    private let wheelToAmPmGap: CGFloat = 32    // Abstand Zeitrad ↔ AM/PM
    private let wheelHeight: CGFloat = 180     // sichtbare Höhe des Zeitrads (kappt den Leerraum um das native Rad)
    private let amPmBottomGap: CGFloat = 20     // Abstand der AM/PM-Buttons zur Unterkante ihres Containers
    private let bottomGap: CGFloat = 16         // Luft unter den Karten
    private var screenW: CGFloat { UIScreen.main.bounds.width }
    /// Breite der großen Karte (Kalender bzw. Uhrzeit-Räder); die kleine ist columnWidth.
    private var wideW: CGFloat { screenW - inset - 10 - columnWidth }

    private var cal: Calendar {
        var c = Calendar.current
        c.locale = Locale(identifier: "de_DE")
        c.firstWeekday = 2 // Woche beginnt am Montag
        return c
    }
    private var current: Date { date ?? Date() }
    private var timeMode: Bool { showTime && withTime }
    private var shape: UnevenRoundedRectangle {
        UnevenRoundedRectangle(topLeadingRadius: corner, topTrailingRadius: corner, style: .continuous)
    }

    /// Uhrzeit-Ansicht: „Entfernen“ löscht nur die Uhrzeit (Datum bleibt, zurück zum Kalender). Kalender-Ansicht: alles entfernen.
    private func removeTapped() {
        if timeMode {
            hasTime = false
            setTimeMode(false)
        } else {
            onRemove()
        }
    }

    private func setTimeMode(_ on: Bool) { withAnimation(.smooth(duration: 0.35)) { showTime = on } }

    var body: some View {
        VStack(spacing: 0) {
            header
            bodyRow
        }
        .fixedSize(horizontal: false, vertical: true)
        .onGeometryChange(for: CGFloat.self, of: { $0.size.height }) { contentHeight = $0 }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        // Das Sheet selbst ist Liquid Glass (leicht ins Tastatur-Grau getönt, 0 = klar, 1 = deckend)
        .glassEffect(.regular.tint(keyboardGray.opacity(0.55)), in: shape)
    }

    // MARK: Kopfzeile

    private var header: some View {
        ZStack {
            Text(timeMode ? "Uhrzeit" : "Datum")
                .font(.headline).foregroundStyle(Theme.text)
                .contentTransition(.opacity)
            HStack {
                Button(action: removeTapped) {
                    Text("Entfernen")
                        .font(.body)
                        .foregroundStyle(Theme.textDanger)
                        .padding(.horizontal, 18)
                        .frame(height: buttonSize)
                        .glassEffect(.regular.interactive(), in: .capsule)
                }
                Spacer()
                Button(action: onDone) {
                    Image(systemName: "checkmark")
                        .font(.body.weight(.bold))
                        .frame(width: buttonSize, height: buttonSize)
                        .tokenFill(.accent, in: Circle()) // volle Fläche: Weiß ≥ 4,5 : 1 in beiden Modi
                        .glassEffect(.regular.interactive(), in: .circle)
                }
                .accessibilityLabel("Fertig")
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, inset)
        .padding(.top, inset)
        .padding(.bottom, 8)
    }

    // MARK: Zwei Karten (Kalender-Ansicht ↔ gespiegelte Uhrzeit-Ansicht)

    /// Links: Kalender-Karte (groß) bzw. „Zum Kalender“ (schmal, bündig am linken Rand).
    /// Rechts: Knopf-Karte (schmal, bündig am rechten Rand) bzw. Uhrzeit-Karte (groß).
    private var bodyRow: some View {
        HStack(alignment: .top, spacing: 10) {
            leftCard
            rightCard
        }
        .padding(.leading, timeMode ? 0 : inset)
        .padding(.trailing, timeMode ? inset : 0)
        .padding(.top, 2)
        .padding(.bottom, bottomGap)
        // Höhe bestimmt der Kalender (liegt in der Uhrzeit-Ansicht unsichtbar weiter im Layout) -> das Sheet bleibt gleich hoch
        .animation(.smooth(duration: 0.35), value: showTime)
    }

    private var leftCard: some View {
        let r: CGFloat = timeMode ? 0 : cardRadius
        return ZStack {
            DatePicker("Datum", selection: Binding(get: { current }, set: { setDay($0) }),
                       displayedComponents: [.date])
                .datePickerStyle(.graphical)
                .labelsHidden()
                .environment(\.locale, Locale(identifier: "de_DE"))
                .environment(\.calendar, cal)
                .tint(Theme.tint)
                .padding(8)
                .frame(width: wideW)
                .opacity(timeMode ? 0 : 1)
                .allowsHitTesting(!timeMode)
            // Oben + (nächster Tag), Mitte „Zum Kalender“ + Datum (gedreht), unten − (voriger Tag); getrennt durch Linien
            VStack(spacing: 0) {
                dayStepButton("plus", delta: 1, label: "Einen Tag später")
                divider
                Button { setTimeMode(false) } label: {
                    HStack(spacing: 12) { // Abstand Icon ↔ Text (vorher 8)
                        Image(systemName: "calendar").font(.title3) // Icon wieder groß
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Zum Kalender")
                                .font(.system(size: 11, weight: .semibold)) // 2 pt kleiner (vorher 13)
                                .foregroundStyle(Theme.text)
                            Text(current.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated)
                                .locale(Locale(identifier: "de_DE"))))
                                .font(.system(size: 14, weight: .medium)) // 2 pt größer (vorher 12)
                                .foregroundStyle(Theme.textMuted)
                                .contentTransition(.numericText())
                        }
                    }
                    .foregroundStyle(Theme.text)
                    .fixedSize()
                    .rotationEffect(.degrees(-90))
                    .frame(width: columnWidth)
                    .frame(maxHeight: .infinity)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                divider
                dayStepButton("minus", delta: -1, label: "Einen Tag früher")
            }
            .frame(width: columnWidth)
            .frame(maxHeight: .infinity)
            .opacity(timeMode ? 1 : 0)
            .allowsHitTesting(timeMode)
        }
        .frame(width: timeMode ? columnWidth : wideW)
        .frame(maxHeight: .infinity)
        .clipped()
        .background(cardBackground(UnevenRoundedRectangle(topLeadingRadius: r, bottomLeadingRadius: r,
                                                           bottomTrailingRadius: cardRadius, topTrailingRadius: cardRadius,
                                                           style: .continuous)))
        .clipShape(UnevenRoundedRectangle(topLeadingRadius: r, bottomLeadingRadius: r,
                                          bottomTrailingRadius: cardRadius, topTrailingRadius: cardRadius, style: .continuous))
    }

    private var rightCard: some View {
        let r: CGFloat = timeMode ? cardRadius : 0
        return ZStack {
            sideColumn
                .opacity(timeMode ? 0 : 1)
                .allowsHitTesting(!timeMode)
            timeContent
                .opacity(timeMode ? 1 : 0)
                .allowsHitTesting(timeMode)
        }
        .frame(width: timeMode ? wideW : columnWidth)
        .frame(maxHeight: .infinity)
        .clipped()
        .background(cardBackground(UnevenRoundedRectangle(topLeadingRadius: cardRadius, bottomLeadingRadius: cardRadius,
                                                           bottomTrailingRadius: r, topTrailingRadius: r, style: .continuous)))
        .clipShape(UnevenRoundedRectangle(topLeadingRadius: cardRadius, bottomLeadingRadius: cardRadius,
                                          bottomTrailingRadius: r, topTrailingRadius: r, style: .continuous))
    }

    /// Uhr-Button + Schnellauswahl-Pillen (ohne eigenes Glas, getrennt durch Linien).
    private var sideColumn: some View {
        VStack(spacing: 0) {
            if withTime {
                Button { setTimeMode(true) } label: {
                    Image(systemName: hasTime ? "clock.badge.checkmark" : "clock")
                        .font(.title3)
                        .foregroundStyle(hasTime ? Theme.textAccent : Theme.text)
                        .frame(width: columnWidth, height: 64)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Uhrzeit einstellen")
                divider
            }
            ForEach(Array(quickOptions.enumerated()), id: \.element.title) { i, opt in
                if i > 0 { divider }
                Button { pick(opt.day) } label: {
                    Text(opt.title)
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(Theme.text)
                        .fixedSize()
                        .rotationEffect(.degrees(-90))
                        .frame(width: columnWidth)
                        .frame(maxHeight: .infinity)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .frame(width: columnWidth)
        .animation(.smooth(duration: 0.3), value: quickOptions.map(\.title))
    }

    /// Grau der +/−-Icons
    private let stepIconColor = Theme.textSoft

    /// +/− nur als Icon (kein Button-Hintergrund), Tippfläche = ganze Zelle.
    private func dayStepButton(_ icon: String, delta: Int, label: String) -> some View {
        Button { shiftDay(delta) } label: {
            Image(systemName: icon)
                .font(.title3.weight(.bold))
                .foregroundStyle(stepIconColor)
                .frame(width: columnWidth, height: 64)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }

    private func shiftDay(_ delta: Int) {
        withAnimation(.smooth(duration: 0.25)) {
            setDay(cal.date(byAdding: .day, value: delta, to: current) ?? current)
        }
    }

    private var divider: some View {
        Rectangle().fill(Theme.hairline).frame(width: columnWidth - 20, height: 1)
    }

    // MARK: Uhrzeit (Räder + AM/PM)

    private var hour: Int { cal.component(.hour, from: current) }

    private var timeContent: some View {
        VStack(spacing: wheelToAmPmGap) {
            Spacer(minLength: 0) // Überschüssige Höhe oben; Rad + AM/PM sitzen unten
            DatePicker("Uhrzeit", selection: Binding(get: { current }, set: { date = $0; hasTime = true }),
                       displayedComponents: [.hourAndMinute])
                .datePickerStyle(.wheel)
                .labelsHidden()
                .environment(\.locale, Locale(identifier: "de_DE")) // 24-Stunden-Anzeige
                .frame(width: wideW - 24).frame(height: wheelHeight).clipped()
            // AM/PM als ein gemeinsamer Segment-Container (passt zu den Karten mit Trennlinien)
            HStack(spacing: 0) {
                halfDayButton("AM", active: hour < 12) { setHour(hour % 12) }
                halfDayButton("PM", active: hour >= 12) { setHour(hour % 12 + 12) }
            }
            .padding(3)
            .background(Theme.fillMuted, in: .capsule)
        }
        .frame(width: wideW)
        .padding(.top, 8)
        .padding(.bottom, amPmBottomGap)
    }

    private func halfDayButton(_ title: String, active: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(active ? Theme.onFillAccent : Theme.onFillMuted)
                .frame(width: 76, height: 36)
                .background(active ? Theme.fillAccent : Color.clear, in: .capsule)
        }
        .buttonStyle(.plain)
        .animation(.smooth(duration: 0.25), value: active)
    }

    /// Springt auf die gewünschte Stunde, Minuten bleiben.
    private func setHour(_ h: Int) {
        var c = cal.dateComponents([.year, .month, .day, .minute], from: current)
        c.hour = h
        date = cal.date(from: c)
        hasTime = true
    }

    // MARK: Schnellauswahl

    private struct Quick { let title: String; let day: Date }

    /// Die zwei Optionen aus Heute / Morgen / Nächste Woche, die gerade nicht gewählt sind.
    private var quickOptions: [Quick] {
        let today = cal.startOfDay(for: Date())
        let all = [Quick(title: "Heute", day: today),
                   Quick(title: "Morgen", day: cal.date(byAdding: .day, value: 1, to: today)!),
                   Quick(title: "Nächste Woche", day: nextMonday())]
        let rest = date == nil ? all : all.filter { !cal.isDate($0.day, inSameDayAs: current) }
        return rest.count > 2 ? Array(rest.dropFirst()) : rest
    }

    // MARK: Hilfen

    /// Setzt den Tag, behält die Uhrzeit.
    private func setDay(_ day: Date) {
        let t = cal.dateComponents([.hour, .minute], from: current)
        var c = cal.dateComponents([.year, .month, .day], from: day)
        c.hour = t.hour; c.minute = t.minute
        date = cal.date(from: c)
    }

    private func pick(_ day: Date) { withAnimation(.smooth(duration: 0.3)) { setDay(day) } }

    private func nextMonday() -> Date {
        cal.nextDate(after: Date(), matching: DateComponents(weekday: 2), matchingPolicy: .nextTime)
            .map { cal.startOfDay(for: $0) } ?? Date()
    }
}


/// Fläche der Composer-Karte: neues Layout weiß (`surface`, liegt auf dem Glas-Unterbau), sonst Blur + Glas.
private struct ComposerCardSurface<S: Shape>: ViewModifier {
    let newLayout: Bool
    let shape: S

    func body(content: Content) -> some View {
        if newLayout {
            content.modifier(FrostedSurface(shape: shape))
        } else {
            // Eigener Blur unter dem Glas: Überschriften dahinter werden weichgezeichnet statt verzerrt, der Platzhalter bleibt lesbar.
            content
                .background { shape.fill(.regularMaterial) }
                .glassEffect(.regular, in: shape)
        }
    }
}

/// Milchglas-Fläche (neues Layout, Composer und die beiden Knöpfe daneben): Blur + halbdurchsichtige `surface`-Schicht +
/// heller Lichtrand, wie eine beschlagene Glaskarte. Schrift darauf bleibt `text`/`onSurface` (Fläche ≥ 70 % deckend).
struct FrostedSurface<S: Shape>: ViewModifier {
    let shape: S

    func body(content: Content) -> some View {
        content.background {
            ZStack {
                shape.fill(.ultraThinMaterial)
                shape.fill(Theme.surface.opacity(0.72))
                shape.stroke(Theme.surface, lineWidth: 1)
            }
            .shadow(color: Theme.hairlineSoft, radius: 8, y: 2)
        }
    }
}

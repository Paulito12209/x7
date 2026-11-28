import SwiftUI
import UIKit
import PhotosUI
import AVFoundation
import Speech

/// Ergebnis des erweiterten Composers (Karte): Typ, Titel, Details, Datum, Link, Fotos.
struct ComposerDraft {
    var type: EntryType
    var title: String
    var details: String
    var date: Date?
    var link: String
    var photos: [UIImage]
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

    private enum Field: Hashable { case title, details, link }

    @AppStorage("composerType") private var storedType: String = EntryType.event.rawValue
    @State private var text = ""
    @State private var details = ""
    @State private var link = ""
    @State private var date: Date?
    @State private var photos: [UIImage] = []
    @State private var showDetails = false
    @State private var showLink = false
    @State private var showDate = false
    @State private var dictationBase = ""
    @State private var dictation = Dictation()
    @State private var showCamera = false
    @State private var showBrainstorm = false
    @State private var showGallery = false
    @State private var photoItem: PhotosPickerItem?
    @FocusState private var field: Field?

    init(type: EntryType? = nil,
         onSubmit: @escaping (EntryType, String) -> Void,
         onPhoto: @escaping (UIImage) -> Void = { _ in },
         onSubmitDetailed: ((ComposerDraft) -> Void)? = nil,
         isActive: Binding<Bool> = .constant(false)) {
        self.type = type
        self.onSubmit = onSubmit
        self.onPhoto = onPhoto
        self.onSubmitDetailed = onSubmitDetailed
        self.isActive = isActive
    }

    /// Gespeicherter Typ (Standard: Termin).
    private var entryType: EntryType {
        get { EntryType(rawValue: storedType) ?? .event }
        nonmutating set { storedType = newValue.rawValue }
    }

    private var typeBinding: Binding<EntryType> {
        Binding(get: { entryType }, set: { entryType = $0 })
    }

    private var hasText: Bool { !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
    private var listening: Bool { dictation.isListening }
    /// Karte statt Pille: Tastatur aktiv, Diktat läuft oder ein Dialog (Datum, Kamera, Galerie) ist offen.
    private var expanded: Bool { field != nil || listening || showDate || showCamera || showGallery }
    private var shape: RoundedRectangle { RoundedRectangle(cornerRadius: 28, style: .continuous) }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            // Eingabezeile. Das Titel-Textfeld bleibt an derselben Stelle, damit der Fokus beim Umschalten erhalten bleibt.
            HStack(alignment: .center, spacing: 8) {
                if !expanded { cameraButton }

                TextField(listening ? "hört zu …" : entryType.placeholder, text: $text, axis: .vertical)
                    .lineLimit(1...6)
                    .textFieldStyle(.plain)
                    .font(.body)
                    .foregroundStyle(Theme.text)
                    .tint(Theme.blue)
                    .autocorrectionDisabled() // blendet die Vorschlagsleiste über der Tastatur aus
                    .focused($field, equals: .title)
                    .submitLabel(.send)
                    .onSubmit(submit)
                    .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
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

                if !expanded { trailingButton }
            }

            if expanded {
                if showDetails || !details.isEmpty {
                    TextField("Details …", text: $details, axis: .vertical)
                        .lineLimit(1...8)
                        .textFieldStyle(.plain)
                        .font(.subheadline)
                        .foregroundStyle(Theme.textMuted)
                        .tint(Theme.blue)
                        .autocorrectionDisabled()
                        .focused($field, equals: .details)
                        .padding(.horizontal, 6)
                }
                if showLink || !link.isEmpty {
                    TextField("https://…", text: $link)
                        .textFieldStyle(.plain)
                        .font(.subheadline)
                        .foregroundStyle(Theme.textMuted)
                        .tint(Theme.blue)
                        .keyboardType(.URL)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .focused($field, equals: .link)
                        .padding(.horizontal, 6)
                }
                toolRow
            }
        }
        .padding(expanded ? 14 : 6)
        .frame(minHeight: expanded ? 0 : 64) // Ruhehöhe: 56 + 8 pt
        .background { RainbowShimmer(intense: listening).clipShape(shape) }
        .glassEffect(.regular, in: shape)
        .animation(.smooth(duration: 0.3), value: expanded)
        .animation(.snappy, value: listening)
        .animation(.snappy, value: hasText)
        .animation(.snappy, value: showDetails)
        .animation(.snappy, value: showLink)
        .photosPicker(isPresented: $showGallery, selection: $photoItem, matching: .images)
        .onChange(of: photoItem) { _, item in loadPhoto(item) }
        .onChange(of: field) { _, new in if new != nil { Self.hideSuggestionBar() } }
        .onChange(of: expanded) { _, new in
            if new { activate() } else { setActive(false) }
        }
        .onChange(of: isActive.wrappedValue) { _, new in if !new && expanded { dismiss() } }
        .fullScreenCover(isPresented: $showBrainstorm) { BrainstormScreen() }
        .fullScreenCover(isPresented: $showCamera) {
            CameraPicker { image in
                showCamera = false
                if let image { addPhoto(image) }
            }
            .ignoresSafeArea()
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
            r.inputAssistantItem.leadingBarButtonGroups = []
            r.inputAssistantItem.trailingBarButtonGroups = []
            r.reloadInputViews()
        }
    }

    private func dismiss() {
        field = nil
        showDate = false
        dictation.stop()
    }

    // MARK: - Werkzeugzeile (Karte)

    private var toolRow: some View {
        HStack(spacing: 0) {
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

    private var dateIcon: some View {
        toolIcon("Datum hinzufügen", icon: "calendar", active: date != nil) {
            if date == nil { date = Date() }
            showDate = true
        }
        .popover(isPresented: $showDate) {
            VStack(spacing: 12) {
                DatePicker("Datum",
                           selection: Binding(get: { date ?? Date() }, set: { date = $0 }),
                           displayedComponents: entryType == .task ? [.date] : [.date, .hourAndMinute])
                    .datePickerStyle(.graphical)
                    .labelsHidden()
                HStack {
                    Button("Entfernen", role: .destructive) {
                        date = nil
                        showDate = false
                    }
                    Spacer()
                    Button("Fertig") { showDate = false }
                        .fontWeight(.semibold)
                }
            }
            .padding()
            .presentationCompactAdaptation(.popover)
        }
    }

    /// Nacktes Icon ohne Hintergrund. Aktiv = weiß, inaktiv = dezent grau.
    private func toolIcon(_ label: String, icon: String, active: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.title3)
                .foregroundStyle(active ? Theme.text : Theme.textMuted.opacity(0.55))
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }

    // MARK: - Teile

    private var cameraButton: some View {
        Button { showCamera = true } label: {
            glyph("camera")
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Foto aufnehmen")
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

    private var trailingButton: some View {
        Button {
            if hasText { submit() } else if listening { toggleDictation() } else { showBrainstorm = true }
        } label: {
            Image(systemName: hasText ? "arrow.up" : "waveform")
                .font(.title3.weight(.semibold))
                .symbolEffect(.variableColor.iterative, options: .repeating, isActive: listening && !hasText)
                .contentTransition(.symbolEffect(.replace))
                .foregroundStyle(hasText ? Theme.onYellow : Theme.text)
                .frame(width: 44, height: 44)
                .glassEffect(hasText ? .regular.tint(Theme.yellow).interactive() : .regular.interactive(),
                             in: .circle)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(hasText ? "Senden" : (listening ? "Diktat stoppen" : "Brainstorm starten"))
    }

    private func glyph(_ symbol: String) -> some View {
        Image(systemName: symbol)
            .font(.title3.weight(.semibold))
            .foregroundStyle(Theme.text)
            .frame(width: 44, height: 44)
            .glassEffect(.regular.interactive(), in: .circle)
    }

    // MARK: - Aktionen

    private func submit() {
        let title = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !title.isEmpty else { return }
        dictation.stop()
        if let onSubmitDetailed {
            onSubmitDetailed(ComposerDraft(
                type: entryType,
                title: title,
                details: details.trimmingCharacters(in: .whitespacesAndNewlines),
                date: date,
                link: link.trimmingCharacters(in: .whitespacesAndNewlines),
                photos: photos))
        } else {
            onSubmit(entryType, title)
        }
        text = ""
        details = ""
        link = ""
        date = nil
        photos = []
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

// MARK: - Regenbogen-Schimmer

/// Weicher, langsam wandernder Regenbogen am unteren Rand der Pille bzw. Karte.
struct RainbowShimmer: View {
    var intense: Bool

    private let palette: [Color] = [
        Color(hex: 0xFF4FA3), // Rosa
        Color(hex: 0x8B5CF6), // Violett
        Color(hex: 0x3B82F6), // Blau
        Color(hex: 0xFF9F1C), // Orange
        Color(hex: 0x22C55E), // Grün
        Color(hex: 0xFF4FA3)
    ]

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

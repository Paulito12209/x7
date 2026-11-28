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
    /// Ausgangsfarbe des Verlaufs im Hintergrund (Farbe des aktuellen Reiters).
    var tint: Color = Color(hex: 0x4B5159)
    /// Datum-Panel offen (Panel selbst zeichnet AppRoot an der Stelle der Tastatur).
    var showDate: Binding<Bool> = .constant(false)
    /// Gewähltes Datum (gehört AppRoot, weil dort auch das Panel liegt).
    var date: Binding<Date?> = .constant(nil)
    /// Zähler von AppRoot: jede Erhöhung = „Tastatur zurückholen“ (Fertig/Entfernen im Datum-Panel).
    var keyboardTick: Int = 0

    private enum Field: Hashable { case title, details, link }

    @AppStorage("composerType") private var storedType: String = EntryType.event.rawValue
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

    init(type: EntryType? = nil,
         onSubmit: @escaping (EntryType, String) -> Void,
         onPhoto: @escaping (UIImage) -> Void = { _ in },
         onSubmitDetailed: ((ComposerDraft) -> Void)? = nil,
         isActive: Binding<Bool> = .constant(false),
         tint: Color = Color(hex: 0x4B5159),
         showDate: Binding<Bool> = .constant(false),
         date: Binding<Date?> = .constant(nil),
         keyboardTick: Int = 0) {
        self.keyboardTick = keyboardTick
        self.type = type
        self.onSubmit = onSubmit
        self.onPhoto = onPhoto
        self.onSubmitDetailed = onSubmitDetailed
        self.isActive = isActive
        self.tint = tint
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

    private var hasText: Bool { !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
    private var listening: Bool { dictation.isListening }
    /// Karte statt Pille: Tastatur aktiv, Diktat läuft oder ein Dialog (Datum, Kamera, Galerie) ist offen.
    private var expanded: Bool { field != nil || listening || showDate.wrappedValue || showCamera || showGallery }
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
        .background { TintGlow(base: tint, active: expanded).clipShape(shape) }
        .glassEffect(.regular, in: shape)
        .animation(.smooth(duration: 0.3), value: expanded)
        .animation(.snappy, value: listening)
        .animation(.snappy, value: hasText)
        .animation(.snappy, value: showDetails)
        .animation(.snappy, value: showLink)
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
        toolIcon("Datum hinzufügen", icon: "calendar", active: date.wrappedValue != nil) {
            if date.wrappedValue == nil { date.wrappedValue = Date() }
            field = nil // Tastatur ausblenden, AppRoot zeigt stattdessen das Datum-Panel
            showDate.wrappedValue = true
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
                date: date.wrappedValue,
                link: link.trimmingCharacters(in: .whitespacesAndNewlines),
                photos: photos))
        } else {
            onSubmit(entryType, title)
        }
        text = ""
        details = ""
        link = ""
        date.wrappedValue = nil
        showDate.wrappedValue = false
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

// MARK: - Farbverlauf im Composer

/// Hintergrund des Composers, abgeleitet von der Reiterfarbe.
/// Ruhezustand: mehrere weiche radiale Verläufe aus Varianten der Grundfarbe, langsam wandernd.
/// Aktiv (Tastatur/Karte): keine Animation; obere Hälfte reines Glas, ab 50 % Verlauf zur Grundfarbe.
struct TintGlow: View {
    var base: Color
    var active: Bool

    /// Stellschrauben
    private let idleOpacity: Double = 0.55     // Stärke des animierten Verlaufs in Ruhe
    private let activeOpacity: Double = 0.75   // Stärke der Farbe am unteren Rand, wenn aktiv
    private let speed: Double = 0.35           // Tempo der Wanderbewegung

    /// Akzentvarianten der Grundfarbe.
    private var palette: [Color] {
        [base.mix(with: .white, by: 0.30),
         base,
         base.mix(with: Color(hex: 0x8B5CF6), by: 0.25),   // Hauch Violett
         base.mix(with: Color(hex: 0x22D3EE), by: 0.20)]   // Hauch Cyan
    }

    var body: some View {
        ZStack {
            if active {
                LinearGradient(stops: [.init(color: base.opacity(0), location: 0),
                                       .init(color: base.opacity(0), location: 0.5),
                                       .init(color: base.opacity(activeOpacity), location: 1)],
                               startPoint: .top, endPoint: .bottom)
                    .transition(.opacity)
            } else {
                TimelineView(.animation) { context in
                    let t = context.date.timeIntervalSinceReferenceDate * speed
                    GeometryReader { geo in
                        let w = geo.size.width, h = geo.size.height
                        ZStack {
                            ForEach(palette.indices, id: \.self) { i in
                                let phase = Double(i) * .pi / 2
                                let x = 0.5 + 0.42 * cos(t + phase)
                                let y = 0.5 + 0.45 * sin(t * 1.3 + phase)
                                RadialGradient(colors: [palette[i], palette[i].opacity(0)],
                                               center: UnitPoint(x: x, y: y),
                                               startRadius: 0, endRadius: max(w, h) * 0.45)
                            }
                        }
                        .frame(width: w, height: h)
                    }
                }
                .blur(radius: 10)
                .opacity(idleOpacity)
                .transition(.opacity)
            }
        }
        .animation(.smooth(duration: 0.3), value: active)
        .animation(.smooth(duration: 0.4), value: base)
        .allowsHitTesting(false)
    }
}

// MARK: - Regenbogen-Schimmer (Brainstorm)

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


// MARK: - Datum-Panel (an der Stelle der Tastatur)

/// Eigener Datum-Picker, der exakt den Platz der Tastatur einnimmt (Höhe kommt von AppRoot).
/// Links Monatsraster, rechts Schnellauswahl, Uhrzeit (nur Termine) sowie „Entfernen“ / „Fertig“.
struct ComposerDatePanel: View {
    @Binding var date: Date?
    var withTime: Bool
    var tint: Color
    var onRemove: () -> Void
    var onDone: () -> Void

    // Stellschrauben
    private let cell: CGFloat = 31          // Größe einer Tageszelle
    private let rowSpacing: CGFloat = 2     // Abstand der Wochenzeilen
    private let corner: CGFloat = 28        // Rundung der oberen Panel-Ecken

    @State private var month: Date = Date()
    private var cal: Calendar {
        var c = Calendar.current
        c.locale = Locale(identifier: "de_DE")
        c.firstWeekday = 2 // Woche beginnt am Montag
        return c
    }
    private var current: Date { date ?? Date() }

    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            monthGrid
            VStack(spacing: 6) {
                chip("Heute") { pick(cal.startOfDay(for: Date())) }
                chip("Morgen") { pick(cal.date(byAdding: .day, value: 1, to: Date())!) }
                chip("Nächste Woche") { pick(nextMonday()) }
                if withTime { timeWheels }
                Spacer(minLength: 0)
                HStack {
                    Button("Entfernen", action: onRemove).foregroundStyle(Theme.red)
                    Spacer(minLength: 4)
                    Button("Fertig", action: onDone).fontWeight(.semibold).foregroundStyle(Theme.blue)
                }
                .font(.subheadline)
                .buttonStyle(.plain)
            }
            .frame(maxWidth: .infinity)
        }
        .padding(.horizontal, 16)
        .padding(.top, 14)
        .padding(.bottom, 28) // Luft über dem Home-Indikator
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background {
            // Dunkle Basis + Reiterfarbe schwach, darüber Glas
            ZStack { Theme.bg.opacity(0.92); tint.opacity(0.10) }
        }
        .clipShape(UnevenRoundedRectangle(topLeadingRadius: corner, topTrailingRadius: corner, style: .continuous))
        .glassEffect(.regular, in: UnevenRoundedRectangle(topLeadingRadius: corner, topTrailingRadius: corner, style: .continuous))
        .onAppear { month = current }
    }

    // MARK: Monatsraster

    private var monthGrid: some View {
        VStack(spacing: 4) {
            HStack {
                Text(month.formatted(.dateTime.month(.wide).year().locale(Locale(identifier: "de_DE"))))
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Theme.text)
                Spacer(minLength: 0)
                navButton("chevron.left", by: -1)
                navButton("chevron.right", by: 1)
            }
            .frame(height: 28)
            HStack(spacing: 0) {
                ForEach(Array(["M", "D", "M", "D", "F", "S", "S"].enumerated()), id: \.offset) { _, d in
                    Text(d).font(.caption2.weight(.medium)).foregroundStyle(Theme.textSoft)
                        .frame(width: cell)
                }
            }
            VStack(spacing: rowSpacing) {
                ForEach(weeks, id: \.self) { week in
                    HStack(spacing: 0) {
                        ForEach(week, id: \.self) { day in dayCell(day) }
                    }
                }
            }
        }
        .frame(width: cell * 7)
    }

    private func navButton(_ icon: String, by delta: Int) -> some View {
        Button {
            withAnimation(.snappy) { month = cal.date(byAdding: .month, value: delta, to: month) ?? month }
        } label: {
            Image(systemName: icon).font(.footnote.weight(.bold)).foregroundStyle(Theme.blue)
                .frame(width: 28, height: 28).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    /// Wochen des angezeigten Monats (immer 6 Zeilen, damit die Höhe beim Blättern gleich bleibt).
    private var weeks: [[Date]] {
        let first = cal.date(from: cal.dateComponents([.year, .month], from: month))!
        let offset = (cal.component(.weekday, from: first) - cal.firstWeekday + 7) % 7
        let start = cal.date(byAdding: .day, value: -offset, to: first)!
        return (0..<6).map { w in (0..<7).map { d in cal.date(byAdding: .day, value: w * 7 + d, to: start)! } }
    }

    private func dayCell(_ day: Date) -> some View {
        let inMonth = cal.isDate(day, equalTo: month, toGranularity: .month)
        let selected = date != nil && cal.isDate(day, inSameDayAs: current)
        let today = cal.isDateInToday(day)
        return Button { pick(day) } label: {
            Text("\(cal.component(.day, from: day))")
                .font(.callout.weight(selected ? .bold : .regular))
                .foregroundStyle(selected ? Color.white : (inMonth ? Theme.text : Theme.textSoft.opacity(0.4)))
                .frame(width: cell, height: cell)
                .background {
                    if selected { Circle().fill(Theme.blue) }
                    else if today { Circle().strokeBorder(Theme.blue.opacity(0.7), lineWidth: 1.5) }
                }
        }
        .buttonStyle(.plain)
    }

    // MARK: Schnellauswahl + Uhrzeit

    private func chip(_ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title).font(.footnote.weight(.semibold)).foregroundStyle(Theme.text)
                .frame(maxWidth: .infinity).frame(height: 30)
                .glassEffect(.regular.interactive(), in: .capsule)
        }
        .buttonStyle(.plain)
    }

    /// Stunden- und Minutenrad nebeneinander (Höhe 84 = drei sichtbare Zeilen).
    private var timeWheels: some View {
        HStack(spacing: 0) {
            wheel(range: 0..<24, component: .hour)
            Text(":").font(.headline).foregroundStyle(Theme.textMuted)
            wheel(range: 0..<60, component: .minute)
        }
        .frame(height: 84)
        .clipped()
    }

    private func wheel(range: Range<Int>, component: Calendar.Component) -> some View {
        Picker("", selection: Binding(
            get: { cal.component(component, from: current) },
            set: { v in
                var c = cal.dateComponents([.year, .month, .day, .hour, .minute], from: current)
                if component == .hour { c.hour = v } else { c.minute = v }
                date = cal.date(from: c)
            })) {
            ForEach(Array(range), id: \.self) { Text(String(format: "%02d", $0)).tag($0) }
        }
        .pickerStyle(.wheel)
        .labelsHidden()
        .frame(width: 52)
    }

    // MARK: Hilfen

    /// Setzt den Tag, behält die Uhrzeit.
    private func pick(_ day: Date) {
        let t = cal.dateComponents([.hour, .minute], from: current)
        var c = cal.dateComponents([.year, .month, .day], from: day)
        c.hour = t.hour; c.minute = t.minute
        date = cal.date(from: c)
        month = day
    }

    private func nextMonday() -> Date {
        cal.nextDate(after: Date(), matching: DateComponents(weekday: 2), matchingPolicy: .nextTime) ?? Date()
    }
}

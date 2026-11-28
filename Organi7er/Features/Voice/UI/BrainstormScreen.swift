import SwiftUI

/// Vollbild-Brainstorm: Orb, Live-Transkript, Verlauf, Beenden.
struct BrainstormScreen: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    @State private var model: BrainstormViewModel
    @State private var showSave = false
    /// Auto-Scroll folgt dem Gespräch; pausiert, sobald der Nutzer selbst nach oben scrollt.
    @State private var autoFollow = true
    @State private var userScrolling = false

    init(transcriber: any Transcriber = SpeechAnalyzerTranscriber(),
         speaker: any Speaker = AVSpeechSpeaker(),
         llm: (any ConversationLLM)? = nil) {
        _model = State(initialValue: BrainstormViewModel(transcriber: transcriber, speaker: speaker, llm: llm))
    }

    private var stateLabel: String {
        switch model.state {
        case .idle: "Bereit"
        case .listening: "Ich höre zu …"
        case .thinking: "Ich überlege …"
        case .speaking: "Spricht …"
        }
    }

    var body: some View {
        ZStack {
            Theme.bg.ignoresSafeArea()
            RainbowShimmer(intense: false)
                .saturation(0.55)
                .opacity(model.state == .listening || model.state == .speaking ? 0.55 : 0.3)
                .animation(.smooth(duration: 0.8), value: model.state)
                .ignoresSafeArea()

            VStack(spacing: 0) {
                VoiceOrb(state: model.state)
                    .padding(.top, 24)
                    .onTapGesture { if model.state == .speaking { model.interrupt() } }
                Text(stateLabel)
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(Theme.textMuted)
                    .contentTransition(.opacity)
                    .padding(.top, 4)

                if let notice = model.notice {
                    Label(notice, systemImage: "exclamationmark.triangle")
                        .font(.footnote)
                        .foregroundStyle(Theme.textMuted)
                        .multilineTextAlignment(.leading)
                        .padding(12)
                        .glassEffect(.regular, in: .rect(cornerRadius: 16))
                        .padding(.horizontal, Theme.margin)
                        .padding(.top, 10)
                }

                transcript

                Button {
                    Task { await endSession() }
                } label: {
                    Label("Beenden", systemImage: "stop.fill")
                        .font(.headline)
                        .foregroundStyle(Theme.text)
                        .padding(.horizontal, 28).frame(height: 52)
                        .glassEffect(.regular.interactive(), in: .capsule)
                }
                .buttonStyle(.plain)
                .padding(.bottom, 18)
            }
        }
        .task { model.start(container: modelContext.container) }
        .sheet(isPresented: $showSave) {
            BrainstormSaveSheet(turns: model.chatTurns) { showSave = false; dismiss() }.appAppearance()
        }
    }

    private var transcript: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 14) {
                    ForEach(model.turns) { turn in
                        bubble(turn.text, user: turn.role == .user).id(turn.id)
                    }
                    if !model.liveText.isEmpty {
                        bubble(model.liveText, user: true, live: true).id("live")
                    }
                    // Unsichtbarer Anker mit Abstand: die letzte Zeile liegt nie direkt am Rand.
                    Color.clear.frame(height: 1)
                        .padding(.bottom, 28)
                        .id("bottom")
                }
                .padding(.horizontal, Theme.margin)
                .padding(.top, 16)
            }
            .defaultScrollAnchor(.bottom)
            .onScrollPhaseChange { _, phase in
                userScrolling = [.tracking, .interacting, .decelerating].contains(phase)
            }
            .onScrollGeometryChange(for: Bool.self) { geo in
                geo.contentOffset.y + geo.containerSize.height >= geo.contentSize.height - 60
            } action: { _, isAtBottom in
                if isAtBottom { autoFollow = true }
                else if userScrolling { autoFollow = false }   // Nutzer liest nach
            }
            .onChange(of: model.turns.count) { old, new in
                // Neue Nutzeräußerung oder neue Antwort: wieder mitscrollen.
                if new > old { autoFollow = true }
                scrollEnd(proxy)
            }
            .onChange(of: model.turns.last?.text) { _, _ in scrollEnd(proxy) }
            .onChange(of: model.liveText) { old, new in
                if old.isEmpty && !new.isEmpty { autoFollow = true }
                scrollEnd(proxy)
            }
            .onChange(of: model.speakingText) { _, _ in scrollEnd(proxy) }
            .mask(LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .black, location: 0.06), // color-check: ok (Maske)
                                         .init(color: .black, location: 1)], startPoint: .top, endPoint: .bottom)) // color-check: ok (Maske)
        }
        .frame(maxHeight: .infinity)
    }

    private func scrollEnd(_ proxy: ScrollViewProxy) {
        guard autoFollow else { return }
        withAnimation(.smooth) { proxy.scrollTo("bottom", anchor: .bottom) }
    }

    private func bubble(_ text: String, user: Bool, live: Bool = false) -> some View {
        HStack {
            if user { Spacer(minLength: 40) }
            Text(text)
                .font(user ? .body : .title3.weight(.medium))
                .foregroundStyle(user ? (live ? Theme.textMuted : Theme.text) : Theme.text)
                .padding(.horizontal, user ? 14 : 0).padding(.vertical, user ? 10 : 0)
                .background { if user { RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Theme.surface.opacity(0.85)) } }
            if !user { Spacer(minLength: 40) }
        }
    }

    private func endSession() async {
        await model.finish()
        if model.hasContent { showSave = true } else { dismiss() }
    }
}

#Preview { BrainstormScreen(transcriber: MockTranscriber(), speaker: MockSpeaker(), llm: MockLLM()) }

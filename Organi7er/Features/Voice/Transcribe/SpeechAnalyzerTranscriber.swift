import AVFoundation
import Speech

/// On-device-Transkription mit `SpeechAnalyzer`/`SpeechTranscriber` (iOS 26).
final class SpeechAnalyzerTranscriber: Transcriber {
    private let core = Core()
    init() {}

    func start(locale: Locale) async throws -> AsyncStream<TranscriptUpdate> {
        try await core.start(locale: locale)
    }
    func stop() async { await core.stop() }

    private actor Core {
        private let capture = AudioCapture()
        private var analyzer: SpeechAnalyzer?
        private var tasks: [Task<Void, Never>] = []
        private var inputBuilder: AsyncStream<AnalyzerInput>.Continuation?

        func start(locale: Locale) async throws -> AsyncStream<TranscriptUpdate> {
            await stop()
            try await AudioSessionController.requestAll()

            // Modell bei Bedarf laden
            let supported = await SpeechTranscriber.supportedLocales
            guard !supported.isEmpty else { throw AudioSessionController.AudioError.noSupportedLocales }
            let lang = locale.language.languageCode?.identifier
            guard let match = supported.first(where: { $0.identifier(.bcp47) == locale.identifier(.bcp47) })
                    ?? supported.first(where: { $0.language.languageCode?.identifier == lang }) else {
                throw AudioSessionController.AudioError.unsupportedLocale
            }
            let transcriber = SpeechTranscriber(locale: match,
                                                transcriptionOptions: [],
                                                reportingOptions: [.volatileResults],
                                                attributeOptions: [])
            if let req = try await AssetInventory.assetInstallationRequest(supporting: [transcriber]) {
                try await req.downloadAndInstall()
            }
            guard let target = await SpeechAnalyzer.bestAvailableAudioFormat(compatibleWith: [transcriber]) else {
                throw AudioSessionController.AudioError.noFormat
            }

            let analyzer = SpeechAnalyzer(modules: [transcriber])
            self.analyzer = analyzer
            let (inputSeq, builder) = AsyncStream<AnalyzerInput>.makeStream()
            inputBuilder = builder
            try await analyzer.start(inputSequence: inputSeq)

            let (out, outCont) = AsyncStream<TranscriptUpdate>.makeStream()

            // Ergebnisse
            let resultsTask = Task.detached {
                do {
                    for try await r in transcriber.results {
                        outCont.yield(TranscriptUpdate(text: String(r.text.characters), isFinal: r.isFinal))
                    }
                } catch {}
                outCont.finish()
            }

            // Audio → Konverter → Analyzer
            let (buffers, srcFormat) = try await capture.start()
            let feedTask = Task.detached {
                let conv = AVAudioConverter(from: srcFormat, to: target)
                for await item in buffers {
                    guard let conv, let converted = Self.convert(item.buffer, with: conv, to: target) else { continue }
                    builder.yield(AnalyzerInput(buffer: converted))
                }
            }
            tasks = [resultsTask, feedTask]
            outCont.onTermination = { _ in }
            return out
        }

        nonisolated static func convert(_ buf: AVAudioPCMBuffer, with conv: AVAudioConverter,
                                        to format: AVAudioFormat) -> AVAudioPCMBuffer? {
            let ratio = format.sampleRate / buf.format.sampleRate
            let cap = AVAudioFrameCount(Double(buf.frameLength) * ratio) + 64
            guard let out = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: cap) else { return nil }
            var consumed = false
            var err: NSError?
            conv.convert(to: out, error: &err) { _, status in
                if consumed { status.pointee = .noDataNow; return nil }
                consumed = true
                status.pointee = .haveData
                return buf
            }
            return err == nil && out.frameLength > 0 ? out : nil
        }

        func stop() async {
            await capture.stop()
            inputBuilder?.finish()
            inputBuilder = nil
            try? await analyzer?.finalizeAndFinishThroughEndOfInput()
            analyzer = nil
            tasks.forEach { $0.cancel() }
            tasks = []
            AudioSessionController.deactivate()
        }
    }
}

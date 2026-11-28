import AVFoundation

/// Transportbox für Puffer über Concurrency-Grenzen (Puffer werden nach dem Tap nicht mehr verändert).
struct SendableBuffer: @unchecked Sendable { let buffer: AVAudioPCMBuffer }

/// Mikrofon-Capture mit AVAudioEngine. Alle Zustände im Actor; der Tap-Callback läuft in einem
/// `nonisolated static`-Helfer, damit er nicht main-isoliert ist (sonst `dispatch_assert_queue`-Crash).
actor AudioCapture {
    private let engine = AVAudioEngine()
    private var running = false

    /// Startet die Engine. `voiceProcessing` aktiviert Echo-Cancel auf dem Input-Node.
    func start(voiceProcessing: Bool = true) throws -> (stream: AsyncStream<SendableBuffer>, format: AVAudioFormat) {
        if running { stop() }
        try AudioSessionController.activate()
        let input = engine.inputNode
        if voiceProcessing { try? input.setVoiceProcessingEnabled(true) }
        let format = input.outputFormat(forBus: 0)
        let (stream, cont) = AsyncStream<SendableBuffer>.makeStream(bufferingPolicy: .unbounded)
        Self.installTap(on: input, format: format, continuation: cont)
        engine.prepare()
        try engine.start()
        running = true
        return (stream, format)
    }

    func stop() {
        guard running else { return }
        engine.inputNode.removeTap(onBus: 0)
        engine.stop()
        running = false
    }

    nonisolated private static func installTap(on node: AVAudioInputNode, format: AVAudioFormat,
                                                continuation: AsyncStream<SendableBuffer>.Continuation) {
        node.installTap(onBus: 0, bufferSize: 4096, format: format) { buffer, _ in
            continuation.yield(SendableBuffer(buffer: buffer))
        }
    }
}

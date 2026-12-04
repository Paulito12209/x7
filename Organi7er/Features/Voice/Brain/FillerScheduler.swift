import Foundation

/// Kontext der letzten Nutzeräußerung – steuert, welche Füllsätze passen.
struct FillerContext: Sendable {
    var language: String = "de"       // "de" | "en"
    var userName: String? = nil
    /// Länge der Äußerung. Zusammenfassungs-Füller erst nach längerer Rede.
    var userWordCount: Int = 0
    var summarizeThresholdWords: Int = 25
}

/// Ein fälliger Füllsatz. Sprechen übernimmt der Koordinator.
struct FillerPick: Sendable, Identifiable {
    let filler: Filler
    let text: String
    var id: String { filler.id }
    var tier: FillerTier { filler.tier }
}

/// Zeitschwellen in Sekunden seit Ende der Nutzeräußerung.
struct FillerTiming: Sendable {
    var ack: TimeInterval = 0.3
    var thinking: TimeInterval = 1.2
    var long: TimeInterval = 4.0
    /// Nach dem ersten „long“-Füller: Abstand für weitere.
    var longRepeat: TimeInterval = 5.0
}

/// Wählt Füllsätze anhand der verstrichenen Wartezeit. Keine Audio-Abhängigkeit:
/// `poll(elapsed:)` ist rein logisch; `stream(...)` bietet eine fertige Timer-Schleife.
actor FillerScheduler {
    private let library: FillerLibrary
    private let timing: FillerTiming
    private var rng = SystemRandomNumberGenerator()
    private var recent: [String] = []          // Verlauf (neueste hinten)
    private let historyLimit: Int

    // Zustand der laufenden Wartephase
    private var firedAck = false
    private var firedThinking = false
    private var lastLongAt: TimeInterval? = nil

    init(library: FillerLibrary, timing: FillerTiming = FillerTiming(), historyLimit: Int = 12) {
        self.library = library
        self.timing = timing
        self.historyLimit = historyLimit
    }

    /// Neue Wartephase (nach jeder Nutzeräußerung).
    func beginWait() {
        firedAck = false
        firedThinking = false
        lastLongAt = nil
    }

    /// Liefert den jetzt fälligen Füllsatz (höchstens einen) oder nil.
    func poll(elapsed: TimeInterval, context: FillerContext) -> FillerPick? {
        if !firedAck, elapsed >= timing.ack {
            firedAck = true
            return pick(.ack, context)
        }
        if !firedThinking, elapsed >= timing.thinking {
            firedThinking = true
            return pick(.thinking, context)
        }
        if elapsed >= timing.long {
            if let last = lastLongAt {
                guard elapsed - last >= timing.longRepeat else { return nil }
            }
            lastLongAt = elapsed
            return pick(.long, context)
        }
        return nil
    }

    /// Timer-Schleife: liefert Füllsätze, bis der Konsument abbricht (Task cancel / Stream beenden),
    /// z. B. sobald die erste LLM-Antwort da ist.
    nonisolated func stream(context: FillerContext, tick: Duration = .milliseconds(100)) -> AsyncStream<FillerPick> {
        AsyncStream { continuation in
            let task = Task {
                await self.beginWait()
                let start = ContinuousClock.now
                while !Task.isCancelled {
                    let d = ContinuousClock.now - start
                    let elapsed = Double(d.components.seconds) + Double(d.components.attoseconds) / 1e18
                    if let p = await self.poll(elapsed: elapsed, context: context) {
                        continuation.yield(p)
                    }
                    try? await Task.sleep(for: tick)
                }
                continuation.finish()
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }

    /// Direkte Auswahl einer Ebene (z. B. Begrüßung, Test).
    func pick(_ tier: FillerTier, _ context: FillerContext) -> FillerPick? {
        var pool = library.fillers(language: context.language, tier: tier)
        if pool.isEmpty { pool = library.fillers(language: "de", tier: tier) }

        // Zusammenfassen nur nach längerer Rede.
        if context.userWordCount < context.summarizeThresholdWords {
            let filtered = pool.filter { !Self.isSummarize($0.category) }
            if !filtered.isEmpty { pool = filtered }
        }
        // Ohne Namen keine Sätze, die den Namen brauchen (sofern Alternativen da sind).
        let hasName = !(context.userName?.trimmingCharacters(in: .whitespaces).isEmpty ?? true)
        if !hasName {
            let filtered = pool.filter { !$0.usesName }
            if !filtered.isEmpty { pool = filtered }
        }
        guard !pool.isEmpty else { return nil }

        // Nie derselbe wie zuletzt; frische (nicht im Verlauf) bevorzugen.
        let last = recent.last
        var candidates = pool.filter { !recent.contains($0.id) }
        if candidates.isEmpty { candidates = pool.filter { $0.id != last } }
        if candidates.isEmpty { candidates = pool }
        guard let chosen = candidates.randomElement(using: &rng) else { return nil }

        recent.append(chosen.id)
        if recent.count > historyLimit { recent.removeFirst(recent.count - historyLimit) }
        return FillerPick(filler: chosen, text: chosen.text(name: context.userName))
    }

    private static func isSummarize(_ category: String) -> Bool {
        category == "zusammenfassen" || category == "summarize"
    }
}

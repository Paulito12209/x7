import SwiftUI
import Observation

/// Zustand der Such-Pille, des Ziehens und des Such-Overlays (Plan: PLAN-SUCHE.md).
/// Wird in `AppRoot` erzeugt und über `.environment` an alle Screens gereicht.
@Observable final class SearchPull {
    enum Phase: Equatable { case closed, expanding, open, collapsing }

    // Stellschrauben
    /// Pull-Weg in pt, bei dem die Pille voll ist. Loslassen darüber öffnet die Suche.
    static let threshold: CGFloat = 200
    /// Dauer, bis die Fläche Vollbild ist (bzw. zurück auf die Pille).
    static let expandDuration: Double = 0.38
    /// Einblenden des Inhalts (0 → 100 %), nachdem die Fläche steht.
    static let contentFadeDuration: Double = 0.22
    /// Ausblenden des Inhalts, bevor die Fläche zurückschrumpft.
    static let collapseFadeDuration: Double = 0.1
    /// Ausblenden der Fläche beim Schließen (läuft parallel zum Schrumpfen).
    static let surfaceFadeDuration: Double = 0.2
    /// Haptik beim Ziehen: so viele Klick-Stufen bis `threshold`, jede etwas fester.
    static let hapticSteps = 8

    private(set) var phase: Phase = .closed
    /// Fläche ist Vollbild (sonst Pillenform).
    private(set) var expanded = false
    /// Inhalt sichtbar (Deckkraft 0 oder 1, nie die Schriftgröße).
    private(set) var contentVisible = false
    /// Fläche des Overlays sichtbar. Beim Schließen blendet sie aus, während sie schrumpft,
    /// damit nie ein dunkler Kasten zur Pille zusammenläuft.
    private(set) var surfaceVisible = false
    /// Schrift und Silber der Pille sichtbar (Kreuzblende mit der Overlay-Fläche).
    private(set) var pillLabelVisible = true
    /// Deckkraft der Pillenfarbe (Silber bzw. Pillenfläche) auf der Overlay-Fläche. Nur am Anfang des
    /// Öffnens, damit die Fläche nahtlos aus der Pille kommt; danach immer Hintergrund (kein grauer Kasten).
    private(set) var tint: Double = 0
    /// Wie weit die Seite gerade über den oberen Rand gezogen ist. Die Kopfzeile verschiebt sich um
    /// genau diesen Wert zurück und bleibt so oben stehen (nur Screens mit Kopf in der ScrollView).
    var headerPin: CGFloat = 0
    /// Neues Layout: Seite ist mehr als 40 pt gescrollt, der feste Kopf zeigt den Seitentitel statt „x7“ + Schalter.
    var headerCollapsed = false
    /// Füllung der Pille beim Ziehen, 0 … 1.
    var progress: CGFloat = 0
    /// Globale Position der Pille (Startrahmen des Morphs).
    var pillFrame: CGRect = .zero
    /// Startfarbe des Morphs: true, wenn über Ziehen geöffnet.
    private(set) var openedByPull = false
    /// Ziehen erlaubt (kein Composer, keine Tastatur, kein Datum-Panel).
    var enabled = true
    /// Oberer Sicherheitsbereich, damit der Inhalt unter der Statusleiste beginnt.
    var safeTop: CGFloat = 47
    /// Bewegung reduzieren: kürzere Überblendung statt Morph.
    var reduceMotion = false

    var isActive: Bool { phase != .closed }

    private var expandTime: Double { reduceMotion ? 0.2 : Self.expandDuration }
    private var expandAnimation: Animation { reduceMotion ? .easeOut(duration: 0.2) : .smooth(duration: Self.expandDuration) }

    @MainActor func open(byPull: Bool) {
        guard phase == .closed else { return }
        openedByPull = byPull
        phase = .expanding
        tint = 1
        // Fläche blendet kurz ein, während die Pillenschrift ausblendet (weicher Übergang statt Umschalten).
        withAnimation(.easeOut(duration: 0.12)) {
            surfaceVisible = true
            pillLabelVisible = false
        }
        withAnimation(expandAnimation) { expanded = true }
        // Pillenfarbe schnell in den Hintergrund übergehen lassen, bevor die Fläche groß ist.
        withAnimation(.easeOut(duration: 0.22)) { tint = 0 }
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(Int(expandTime * 1000)))
            guard phase == .expanding else { return }
            phase = .open
            withAnimation(.easeOut(duration: Self.contentFadeDuration)) { contentVisible = true }
        }
    }

    @MainActor func close() {
        guard phase == .open || phase == .expanding else { return }
        phase = .collapsing
        // Alles gleichzeitig statt nacheinander: Inhalt aus, Fläche schrumpft zur Pille und wird dabei
        // durchsichtig (die Seite scheint sofort durch), Pille blendet leicht verzögert ein.
        withAnimation(.easeOut(duration: Self.collapseFadeDuration)) { contentVisible = false }
        withAnimation(expandAnimation) { expanded = false }
        withAnimation(.easeOut(duration: Self.surfaceFadeDuration)) { surfaceVisible = false }
        withAnimation(.easeOut(duration: 0.3).delay(0.08)) {
            pillLabelVisible = true
            progress = 0
        }
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(Int(expandTime * 1000)))
            guard phase == .collapsing else { return }
            phase = .closed
            openedByPull = false
        }
    }
}

/// Ziehen nach unten auf einer Seite, die oben steht: füllt die Such-Pille von rechts.
/// Nur ein Zug, der oben beginnt, zählt. Schwung (Abprallen nach einem Fling) löst nie etwas aus.
struct PullToSearchModifier: ViewModifier {
    @Environment(SearchPull.self) private var search
    /// true, wenn die Kopfzeile in dieser ScrollView liegt (Übersicht): Sie bleibt beim Ziehen oben stehen,
    /// nur der Inhalt darunter wird heruntergezogen.
    var pinsHeader = false

    private struct Pull: Equatable {
        var overscroll: CGFloat
        var atTop: Bool
    }

    @State private var atTop = true
    @State private var started = false
    @State private var armed = false
    @State private var full = false
    /// Aktuelle Haptik-Stufe (0 … `SearchPull.hapticSteps`).
    @State private var step = 0

    func body(content: Content) -> some View {
        content
            .onScrollGeometryChange(for: Pull.self) { g in
                let y = g.contentOffset.y + g.contentInsets.top
                return Pull(overscroll: max(0, -y), atTop: y <= 1)
            } action: { _, new in
                atTop = new.atTop
                if pinsHeader { search.headerPin = new.overscroll }
            }
            .onScrollGeometryChange(for: Bool.self) { g in
                g.contentOffset.y + g.contentInsets.top > 40
            } action: { _, collapsed in
                if search.headerCollapsed != collapsed { search.headerCollapsed = collapsed }
            }
            // Fingerweg statt Überzug: 200 pt Finger = voll. Gleichzeitig mit dem Scrollen, Zeilen bleiben tippbar.
            .simultaneousGesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { v in
                        if !started {
                            // Erster Moment der Berührung: nur scharf, wenn die Seite schon oben steht.
                            started = true
                            armed = atTop
                        }
                        guard armed, search.enabled, !search.isActive else { return }
                        let d = max(0, v.translation.height)
                        search.progress = min(d / SearchPull.threshold, 1)
                        full = d >= SearchPull.threshold
                        let stepSize = SearchPull.threshold / CGFloat(SearchPull.hapticSteps)
                        step = min(Int(d / stepSize), SearchPull.hapticSteps)
                    }
                    .onEnded { _ in
                        // Finger losgelassen: öffnen, wenn voll gezogen, sonst Füllung zurücklaufen lassen.
                        let shouldOpen = armed && full && search.enabled && !search.isActive
                        started = false
                        armed = false
                        full = false
                        step = 0
                        if shouldOpen {
                            search.open(byPull: true)
                        } else {
                            withAnimation(.spring(duration: 0.35, bounce: 0)) { search.progress = 0 }
                        }
                    }
            )
            // Stufenweises Klackern: jede Stufe etwas fester (harte, kurze Impulse), am Ziel ein kräftiger Schlag.
            .sensoryFeedback(trigger: step) { old, new in
                guard new > old, new > 0 else { return nil }
                if new >= SearchPull.hapticSteps { return .impact(weight: .heavy, intensity: 1) }
                let t = Double(new) / Double(SearchPull.hapticSteps)
                return .impact(flexibility: .rigid, intensity: 0.25 + 0.6 * t)
            }
    }
}

extension View {
    /// Macht eine vertikale Haupt-ScrollView zur Quelle des Such-Ziehens (siehe PLAN-SUCHE.md).
    /// `pinsHeader`: Kopfzeile liegt in dieser ScrollView und soll beim Ziehen oben stehen bleiben.
    func pullToSearch(pinsHeader: Bool = false) -> some View { modifier(PullToSearchModifier(pinsHeader: pinsHeader)) }
}

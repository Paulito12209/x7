# Plan: Suche aus der Pille aufziehen (Pull-to-Search + Morph-Overlay)

Stand: 28.11.2026 – nur Plan, noch nichts umgesetzt.

## Ziel

1. **Tippen auf die Such-Pille** (oben rechts im `ScreenHeader`) → die Pille wächst animiert zur ganzen Seite (Overlay). Erst wenn die Fläche fertig aufgezogen ist, blendet der Inhalt der Suche weich ein (Deckkraft 0 → 100 %).
2. **Ziehen nach unten (Pull)**, wenn die Seite **schon oben steht** → die Pille füllt sich **von rechts nach links silbern**. Wo die Füllung ist, wird die Schrift dunkel („schwarz“). Bei **200 pt** ist sie voll → Loslassen öffnet die Suche mit derselben Animation.
3. Wer mit Schwung nach oben scrollt und oben „abprallt“, löst **nichts** aus. Man muss oben ankommen, loslassen und **neu** ziehen.

## Ist-Zustand (wichtig für die Umsetzung)

- Pille: `Organi7er/Core/ScreenHeader.swift` (Button mit Lupe + „Suchen“, `.glassEffect(.regular.interactive(), in: .capsule)`, Höhe 42).
- Suche: `Organi7er/Features/Search/SearchScreen.swift`, geöffnet als `.sheet(isPresented: $showSearch)` in `Organi7er/App/AppRoot.swift`. Hat eigenen `NavigationStack` + „Fertig“.
- Kopf liegt **außerhalb** der ScrollView in Aufgaben, Notizen, Kontakte, Termine; in der **Übersicht innerhalb** (`hero()` in der ScrollView von `OverviewScreen`).
- Mehrere vertikale ScrollViews je Screen: Notizen (`draftList`, `feed`), Aufgaben (je Filter eine), Kontakte, Termine, Übersicht.

## Architektur

### Neue Dateien

| Datei | Inhalt |
|---|---|
| `Features/Search/SearchPull.swift` | `@Observable final class SearchPull` (gemeinsamer Zustand) + `ViewModifier` `.pullToSearch()` für ScrollViews |
| `Features/Search/SearchOverlay.swift` | Overlay mit Morph-Animation (Pille → Vollbild → Pille) |
| `SearchScreen.swift` umbauen | Inhalt als `SearchContent` (ohne `NavigationStack`/Toolbar), damit er im Overlay läuft |

### Gemeinsamer Zustand

```swift
@Observable final class SearchPull {
    enum Phase { case closed, expanding, open, collapsing }

    // Stellschrauben
    static let threshold: CGFloat = 200      // Pull-Weg bis „voll“
    static let expandDuration = 0.38         // Pille → Vollbild
    static let contentFadeDuration = 0.22    // Inhalt 0 → 100 %
    static let collapseFadeDuration = 0.12   // Inhalt aus, bevor die Fläche schrumpft

    var progress: CGFloat = 0                // 0…1, Füllung der Pille
    var phase: Phase = .closed
    var pillFrame: CGRect = .zero            // globale Position der Pille (für den Morph)
    var openedByPull = false                 // Startfarbe des Morphs: silber (Pull) oder Pillenfläche (Tipp)
    var enabled = true                       // false, solange Composer aktiv / Tastatur offen
    func open(byPull: Bool) { … }
    func close() { … }
}
```

- In `AppRoot` als `@State private var search = SearchPull()` anlegen und per `.environment(search)` nach unten geben.
- `ScreenHeader` liest es über `@Environment(SearchPull.self)` → **keine** Änderung an den Initialisierern nötig. `openSearch`-Closure der Screens kann bleiben, ruft aber `search.open(byPull: false)` auf (bzw. später entfernen).
- `showSearch` und `.sheet(isPresented: $showSearch)` in `AppRoot` entfallen.

## 1. Pull-Erkennung (`.pullToSearch()`)

Auf **jede vertikale Haupt-ScrollView** anwenden (Übersicht, Termine, Aufgaben – alle Filter, Notizen – `draftList` und `feed`, Kontakte). Nur iOS-18+-APIs, die es in iOS 26 gibt:

```swift
.onScrollGeometryChange(for: CGFloat.self) { g in
    // Überzug oben: positiv, wenn über den oberen Rand hinaus gezogen wird
    -(g.contentOffset.y + g.contentInsets.top)
} action: { _, pull in overscroll = max(0, pull) }
.onScrollPhaseChange { old, new, ctx in … }
```

Logik (im Modifier, lokaler `@State`):

1. **Scharf schalten nur beim Start einer Berührung:** Wechsel nach `.interacting` → `armed = istObenAmAnschlag` (Offset ≤ oben + 1 pt). Wer von weiter unten nach oben zieht und im selben Zug weiterzieht, ist **nicht** scharf → Anforderung „oben ankommen, dann nochmal pullen“.
2. **Schwung zählt nie:** In `.decelerating` / `.animating` (Abprallen nach Fling) bleibt `progress = 0`.
3. Während `.interacting` und `armed`: `search.progress = min(overscroll / SearchPull.threshold, 1)`.
4. **Loslassen** (`.interacting` → anderer Zustand):
   - `progress >= 1` → `search.open(byPull: true)`; Pille bleibt voll silbern, bis das Overlay übernimmt.
   - sonst → `withAnimation(.smooth(duration: 0.2)) { search.progress = 0 }`, `armed = false`.
5. Gesperrt, wenn `!search.enabled` oder `search.phase != .closed` (AppRoot setzt `enabled = !(composerActive || keyboardVisible || showDate)`).
6. **Haptik:** `.sensoryFeedback(.impact(weight: .medium), trigger: erreicht)` beim Überschreiten von 1,0; leichtes `.selection` beim Zurückfallen darunter.

**Hinweis 200 pt:** Gemessen wird der **sichtbare Überzug** (Inhalt wird um 200 pt nach unten gezogen). Durch die Gummiband-Dämpfung von iOS ist der Fingerweg länger. Falls es sich zu schwer anfühlt: `threshold` ist die einzige Stellschraube. Vor dem Festlegen am Gerät testen und mit Paul abstimmen.

**Übersicht:** Dort liegt der Kopf in der ScrollView und wandert beim Ziehen mit nach unten – das ist gewollt. `pillFrame` deshalb laufend messen (siehe unten), nicht einmalig.

## 2. Pille mit Silber-Füllung (`ScreenHeader`)

Aufbau der Pille in Ebenen (alle in derselben `Capsule`, Größe unverändert):

1. Unten: bisheriges Glas + Label in `Theme.textMuted` (wie jetzt).
2. Darüber: `Theme.fillSearchPull` (Silber), **maskiert** mit einem Rechteck, das am **rechten** Rand verankert ist und `breite × progress` breit ist.
3. Darüber: dasselbe Label (Lupe + „Suchen“) in `Theme.onFillSearchPull` (Fast-Schwarz), **mit derselben Maske**.

So färbt sich die Schrift exakt dort dunkel, wo das Silber schon ist – Buchstabe für Buchstabe, auch mitten im Wort.

```swift
let fill = Rectangle().frame(width: w * search.progress).frame(maxWidth: .infinity, alignment: .trailing)
Theme.fillSearchPull.mask(fill)
label.foregroundStyle(Theme.onFillSearchPull).mask(fill)
```

- Keine Animation an `progress` während des Ziehens (folgt direkt dem Finger), nur beim Zurücksetzen.
- Breite `w` über `onGeometryChange` an der Pille messen; **gleichzeitig** `search.pillFrame = proxy.frame(in: .global)` setzen (nur in der Pille des **sichtbaren** Screens; es ist immer nur einer sichtbar).
- Solange `search.phase != .closed`: Label der Pille auf Deckkraft 0 (das Overlay liegt darüber, so gibt es nie doppelten Text).
- Tippen: weiter `Button`, Aktion `search.open(byPull: false)`. VoiceOver bleibt beim Tippen; Pull ist nur ein Zusatzweg.

### Neue Theme-Farben (`Core/Theme.swift`)

Nach den Regeln in `CLAUDE.md` (Paar, Hell + Dunkel, Kontrast als Kommentar):

```swift
/// Such-Pille beim Ziehen (Silber, füllt sich von rechts). Schrift darauf: `onFillSearchPull`.
static let fillSearchPull = Color(light: 0xC3C8D0, dark: 0xD9DDE3)   // Vorschlag, am Gerät prüfen
static let onFillSearchPull = Color(light: 0x0B1220, dark: 0x0A0A0B) // Kontrast nachrechnen, Ziel ≥ 4,5 : 1
```

Werte sind ein Vorschlag (Silber muss im Hellmodus auf hellem Glas noch sichtbar sein, daher hell etwas dunkler). Kontrast mit der WCAG-Formel nachrechnen und eintragen; erwartet etwa 11 : 1 (hell) / 14 : 1 (dunkel). **Nicht** `.black` / `.white` verwenden.

## 3. Morph-Overlay (`SearchOverlay`)

In `AppRoot` als **letztes** `.overlay` (über Composer, Navigation, Datum-Panel; unter dem Splash), `ignoresSafeArea()`.

### Ablauf

| Phase | Fläche | Inhalt (Suchfeld, Treffer) | Pille |
|---|---|---|---|
| `closed` | nicht da | nicht da | normal |
| `expanding` | Frame animiert von `pillFrame` (Eckenradius 21 = halbe Höhe) → Vollbild (Eckenradius 0 bzw. Geräteradius); Farbe von Start → `Theme.bg` | **Deckkraft 0**, nicht im Layout sichtbar | Label aus |
| `open` | Vollbild `Theme.bg` | Einblenden 0 → 100 % (`contentFadeDuration`), danach Fokus aufs Suchfeld | Label aus |
| `collapsing` | erst Inhalt aus (`collapseFadeDuration`), **dann** Frame zurück auf `pillFrame`, Farbe → Pillenfläche | 0 % | Label wieder ein am Ende |

- **Startfarbe:** `openedByPull` → `Theme.fillSearchPull` (die Pille war ja voll silbern), sonst `Theme.fillPill`. Während `expanding` auf `Theme.bg` überblenden.
- **Animationen nacheinander** mit `withAnimation(_:completionCriteria: .logicallyComplete) { … } completion: { … }` (iOS 17+): Ende von `expanding` → `phase = .open` → Inhalt einblenden. Kein `DispatchQueue.asyncAfter`.
- Kurve: `.smooth(duration: SearchPull.expandDuration)` (kein Überschwingen, damit nichts über den Rand springt).

### Regel gegen „komischen Text beim Aufziehen“ (Kernanforderung)

- Den Inhalt **nie** in die wachsende Form legen oder mitskalieren. Kein `matchedGeometryEffect` auf Text, kein `scaleEffect` auf den Inhalt.
- Der Inhalt wird **von Anfang an in Endgröße** im Vollbild aufgebaut, steht aber auf Deckkraft 0 und `allowsHitTesting(false)`, bis `phase == .open`. Animiert wird **nur die Deckkraft** (0 → 100 %), nicht die Schriftgröße.
- Die Fläche ist ein reines Shape (`RoundedRectangle(cornerRadius:style: .continuous)`) mit animiertem Frame (`.frame` + `.position` aus `pillFrame` bzw. Bildschirmgröße), kein Glas während des Morphs (Glas-Morph auf Vollbild ruckelt und wird im Hellmodus unberechenbar).
- Tastatur erst **nach** dem Aufziehen holen (`@FocusState` beim Wechsel auf `.open`), sonst schiebt sie das Layout mitten in der Animation.

### Inhalt (`SearchContent`)

- Aus `SearchScreen` übernehmen: Suchfeld, Treffer-Logik, `StSection`, `StRow` – unverändert.
- Ohne `NavigationStack`/Toolbar. Oben eine eigene Zeile: Suchfeld (Glas-Kapsel wie jetzt) + Knopf „Fertig“ (`Theme.textAccent`) → `search.close()`.
- Safe Area oben beachten (`safeAreaPadding`), Suchfeld sitzt ungefähr auf Höhe der früheren Pille.
- Schließen zusätzlich per Wisch nach unten am oberen Rand des Overlays (optional, zweiter Schritt).
- Beim Schließen: Tastatur zuerst weg (`focused = false`), dann `collapsing`.
- `SearchScreen` als Sheet-Variante kann gelöscht werden, sobald nichts mehr darauf verweist.

### Bedienungshilfen

- **Bewegung reduzieren** (`@Environment(\.accessibilityReduceMotion)`): kein Frame-Morph, nur Überblenden der ganzen Fläche (0,2 s).
- Overlay bekommt `.accessibilityAddTraits(.isModal)`, Fokus von VoiceOver aufs Suchfeld.

## Sonderfälle

- Composer aktiv, Tastatur oder Datum-Panel offen → kein Pull (`search.enabled = false`).
- Reiterwechsel während `progress > 0` → `progress = 0`.
- Sheets (Kontaktdetail, Einstellungen) offen → deren ScrollViews bekommen **kein** `.pullToSearch()`.
- Kontakte und Notizen haben eine eigene lokale Suchzeile; die bleibt. Pull öffnet die globale Suche.
- Übersicht: `ScrollViewReader`/„nach oben“-Tick bleibt unverändert.
- Fling nach oben endet am Anschlag → keine Füllung (Phase `.decelerating`). Danach neu ziehen → Füllung.

## Umsetzungsschritte (Reihenfolge für Agents)

1. Theme-Tokens `fillSearchPull` / `onFillSearchPull` anlegen, Kontrast rechnen und kommentieren.
2. `SearchPull` anlegen, in `AppRoot` erzeugen, `.environment(...)`, `enabled` an Composer/Tastatur koppeln.
3. `SearchContent` aus `SearchScreen` herauslösen.
4. `SearchOverlay` mit Phasen und Morph bauen, Sheet in `AppRoot` ersetzen. Erst nur per **Tippen** testen.
5. `ScreenHeader`: Silber-Füllung mit Maske, `pillFrame` messen, Label während Overlay ausblenden.
6. `.pullToSearch()` bauen und auf alle Haupt-ScrollViews der fünf Screens setzen.
7. Haptik, Bewegung reduzieren, Feinschliff der Dauern.
8. Prüfen (unten).

Schritte 4 und 5/6 lassen sich getrennt umsetzen und testen; 6 braucht 2 und 5.

## Prüfen

- `xcodegen generate`, bauen, `scripts/check-colors.sh` → „OK“.
- Im Simulator **hell und dunkel** (`xcrun simctl ui <udid> appearance light|dark`), auf jedem Reiter:
  - Tippen auf Pille: Fläche wächst sauber aus der Pille, **kein** Text während des Aufziehens, danach weiches Einblenden, Tastatur kommt erst dann.
  - Schließen: Inhalt blendet aus, Fläche schrumpft genau zurück auf die Pille, Pillentext erscheint wieder.
  - Oben stehen, ziehen: Silber wächst von rechts nach links, Schrift unter dem Silber dunkel; bei 200 pt voll + Haptik; Loslassen öffnet.
  - Unter 200 pt loslassen: Füllung läuft zurück, nichts öffnet.
  - Von unten mit Schwung nach oben flicken: **keine** Füllung, nichts öffnet.
  - Von unten nach oben ziehen und im selben Zug weiter: **keine** Füllung.
  - Composer offen: Pull tut nichts.
- Übersicht extra prüfen (Kopf liegt in der ScrollView und wandert beim Ziehen mit).
- Commit-Nachricht auf Deutsch, `build/` nicht committen.

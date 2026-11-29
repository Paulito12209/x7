# Plan: Übersicht, KW-Leiste, Composer, Unterbau, Navigation

Stand: 29.11.2026 – nur Plan, noch nichts umgesetzt. Reihenfolge von oben nach unten wie auf dem Screenshot.

---

## 1. Kopf: Abstand Kopfzeile → „Übersicht“ +8 pt

- Ist: `ScreenHeader.titleGap = 28` (`Core/ScreenHeader.swift`), gilt für **alle** Screens ohne Eyebrow.
- Neu: `titleGap = 36`.
- Entscheidung: global ändern (Kommentar sagt „global gleich“), damit Kalender/Aufgaben/Notizen/Kontakte nicht anders aussehen.

## 2. Jahr „2026“: visuell 24 pt, oben bündig mit „Übersicht“

- Ist: Titel ist **40 pt** semibold (nicht 30/32). Die Punktmatrix hat feste Maße (`pitch 4.4` → ~29,6 pt hoch) und sitzt mit der **Unterkante auf der Grundlinie** des Titels (`.firstTextBaseline`, Canvas hat keine eigene Grundlinie).
- `DotMatrixText` bekommt einen Größen-Parameter statt fester Maße:
  ```swift
  DotMatrixText(text: "2026", height: 17)   // Höhe der Ziffern in pt
  // pitch = height / (rows - 1 + dotRatio)
  ```
  „Visuell 24 pt“ = Höhe einer Ziffer bei 24 pt Schrift ≈ Versalhöhe 0,7 × 24 ≈ **17 pt** (bisher ~29,6 pt).
- Ausrichtung: Oberkante der Punkte = Oberkante der Großbuchstaben von „Übersicht“. Dazu im `yearMenu` eine Grundlinien-Führung setzen:
  ```swift
  .alignmentGuide(.firstTextBaseline) { _ in capHeight(40, .semibold) }  // UIFont.capHeight ≈ 28,2 pt
  ```
  Damit liegt das Jahr oben bündig mit dem „Ü“-Körper (ohne Umlautpunkte), kleiner und rechts.
- Das `.padding(.vertical, 4)` am Jahr entfällt (verschiebt sonst die Ausrichtung), Tippfläche bleibt über `contentShape` + `frame(minHeight: 44)`.

## 3. Alle Zahlen als Punktmatrix – gleiche optische Größe wie heute

Betrifft in der Übersicht (alle sind heute `design: .monospaced`):

| Stelle | heute | Punktmatrix-Höhe (≈ 0,7 × Größe) |
|---|---|---|
| Große Karte: Tag „29“ | 22 pt semibold | 15,5 pt |
| Große Karte: Zähler 1 / 3 / 0 (`OvBadge`) | 15 pt | 10,5 pt |
| Schmale Karten: Tag „26“ (`OvSmallTileContent`) | 13 pt bold | 9 pt |
| Schmale Karten: Zähler (`OvStackCount`) | 10 pt bold | 7 pt |
| KW-Chip „48“ | 17 pt | 12 pt |
| KW-Leiste „45 … 52“ | 15 pt | 10,5 pt |
| Jahr | – | 17 pt (Punkt 2) |

Umsetzung in `Core/DotMatrixText.swift`:
- `height`-Parameter (siehe oben); Breite ergibt sich daraus. Größen werden **nie** größer als die heutige Schrift.
- Neue Zeichen: `-` (leerer Zähler „–“), `:` (falls Uhrzeiten mitkommen, siehe offene Fragen).
- Kleine Größen (< 10 pt Höhe): Punktanteil `dotRatio` von 0,72 auf ~0,85 und Punkte auf ganze Pixel runden, sonst verschwimmt das 5×7-Raster. Muss im Simulator geprüft werden – bei 7 pt (Zähler der schmalen Karten) ist ein Punkt nur ~0,9 pt groß.
- Barrierefreiheit: `DotMatrixText` ist `accessibilityHidden`. Jede Stelle bekommt ein `accessibilityLabel` mit der Zahl (z. B. „3 Aufgaben“).
- Farbe weiter über `color:` (Theme-Token, wird erst im Canvas aufgelöst – Regel 5 bleibt erfüllt).

## 4. KW-Chip: abgerundet, keine Lücke darunter

- Ist: Leiste 44 pt hoch, Chip 38 pt mittig → 3 pt Luft + `.padding(.bottom, 6)` = **9 pt** (orange markiert).
- Neu: Leiste 38 pt hoch, Chip unten bündig, `padding(.bottom, 0)`. Der Kopf-Container (`OvHeroBackdrop` mit unteren Ecken 36) endet damit genau an der Unterkante des Chips; die breite Unterkante des Trapezes sitzt auf der Container-Kante.
- `OvTrapezoid` bekommt runde Ecken (oben ~10 pt, unten ~6 pt, über `addArc(tangent1End:tangent2End:radius:)`).
- Abstand Kopf-Container → „Im Fokus“: `padding(.top, 34)` → **30** (−4 pt).

## 5. KW-Leiste und Tageskarten: neues Verhalten (größter Punkt)

### Ziel
- Der Chip steht **immer mittig**.
- Tipp auf eine KW → die sieben Karten zeigen **Mo–So dieser Woche**. Der gewählte Tag bleibt die große Karte an **seinem** Platz (KW 48, heute So 29 → große Karte ganz rechts, links davon Mo 23 … Sa 28).
- Wischen über die Karten verschiebt das Fenster **tageweise** frei. Dann kann So an 5. oder 4. Stelle stehen; das Fenster überspannt zwei Wochen → der Chip wird breiter und zeigt **„KW 48 · 49“**, bleibt aber mittig.
- KW-Leiste scrollen: rastet je Woche ein, bei jedem Einrasten **Klick-Haptik + Klick-Ton** wie beim Uhrzeit-Rad. Loslassen auf einer KW = wie Tipp darauf.

### Datenmodell (`OverviewScreen`)
Heute: sieben Tage = `selected −3 … +3`, große Karte immer in der Mitte.
Neu, zwei Zustände:
```swift
@State private var windowStart: Date   // erster der 7 sichtbaren Tage
@State private var selected: Date      // große Karte, liegt immer im Fenster
```
- `ovDays` baut die Tage aus `windowStart + 0…6`.
- KW-Tipp: `windowStart = Montag der KW`; `selected` = gleicher Wochentag in dieser KW (heute in der aktuellen KW).
- Karten-Wischen: `windowStart ± n` Tage (n aus Weg/Schwung, je Tag ein Haptik-Klick). Die große Karte bleibt **derselbe Tag**, solange er im Fenster ist; fällt er heraus, springt die Auswahl auf den Randtag (siehe offene Frage A).
- Tipp auf schmale Karte: nur `selected` ändern, Fenster bleibt.
- Jahr wechseln: `selected` + `windowStart` (Montag) zusammen setzen.

### Karten-Layout (`OvTileStack.tileX`)
- Heute `activeX = (width − big) / 2` (immer Mitte). Neu `activeX = strip × aktiverIndex`; links davon Streifen nach links, rechts nach rechts. Das füllt die Breite genau, egal an welcher Stelle die große Karte steht.
- Ecken der Streifen (`stripOnRight`) funktionieren schon für jede Position.

### KW-Leiste (`OvWeekPicker`)
- Chip **nicht mehr in der scrollenden Zeile**, sondern als festes Overlay in der Mitte. Darunter scrollen nur die Zahlen; die Zahl(en) unter dem Chip werden ausgeblendet. So kann der Chip nie aus der Mitte rutschen.
- Chip-Inhalt: „KW 48“ oder bei Fenster über zwei Wochen „KW 48 · 49“; Breitenänderung animiert (`.animation(.snappy, value: label)`).
- Scrollposition: Fenster in einer Woche → diese Woche mittig. Über zwei Wochen → Position zwischen beiden (beide liegen unter dem breiteren Chip). Dafür feste Breite je Wochen-Eintrag (z. B. 48 pt), dann ist die Position einfach `Index × 48 (+ Anteil)` über `ScrollPosition(x:)`.
- Einrasten: `.scrollTargetBehavior(.viewAligned)`.
- Klicken: Index der Woche in der Mitte aus `onScrollGeometryChange` berechnen; bei jeder Änderung `.sensoryFeedback(.selection, …)` + Ton. Bei `onScrollPhaseChange` → `.idle` die mittige Woche wählen (wie Tipp).
- Ton: `AudioServicesPlaySystemSound(1104)` (Tastatur-Klick, folgt dem Stumm-Schalter). Der Rad-Ton von `UIDatePicker` ist nicht öffentlich; 1104 kommt ihm am nächsten – im Gerät anhören, Alternative 1157.
- Programmatisches Scrollen (nach Tipp oder Karten-Wischen) löst keinen Klick-Ton aus, nur echtes Ziehen.

## 6. Composer: runder, Icons ohne Knopf

- Ist: `RoundedRectangle(cornerRadius: 28)` bei 64 pt Höhe → links/rechts 8 pt gerade Kante (wirkt „eckig“).
- Neu: in Ruhe **Kapsel** (Radius = halbe Höhe), aufgeklappt weiter Karte mit 28 pt. Form-Übergang mit der bestehenden `expanded`-Animation.
- Kamera und Waveform (blau markiert): **nur Icons**, kein Glas-Kreis. `glyph(...)` und `trailingButton` ohne `.glassEffect`, Tippfläche bleibt 44 × 44.
  - Gilt auch für das „+“ in der Werkzeugzeile (nutzt dasselbe `glyph`), damit es einheitlich ist.
  - Ausnahme: Mit Text wird der Knopf zum **Senden** (Pfeil auf voller Reiterfarbe) – der behält die farbige Kreisfläche, sonst ist Senden nicht als Aktion erkennbar.
- Abstand der Icons zum Rand: Composer-Innenabstand 6 → 10 pt, damit nackte Icons nicht am Rand kleben.

## 7. Composer-Schriftfarbe

- Platzhalter „Neuer Termin …“ ist heute `textSoft` (dunkel #8399BE, bläulich, wirkt blass). Vorschlag: `textMuted` (dunkel #B3C2DB / hell #3B475A, ≥ 8 : 1) – neutraler und klar lesbar, Eingabetext bleibt `text`.
- Icons im Composer: `textMuted` statt `text`, damit sie hinter dem Platzhalter zurücktreten; aktiv (Diktat läuft) `text`.

## 8. Unterbau-Verlauf (rot/grün markiert)

Befund aus dem Code (`ComposerFade` in `App/AppRoot.swift`):
- Die **Farbe** beginnt tatsächlich schon in der Composer-Mitte (Offset `h / 2`). Aber sie steigt über ~110 pt von 0 auf 50 % → an der Composer-Unterkante sind es erst ~14 %, darum sieht man sie kaum.
- Die sichtbare **Kante** an der Unterkante kommt vom **Blur**: der läuft 0 % (oben) → 50 % (Mitte) → 95 % (Unterkante) und bleibt dann **schlagartig** flach. Dieser Knick ist der Übergang an der grünen Linie. Du liegst also richtig, dass da etwas „unten anfängt“ – nur ist es der Blur, nicht die Farbe.

Neu:
- Blur ohne Knick: ein einziger Verlauf von Composer-Oberkante bis Geräterand, weich (Ease-Kurve mit 5–6 Stopps), 0 % → 95 %.
- Farbe: ab Composer-Mitte **0 % → 40 %** (heute 50 %) am Geräterand, ebenfalls mit Ease-Kurve statt linear, damit sie direkt ab der Mitte sichtbar wird.
- Veralteten Kommentar („60 %“) korrigieren.

## 9. Navigation: Icon Übersicht

- Ist: `house` / `house.fill` (`App/AppTab.swift`).
- Neu: `square.grid.2x2` / `square.grid.2x2.fill` – das Vier-Kacheln-Icon wie in Paralist.

## 10. Weitere Verbesserungen (Vorschläge, einzeln abhakbar)

1. **„Im Fokus“-Karten** werden vom Composer angeschnitten: unterer Inhaltsabstand der Übersicht (`padding(.bottom, 120)`) prüfen, damit „Übersicht anpassen“ ganz über dem Composer liegt.
2. **KW-Leiste:** nicht gewählte Wochen `textSoft` → in Punktmatrix eher `textMuted`, sonst werden die feinen Punkte zu blass.
3. **Große Karte:** Abstand Zähler-Zeile → „Als Nächstes“ 12 → 16 pt, wirkt luftiger; „Heute“ mit 4 pt Abstand unter „So 29“.
4. **Überschriften-Raster:** „Im Fokus“, „Zuletzt“, „Kontakte“ (22 pt) bleiben, Abstand Überschrift → Inhalt 14 → 12 pt.
5. **Haptik vereinheitlichen:** Karten-Wischen, KW-Einrasten und Reiterwechsel nutzen dasselbe `.selection`-Feedback.

## Dateien

| Datei | Änderung |
|---|---|
| `Core/ScreenHeader.swift` | `titleGap` 36 |
| `Core/DotMatrixText.swift` | `height`-Parameter, Zeichen `-` `:`, kleine Größen |
| `Features/Overview/OverviewScreen.swift` | Jahr, Zahlen, `windowStart`, Karten-Layout, KW-Leiste neu, Abstände |
| `Features/Composer/ComposerBar.swift` | Kapsel, Icons ohne Glas, Farben, Innenabstand |
| `App/AppRoot.swift` | `ComposerFade`: Blur ohne Knick, Farbe 40 % |
| `App/AppTab.swift` | Icon Übersicht |

## Prüfen

- `scripts/check-colors.sh` → „OK“.
- Simulator hell **und** dunkel: Jahr bündig, Punktzahlen gleich groß wie vorher (Screenshot vorher/nachher übereinanderlegen), Chip ohne Lücke, Composer-Form, Verlauf ohne Kante.
- KW-Tipp: KW 48 → So 29 ganz rechts, Mo 23 ganz links. Karten nach links wischen → „KW 48 · 49“, Chip mittig. KW-Leiste ziehen → Klick je Woche, Einrasten, Karten folgen.
- Gerät: Klick-Ton (1104 vs. 1157), Stumm-Schalter.

## Offene Fragen

- **A. Wischen über die Karten:** Bleibt die große Karte beim Wischen **derselbe Tag** (wandert mit, bis er aus dem Fenster fällt) – mein Vorschlag – oder bleibt sie an **ihrem Platz** und der Tag darunter wechselt?
- **B. Uhrzeiten** („08:30“ unter „Als Nächstes“) auch als Punktmatrix, oder nur reine Zahlen (Tag, Zähler, KW, Jahr)?
- **C. „Alle Zahlen“** nur in der Übersicht, oder auch in Kalender/Aufgaben/Notizen?

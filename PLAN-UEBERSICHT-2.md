# Plan: Korrekturen Runde 2 (KW-Leiste, Composer-Farben, Reiter-Icon)

Stand: 29.11.2026 – nur Plan, noch nichts umgesetzt. Baut auf `PLAN-UEBERSICHT.md` auf.

---

## 1. KW-Leiste: alle Wochen sichtbar und antippbar, Abstand zum Chip enger

### Was falsch ist (Ursache im Code)
`OvWeekPicker` (`Features/Overview/OverviewScreen.swift`) ist eine ScrollView mit **festen 52-pt-Feldern** pro Woche.
Der Chip liegt als **eigene Ebene** darüber, und seine Breite hängt nur vom Text ab („KW 48 · 49“ ≈ 103 pt).
Die Wochen im Chip werden in der Leiste nur unsichtbar geschaltet, ihre Felder bleiben aber.

Daraus folgen zwei Fehler:
- Der breite Chip deckt das Feld daneben zu. Im Screenshot liegt **47** unter dem Chip. Man sieht sie nicht und kann sie nicht antippen.
- Rechts bleibt ein leeres Feld, darum ist die Lücke Chip → **50** viel zu groß. Die Leiste ist links und rechts ungleich.

Das lässt sich mit festen Feldern nicht sauber lösen, weil der Chip je nach Inhalt (eine oder zwei Wochen) verschieden breit ist.

### Neuer Aufbau: Leiste richtet sich nach dem Chip
Statt ScrollView ein eigenes Layout:

```
   45      46     47 ‹g› [ KW 48 · 49 ] ‹g› 50     51      52
   |-- G --|-- G --|                         |-- G --|-- G --|
```

- Der **Chip steht fest in der Mitte**, seine Breite wird gemessen (`onGeometryChange`).
- Links vom Chip: die Woche davor sitzt mit ihrer rechten Kante **g** pt neben der Chip-Kante, alle weiteren im normalen Takt weiter links.
  Rechts genauso, gespiegelt. Damit ist es **immer symmetrisch**, egal ob der Chip eine oder zwei Wochen zeigt.
- **G** = normaler Abstand zwischen zwei Zahlen (deine blaue Linie, heute ≈ 35 pt).
  **g** = Abstand Chip-Kante → nächste Zahl = **¾ × G ≈ 26 pt**.
  Beides als Stellschrauben oben in der Struktur, falls du später lieber die Hälfte willst (≈ 18 pt).
- **Jede sichtbare Zahl ist ein Knopf** mit 44 × 44 pt Tippfläche. Tipp = Woche wählen, wie bisher.
- Die Wochen im Chip werden aus der Leiste **herausgenommen** statt nur unsichtbar gemacht, dadurch entsteht keine Lücke mehr.

### Ziehen (statt ScrollView)
- `DragGesture` auf der Leiste verschiebt alle Zahlen um den Fingerweg, der Chip bleibt stehen.
- Sobald eine Zahl über die Chip-Mitte wandert, wird sie zur **Woche im Chip**: Chip zeigt nur diese eine Woche („KW 47“), Breite animiert weich mit. Dabei jedes Mal **Haptik + Klick-Ton** (wie jetzt).
- **Loslassen:** rastet auf die Woche in der Mitte ein (Feder-Animation) und wählt sie. Die Karten springen auf Mo–So dieser Woche.
- **Schwung:** Aus `predictedEndTranslation` die Zahl der Wochen berechnen (max. ~8). Die Leiste läuft Woche für Woche nach, mit Klick bei jeder Woche, wie ein Uhrzeit-Rad.
- Der Rand-Verlauf (32 pt links und rechts) bleibt.

### Was gleich bleibt
- Zwei Wochen im Chip, wenn die Karten über zwei Wochen gehen („KW 48 · 49“), dann **47** links und **50** rechts mit Abstand g.
- Chip-Form (abgerundetes Trapez), unten bündig am Kopf-Container.

## 2. Composer: Icons weiß, Platzhalter dezenter

- **Kamera, „+“ und Waveform:** `Theme.text`, also weiß im Dunkelmodus und fast schwarz im Hellmodus. Nie hart Weiß (Regel 1); im Hellmodus wäre Weiß auf hellem Glas unlesbar.
- **Platzhalter „Neuer Termin …“:** dezenter als die Icons, damit klar ist, dass es nur ein Hinweis ist.
  Vorschlag: neuer **neutraler** Token `textPlaceholder` in `Theme.swift`.
  - Grund: Alle bisherigen Schrift-Tokens sind bläulich (`textSoft` #8399BE). Genau das wirkte vorher blass und „farbig“. Ein neutrales Grau liest sich eher als Platzhalter.
  - Werte (Entwurf, Kontrast beim Umsetzen nachrechnen und als Kommentar dazuschreiben, Ziel ≥ 4,5 : 1 auf Glas über `bg`):
    dunkel ≈ #8E939B, hell ≈ #6B7079.
  - Schriftgröße bleibt `.body`, Gewicht regular. Die Icons sind semibold, das schafft zusätzlich Abstufung.
- **Eingabetext:** bleibt `Theme.text`. Damit wird geschriebener Text klar heller als der Platzhalter.
- **Diktat läuft („hört zu …“):** Platzhalter in `textAccent` statt grau, damit man den Zustand sieht.

## 3. Reiter-Icon Übersicht

Im Simulator geprüft: Es verhält sich schon so wie gewünscht.
- Aktiv: `square.grid.2x2.fill` (vier volle Quadrate).
- Inaktiv (z. B. auf Kalender): `square.grid.2x2` (vier abgerundete Umrisse).

Im Screenshot ist die Übersicht aktiv, darum sieht man nur die gefüllte Variante. **Keine Änderung nötig.**
Nebenbefund: Das Kalender-Icon (`calendar`) sieht aktiv und inaktiv fast gleich aus, weil SF Symbols dafür keine Umriss-Variante hat. Unterschied heute nur über Farbe und Gewicht. Falls gewünscht, eigener Punkt.

## Dateien

| Datei | Änderung |
|---|---|
| `Features/Overview/OverviewScreen.swift` | `OvWeekPicker` neu: eigenes Layout um den Chip, Drag mit Einrasten und Schwung, Stellschrauben G und g |
| `Features/Composer/ComposerBar.swift` | Icons `text`, Platzhalter `textPlaceholder`, Diktat `textAccent` |
| `Core/Theme.swift` | neuer Token `textPlaceholder` (hell/dunkel, Kontrast-Kommentar) |

## Prüfen

- `scripts/check-colors.sh` → „OK“.
- Simulator hell und dunkel:
  - Karten über zwei Wochen wischen → „KW 48 · 49“, **47 links und 50 rechts sichtbar**, gleicher Abstand g zum Chip, beide antippbar.
  - Eine Woche im Chip → 47 und 49 im Abstand g.
  - Leiste ziehen → Chip wechselt Woche für Woche mit Klick, Loslassen rastet ein, Karten folgen.
  - Composer: Icons weiß bzw. dunkel, Platzhalter sichtbar dezenter, aber lesbar.
- Gerät: Klick-Ton und Haptik beim Ziehen und beim Schwung.

## Offene Frage

- Abstand Chip → Zahl: **¾** (≈ 26 pt, mein Standard) oder **½** (≈ 18 pt)? Ist danach nur eine Zahl.

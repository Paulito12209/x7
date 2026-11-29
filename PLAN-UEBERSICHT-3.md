# Plan: Übersicht 3 – Abstände, Einträge öffnen, Zeilenkacheln

Nur Plan, noch nichts umgesetzt. Betroffene Dateien:
`Organi7er/App/BottomNav.swift`, `Organi7er/Features/Overview/OverviewScreen.swift`,
`Organi7er/Features/Calendar/CalendarScreen.swift`, `Organi7er/Features/Tasks/TasksScreen.swift`.

---

## 1. Navigation: je 4 pt mehr Abstand

`BottomNav.swift`, Konstanten:

| Konstante | jetzt | neu | Bedeutung |
|---|---|---|---|
| `bottomGap` | 20 | **24** | Reiter-Icons → Geräterand |
| `composerGap` | 16 | **20** | Unterkante Composer → Reiter-Icons |

`composerBottom` (= bottomGap + iconHeight + composerGap) wächst damit von 80 auf 88 pt.
`AppRoot` rechnet Composer-Position, `ComposerFade` und `safeAreaPadding` schon aus `composerBottom` –
dort keine Änderung nötig, nur prüfen, dass der Unterbau den Composer weiter sauber hinterlegt.
Kommentar „20 pt bis zum Geräterand, 16 pt bis zur Unterkante“ anpassen.

---

## 2. Einträge öffnen (Grundlage für 3–5)

Heute: `OvEntry` kennt nur die `PersistentIdentifier`, die Übersicht kann nichts öffnen
(Kommentar oben in `OverviewScreen` sagt das auch).

- **`OvEntry` bekommt eine Referenz aufs Modell:** `enum OvRef { case event(Event), task(TaskItem), note(Note) }`.
- **Bestehende Bearbeiten-Sheets wiederverwenden** statt neue zu bauen:
  - `CalEventSheet` (CalendarScreen) und `TskSheet` (TasksScreen) von `private` auf `internal`.
  - `NtNoteDetail` ist schon öffentlich.
  - Kalender- und Listennamen (`calendarNames`, `listNames`) als kleine freie Hilfsfunktionen herausziehen,
    damit Übersicht und Reiter dieselbe Liste liefern.
- **In `OverviewScreen`:** `@State openEvent: Event?`, `openTask: TaskItem?`, `openNote: Note?` plus
  `func open(_ ref: OvRef)`, das `openedAt = .now` setzt (wie in Kalender/Aufgaben) und das passende
  `.sheet(item:)` öffnet. Jede Sheet-Wurzel mit `.appAppearance()` (CLAUDE.md, Regel 5).
- Entwürfe (ohne Datum) öffnen wie im jeweiligen Reiter normal, nicht im Planungsmodus.
- Haptik: `.sensoryFeedback(.selection)` beim Öffnen, wie bei den Reitern.

---

## 3. Große Tageskarte: Pfeil oben rechts

Vorbild Android (`Cards.kt`, Hero-Karte): runder Knopf mit `arrow_outward`, 44 dp, Fläche Weiß 14 %,
Rand Weiß 22 %, Icon 18 dp.

iOS-Umsetzung in `OvBigTileContent`:
- Platz: oben rechts, auf Höhe von „So 29“, gegenüber dem Wochentag.
- Symbol `arrow.up.right`, 18 pt, semibold; Kreis 44 pt.
- Farben aus der vorhandenen Tinte der Karte (kein hartes Weiß): Fläche `ink.opacity(0.14)`,
  Rand `ink.opacity(0.22)`, Icon `ink` – `ink` ist schon `Theme.onMedia` (mit Bild) bzw. `Theme.onHeroTile`.
  Damit stimmt der Kontrast in Hell und Dunkel wie beim bestehenden Video-Knopf.
- Öffnet den Eintrag, der unten auf der Karte steht („Als Nächstes · 10:00 – Zahnarzt“):
  `OvDay` bekommt dafür `nextRef: OvRef?` (Termin, Ganztägig/Geburtstag oder offene Aufgabe).
  Bei „Vorbei“ / „Nichts geplant“ kein Pfeil.
- Der vorhandene Video-Knopf (`nextLink`) rückt links neben den Pfeil (8 pt Abstand), gleiche Größe 44 pt.
- Barrierefreiheit: `accessibilityLabel("Eintrag öffnen")`, Wert = Titel des Eintrags.
- Tipp auf die Karte selbst bleibt wie bisher (wählt nur den Tag), geöffnet wird nur über den Pfeil.

---

## 4. „Im Fokus“: Karten antippbar, ohne Liquid Glass

- `OvFocusCard` in einen `Button { open(entry.ref) }` mit `.buttonStyle(.plain)` packen
  (Kontakt-Avatar bleibt reine Deko).
- Karten ohne Bild: `.glassEffect(.regular, …)` entfernen, stattdessen volle Fläche
  `Theme.surface` mit `RoundedRectangle(cornerRadius: 22, style: .continuous)`, Schrift `Theme.text`/`textSoft`
  (Paar `surface`/`onSurface`-Logik, Regel 2/3).
- Karten mit Bild bleiben wie sie sind (Bild + Verlauf + `onMedia`).
- Weitere Gestaltung der Fokus-Karten: folgt laut Paul später, hier nur Glas raus und antippbar.

---

## 5. „Zuletzt“: Zeilenkacheln im iOS-Stil (Vorlage: Fitness-App-Liste)

Jetzt: Android-„segmented list“ (2 pt Lücke, innen 4 / außen 16 Radius, Entwurf als Umriss-Pille, Zeit rechts).

Neu, nach Screenshot:
- **Einzelne, gleich große Kacheln:** jede Zeile eigene Fläche `Theme.surface`,
  `RoundedRectangle(cornerRadius: 22, style: .continuous)` rundum, **8 pt Abstand** zwischen den Kacheln.
- **Feste Höhe 72 pt** für alle Zeilen. Titel und Metazeile je `lineLimit(1)`, abgeschnitten mit „…“ –
  nie zweizeilig wie die „Red Hot Chili Peppers“-Zeile in der Vorlage.
- **Links:** Icon bzw. Kontakt-Avatar in der bisherigen Breite (34 pt), kein Video-Vorschaubild. Text beginnt
  dadurch etwas weiter links als in der Vorlage – gewollt.
- Innenabstand: 16 pt links/rechts, 14 pt zwischen Icon und Text.
- **Titel:** `.body.weight(.medium)`, `Theme.text`.
- **Metazeile** im Vorlagenstil mit „ • “ als Trenner, `.subheadline`, `Theme.textSoft`:
  `Aufgabe • fällig Morgen • Entwurf`, `Termin • Heute, 10:00 • Verschoben`.
  - **Status-Tags wandern als Text in die Metazeile** (keine Pille mehr): Entwurf, Verschoben, Vorläufig,
    Abgesagt, In Arbeit, Geblockt. Dafür `subStatus` von Termin/Aufgabe in `ovEvent`/`ovTask` ins Meta aufnehmen.
  - Die Zeitangabe („vor 5 Min“) rückt ebenfalls ans Ende der Metazeile; rechts steht nichts mehr (wie Vorlage).
- **Kein Chevron** rechts (Vorlage hat keinen).
- Ganze Kachel ist ein `Button { open(entry.ref) }`, `.buttonStyle(.plain)`; Druckzustand über leichtes
  Abdunkeln (`Theme.fillMuted`-Overlay), keine harte Farbe.
- Zeilen mit Kontaktbild: `ContactBackdrop` bleibt, Schrift weiter `onMedia`.

---

## 6. Prüfen

1. `xcodegen generate`, Build für den Simulator.
2. `scripts/check-colors.sh` → „OK“.
3. Im Simulator hell **und** dunkel ansehen (`xcrun simctl ui <udid> appearance light|dark`):
   Abstände unter dem Composer, Pfeil auf Silber-/Graphit-Karte und auf Bildkarte, Fokus-Karten ohne Glas,
   Zuletzt-Kacheln gleich hoch mit langem Titel.
4. Öffnen testen: Termin, Aufgabe, Notiz aus Pfeil, Fokus und Zuletzt; danach steht der Eintrag unter
   „Zuletzt · Geöffnet“ oben.

## Offene Punkte

- Fokus-Karten: weitere Vorgaben von Paul folgen.
- Zeitangabe in „Zuletzt“: ans Ende der Metazeile (Vorschlag) oder ganz weglassen?

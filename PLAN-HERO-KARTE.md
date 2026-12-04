# Plan: „Als Nächstes“ als Liquid-Glass-Karte im Übersicht-Kopf

Ziel: Der nächste Eintrag („Als Nächstes · 18:30 / Yoga / Öffnen“) steht nicht mehr frei auf der Landschaft,
sondern in einer Liquid-Glass-Karte zwischen KW-Pille und Wochentagen. Vorbild ist die „Account Value“-Karte
(Glas außen, mattierte Karte innen, Knopfreihe darunter). Nur das neue Layout (`newLayout`) ist betroffen.

Betroffene Dateien:
- `Organi7er/Features/Overview/OverviewScreen.swift`: `newHeroContent`, `OvHeroNext` wird zu `OvHeroCard`
- `Organi7er/Core/DayNav.swift`: Maße aus `HeroLayout` / `DayEdgePicker` als gemeinsame Konstanten nutzen
- `Organi7er/Core/Theme.swift`: ein neues Token für die innere Karte (Hell- und Dunkelwert)

---

## 1. Lage und Maße

Alle Werte ab Oberkante Safe Area, Beispiel iPhone 17 Pro (393 pt breit).

| Was | Wert | Herkunft |
|---|---|---|
| Unterkante KW-Pille | ≈ 171 | 76 Titel-Abstand + ≈ 43 Titelzeile + 16 + 36 Pille |
| **Abstand KW-Pille → Karte (schwarz)** | **16 pt** | Empfehlung, siehe unten |
| Oberkante Karte | ≈ 187 | |
| Edge-Picker | 145 … 445, Mitte **295** | `DayEdgePicker.top`, `.height = 300` |
| **Höhe Karte** | **2 × (295 − 187) ≈ 216 pt** | Karte ist senkrecht mittig zum Edge-Picker |
| Unterkante Karte | ≈ 403 | |
| Oberkante Wochentage | 421 | 481 − 24 − 36 |
| Rest Karte → Wochentage | ≈ 18 pt | ergibt sich |

**16 pt statt 12 pt:** 16 pt ist schon das Raster im Kopf (Überschrift → KW-Pille 16, Eintrag → Wochentage 16).
Mit 16 bleiben unter der Karte ≈ 18 pt bis zu den Wochentagen, also fast symmetrisch. Mit 12 wären es oben 12
und unten nur ≈ 14, die Karte wirkt eingeklemmt.

**Waagrecht:**
- Edge-Picker in Ruhe 46 pt breit, **Abstand Karte → Edge-Picker (blau) 8 pt** → rechter Rand der Karte 54 pt
  vom Geräterand.
- **Grüne Abstände gleich:** links ebenfalls 54 pt vom Geräterand. Die Karte ist damit auf dem Bildschirm
  mittig, Breite = Bildschirm − 108 (393 → 285 pt, SE 375 → 267 pt, Pro Max 440 → 332 pt).
- Beim Ziehen wird der Edge-Picker 96 pt breit und schiebt sich über die Karte. Die Karte bleibt stehen
  (kein Mitspringen beim Ziehen).

**Umsetzung der Höhe:** nicht mit geschätzten 43 pt Titelhöhe rechnen. Die Unterkante der KW-Pille per
`onGeometryChange` (Koordinatenraum des Kopfes) messen, dann
`cardTop = kwBottom + 16`, `cardHeight = 2 × (pickerMid − cardTop)` mit
`pickerMid = DayEdgePicker.top + DayEdgePicker.height / 2`. Untergrenze 180 pt, damit bei großer Schrift nichts
abschneidet. Den `Spacer` zwischen KW-Pille und Eintrag ersetzt die Karte mit fester Höhe; die Wochentage
bleiben, wo sie sind (Kopfhöhe 481 bleibt).

Hinweis: Der Kopf scrollt, der Edge-Picker liegt fest als Overlay in `AppRoot`. Die Mittigkeit gilt also in
Ruhelage (oben gescrollt), genau wie heute schon bei der Hero-Rundung.

---

## 2. Aufbau der Karte

```
╭──────────────── Liquid Glass, Radius 28 ────────────────╮
│ ╭──────────── innere Karte, Radius 20 ──────────────╮   │  8 pt Innenrand
│ │ Als Nächstes                              18:30   │   │
│ │                                                   │   │
│ │ Yoga                                              │   │
│ ╰───────────────────────────────────────────────────╯   │
│   ( ⋯ )   (  ↗  Öffnen  ─────────────────── )   ( ▶ )   │  44 pt hoch
╰─────────────────────────────────────────────────────────╯
```

**Außen:** `.glassEffect(.regular, in: RoundedRectangle(cornerRadius: 28))`, 8 pt Innenrand.
Kein farbiger Tint, kein Weiß darauf (CLAUDE.md Regel 3).

**Innere Karte (mattiert, „blurred“):** Radius 20 (= 28 − 8, konzentrisch), 16 pt Innenrand, füllt die Höhe
über der Knopfreihe (≈ 216 − 8 − 8 − 44 − 8 = 148 pt). Fläche: neues Token `heroCardFill`
(Hell: fast weiß mit leichter Transparenz, Dunkel: Graphit), Schrift darauf `onHeroCard` / `onHeroCardMuted`.
Kein zweites Glas im Glas (Apple rät davon ab, wirkt matschig). Kontrast im Kommentar nachrechnen
(Text ≥ 4,5 : 1).

Inhalt, nur drei Dinge:
1. oben links „Als Nächstes“ (bzw. „Erster Termin“, „Aufgabe“), 13 pt, gedämpft
2. oben rechts die Uhrzeit „18:30“ als `DotMatrixText` (passt zu KW-Zahlen und Edge-Picker); bei Aufgaben
   ohne Zeit leer
3. unten links der Titel „Yoga“, 28 pt semibold, max. 2 Zeilen, `minimumScaleFactor(0.75)`

Kein Typ-Icon, kein „Active“-Status, keine Zähler (die stehen schon neben „Übersicht“).

**Knopfreihe (ohne Beschriftung unter den Knöpfen):**
- links `⋯` – Kreis 44 pt, `Menu` mit den Aktionen zum angezeigten Eintrag: „Bearbeiten“, bei Aufgaben
  „Erledigt“, „Auf morgen“, „Löschen“ (rot, mit Rückfrage). Nur Aktionen, die es im Detail-Screen schon gibt.
- Mitte – lange Kapsel 44 pt, „↗ Öffnen“, öffnet den Eintrag (`onOpen(ref)`).
  Volle Fläche `.tokenFill(.inverse, in: Capsule())`, gleich wie der gewählte Wochentag.
- rechts – Kreis 44 pt, nur wenn der Termin einen Video-Link hat (`nextLink`): `video.fill`, öffnet den Link.
  Ohne Link wird die Mitte entsprechend länger.
- Kreise: `.tokenFill(.muted, in: Circle())`. Jeder Knopf mit `accessibilityLabel`
  („Mehr Aktionen“, „Öffnen“, „Link öffnen“).

**Leerer Tag:** Karte bleibt gleich groß (kein Springen beim Tageswechsel). Innen „Nichts geplant“ als Titel,
Zeile 1 und Uhrzeit leer; Knopfreihe weg, innere Karte füllt die ganze Höhe.

**Gesten bleiben:** Wischen links/rechts auf der Karte wechselt den Tag (heutige `DragGesture` von
`OvHeroNext` übernehmen), `accessibilityAdjustableAction` ebenso. Inhalt beim Tageswechsel mit
`.contentTransition(.opacity)` / `.id(day.date)` + Überblendung, die Karte selbst bewegt sich nicht.

---

## 3. Schritte

1. `Theme.swift`: `heroCardFill`, `onHeroCard`, `onHeroCardMuted` mit `Color(light:dark:)` + Kontrastkommentar.
2. `DayNav.swift`: `DayEdgePicker.mid` (Mitte) und `DayEdgePicker.restWidth` öffentlich machen,
   `HeroLayout.cardGap = 8` (Karte → Picker) und `HeroLayout.cardTopGap = 16` (KW-Pille → Karte).
3. `OverviewScreen.swift`: `OvHeroNext` durch `OvHeroCard` ersetzen (Aufbau wie oben), KW-Unterkante messen,
   Höhe und Seitenränder wie in Abschnitt 1. Die alte Pillen-Funktion fällt weg.
4. `⋯`-Menü an die bestehenden Aktionen von Termin/Aufgabe/Notiz anbinden.
5. Prüfen: `scripts/check-colors.sh` → „OK“; im Simulator hell und dunkel ansehen
   (`xcrun simctl ui <udid> appearance light|dark`), auf iPhone SE, 17 Pro und Pro Max:
   Karte mittig zum Edge-Picker, 8 pt Abstand rechts, links gleich wie rechts, 16 pt unter der KW-Pille;
   Tag mit Termin + Link, Aufgabe ohne Zeit, leerer Tag.

## Offene Fragen

- Rechter Knopf: nur Video-Link (Vorschlag) oder immer da, z. B. „Erledigt“ bei Aufgaben?
- Uhrzeit oben rechts als Punktmatrix (Vorschlag) oder normale Schrift?

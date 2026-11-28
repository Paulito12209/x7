# Organi7er iOS – Plan

Quelle: `Paulito12209/organi7er-android` (Termine · Aufgaben · Notizen, Deutsch). iOS-Version: gleicher Inhalt, neuer Aufbau.

## Entscheidungen
- **Stack:** SwiftUI, iOS 26+ (Liquid Glass: `glassEffect`, `GlassEffectContainer`), SwiftData, XcodeGen (`project.yml`).
- **Aufbau (Inbox-Screenshot):** große Seitenüberschrift links, oben rechts eine Glas-Pille mit zwei Knöpfen (Neu · „…“-Menü mit Einstellungen). Liste darunter. Dunkles UI.
- **Entfernt aus Screenshot 1:** untere Tab-Leiste, der runde Knopf rechts daneben.
- **Navigation:** *Edge Picker* am rechten Rand (wie Android): schmaler Griff, aufgeklappt 4 Reiter (Übersicht, Termine, Aufgaben, Notizen), jetzt **echtes Liquid Glass**.
- **Composer (Screenshot 2, einstufig):** eine schmale Glas-Pille unten:
  `[+]  [Textfeld „Neuer Termin …“]  [Typ-Pille „Termin ⌄“]  [Waveform]`
  - Kein × und kein Mikrofon-Icon; Waveform-Knopf statt Mikro → startet Diktat, Knopf zeigt „hört zu“-Zustand.
  - Typ-Pille ersetzt „Agent“: Menü Termin / Aufgabe / Notiz, Textfeld-Platzhalter folgt dem Typ.
  - Glas + animierter Regenbogen-Schimmer am unteren Rand (läuft immer leise, stärker beim Zuhören).
- **Inhalt (aus Android):** Übersicht (Heute/Morgen/Woche + Notizen-Feed), Termine (Wochenleiste, Entwürfe/Aktiv/Erledigt), Aufgaben (Gruppen, Unterstatus), Notizen (Suche, Filter, Feed), Einstellungen, Beispieldaten.
- **Farben:** Navy `#061B3A`, Blau `#3B82F6`/`#2563EB`, Gelb `#FFD500` (Schrift darauf Navy). Typfarben: Termin Navy/hell, Aufgabe Blau, Notiz Gelb.
- Offen/Annahme: Schrift Outfit später einbinden (vorerst System). Cut-off-Satz „oben will ich einen Button für …“ → vorerst Neu-Knopf + Menü.

## Arbeitspakete (parallele Agents, je eigene Dateien)
| # | Paket | Dateien |
|---|-------|---------|
| A | Composer (Glas, Regenbogen, Diktat) | Features/Composer/* |
| B | Edge Picker (Liquid Glass) | Features/EdgePicker/* |
| C | Übersicht + Kopfzeile | Features/Overview/* |
| D | Termine + Aufgaben | Features/Calendar/*, Features/Tasks/* |
| E | Notizen + Einstellungen + Beispieldaten | Features/Notes/*, Features/Settings/*, Core/SampleData.swift |

Gerüst (Models, Theme, AppRoot, project.yml) liegt vor den Agents und wird von ihnen nicht verändert.

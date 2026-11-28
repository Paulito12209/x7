# X7 Voice – Plan 2 (Nachbesserungen nach Gerätetest)

Rückmeldung vom iPhone-Test: Brainstorm funktioniert grundsätzlich. Drei Probleme.

## A. Chat im Brainstorm-Screen (Datei: `Features/Voice/UI/BrainstormScreen.swift`, `BrainstormViewModel.swift`)

**A1 Reihenfolge falsch (Ursache gefunden)**
`BrainstormViewModel.currentAssistantID` wird nur in `interrupt()` zurückgesetzt. Nach einer normal beendeten Antwort bleibt sie gesetzt. Die nächste Antwort findet deshalb den *alten* Assistenten-Eintrag (`upsertAssistant`) und überschreibt ihn an seiner alten Position, also über der zweiten Nutzeräußerung statt darunter.
Fix:
- `currentAssistantID = nil` am Anfang von `respond(to:)` und wenn die Antwort fertig oder abgebrochen ist.
- Der Assistent bekommt pro Antwort *eine* stabile ID: `ChatTurn.id` darf sich beim Aktualisieren nicht ändern. Dafür `ChatTurn` mit veränderbarem Text (`var text`) und festem `id` führen (Datei `Core/VoiceProtocols.swift` ist tabu; im ViewModel einen eigenen `DisplayTurn`-Struct verwenden und an `LLM`/Summary `ChatTurn` daraus bauen).
- Reihenfolge-Regel: Nutzer-Eintrag wird immer angehängt, bevor die Antwort startet; Antwort-Eintrag wird nur angehängt, wenn die Antwort wirklich beginnt, danach nur der Text erweitert.

**A2 Kein Auto-Scroll**
`scrollEnd` feuert nur bei `turns.count` und `liveText`. Wächst der Antworttext, ändert sich keines von beiden.
Fix:
- Auf die Gesamtlänge reagieren (`.onChange(of: model.turns.last?.text)`), zusätzlich auf `speakingText`.
- Unten einen unsichtbaren Anker (`Color.clear.frame(height: 1).id("bottom")`) und immer `scrollTo("bottom", anchor: .bottom)`.
- `.defaultScrollAnchor(.bottom)` und `scrollPosition`, damit auch beim ersten Anzeigen unten gestartet wird.
- Wenn der Nutzer selbst nach oben scrollt (zum Nachlesen), Auto-Scroll pausieren und erst bei neuer Nutzeräußerung wieder aktivieren.
- Genug Abstand unten, damit die letzte Zeile nicht hinter dem „Beenden“-Knopf liegt.

Fertig wenn: Zwei Gesprächsrunden zeigen strikt Nutzer, James, Nutzer, James; lange Antworten scrollen mit; Nachlesen durch Hochscrollen bleibt möglich.

## B. Einstellungen aufräumen + Stimmenwahl (Dateien: `Features/Settings/SettingsScreen.swift`, `Features/Voice/Speech/VoiceSettingsSection.swift`, `Features/Voice/UI/VoiceSettingsView.swift`, neue Dateien unter `Features/Voice/Settings/`)

Ziel: möglichst wenige Klicks, kaum Scrollen, nach Themen gruppiert.

**B1 Hauptseite Einstellungen:** Der große Voice-Block (alle Stimmen untereinander) fliegt raus. Stattdessen **eine** Zeile „Stimme & Assistent“ (NavigationLink) mit Untertitel: aktuelle Stimme + Assistentenname, z. B. „Anna · James“. Ein Tipp führt zur Voice-Seite.

**B2 Voice-Seite (`VoiceSettingsScreen`), Reihenfolge von oben:**
1. **Aktuelle Stimme** als Karte: Name, Sprache, weiblich/männlich, Knopf „Vorhören“.
2. **Zwei Segmented-Picker nebeneinander/untereinander:** Sprache `Deutsch | English` und Stimmtyp `Weiblich | Männlich`. Beim Öffnen vorbelegt mit Sprache und Geschlecht der aktuell gewählten Stimme.
3. **Eine flache Liste** nur der Stimmen, die zu beiden Pickern passen (typisch 3–8 Einträge). Tippen = auswählen (Häkchen) und kurz vorhören. Ein Eintrag „Automatisch“ oben.
4. Zeile „Bessere Stimmen laden“ mit Hinweis auf iOS-Einstellungen → Bedienungshilfen → Gesprochene Inhalte → Stimmen (Link `UIApplication.openSettingsURLString` nur, falls sinnvoll).
5. Unten NavigationLink **„Persönlich“** (Unterseite): Dein Name, Name des Assistenten (aktueller Name sichtbar), Füllsätze an/aus. Diese Felder liegen *nicht* mehr auf der Voice-Hauptseite.

**B3 Weitere Gruppierung der Einstellungen:** Prüfen, ob `SettingsScreen` selbst nach Themen gruppiert ist (Allgemein, Erinnerungen, Voice, Konten & Daten). Sinnvolle Abschnittstitel, keine neuen Funktionen.

Fertig wenn: Von der Einstellungsseite zur Stimmauswahl max. 1 Tipp, zur Wahl einer anderen deutschen Frauenstimme max. 2 weitere Tipps; kein langes Scrollen; `@AppStorage`-Schlüssel aus `VoiceSettings` bleiben unverändert, damit der Brainstorm weiter funktioniert.

## Arbeitsaufteilung
| Session | Modell | Dateien |
|---|---|---|
| voice-chat | Haiku 5.5 | A: `BrainstormScreen.swift`, `BrainstormViewModel.swift` |
| voice-settings | Haiku 5.5 | B: `SettingsScreen.swift`, `VoiceSettingsSection.swift`, `VoiceSettingsView.swift`, neue Dateien unter `Voice/Settings/` |

Keine Überschneidung der Dateien, beide in eigenem Worktree. Merge macht der Koordinator.

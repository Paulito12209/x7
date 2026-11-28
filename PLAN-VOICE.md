# X7 Voice-Brainstorm – Plan für den Build-Thread

Ziel: Wie „Clackety Clack“ (The Browser Company, TestFlight): Man **denkt laut nach**, X7 hört zu, transkribiert live sichtbar, **antwortet mit Stimme** und füllt Denkpausen mit Füllsätzen. Am Ende entstehen Notizen/Aufgaben/Termine. Alles möglichst **on-device**.

## 0. Crash-Analyse (erledigt)
- **Ursache:** `EXC_BREAKPOINT` in `dispatch_assert_queue` (Crash-Log vom iPhone). In `Dictation` (ComposerBar.swift) liefen drei Callbacks auf Hintergrund-Threads, waren aber wegen `@MainActor` (Swift 6) als main-isoliert markiert: `SFSpeechRecognizer.requestAuthorization`, `AVAudioApplication.requestRecordPermission` und der `installTap`-Audio-Callback (Audio-Thread). Der `recognitionTask`-Callback hatte dasselbe Problem.
- **Fix (bereits im Code, auf dem iPhone installiert):** Berechtigungen per `nonisolated` + `CheckedContinuation`; Tap und Task-Erzeugung in `nonisolated static`-Helfern. Auf dem Gerät noch nicht von Hand durchgespielt.
- **Regel für den Neubau:** Alles mit Audio-/System-Callbacks in einem eigenen `actor` oder `nonisolated`-Typ kapseln, nur Ergebnisse per `AsyncStream` an die UI geben.
- **Ziel-Version:** **Entscheidung: Mindest-iOS 26** (Stand Nov. 2026 laufen grob 70–80 % der iPhones darauf; iOS 18 bewusst nicht unterstützt). Das passt zum aktuellen `project.yml`, Liquid Glass bleibt ohne Fallbacks.

## 1. Recherche-Stand
**Clackety Clack:** laut einem Digg-Post (nur Zweitquelle) TestFlight-App zum Laut-Denken und Diktieren von Nachrichten/Dokumenten. Die Details (Füllsätze, Begrüßung) kommen aus deiner Beschreibung, nicht aus gesicherten Quellen.

**Spracherkennung (STT)**
| Option | Deutsch | Anmerkung |
|---|---|---|
| Apple `SpeechAnalyzer`/`SpeechTranscriber` (iOS 26) | ja, on-device | Null Download-Aufwand für uns, Stream-API, Standard-Wahl |
| NVIDIA **Parakeet TDT 0.6B v3** via **FluidAudio** (CoreML) | ja (25 EU-Sprachen) | iOS 17+, 16 kHz mono, Modell wird beim ersten Start geladen; **Lizenz widersprüchlich** (Apache 2.0 vs. NVIDIA Open Model/CC-BY 4.0) → vor Release prüfen |
| **WhisperKit** (Argmax) | ja | Bewährt, größer/langsamer als Parakeet |

**Entscheidung (iOS 26):** **Standard ist Apple `SpeechAnalyzer`/`SpeechTranscriber`** (on-device, de-DE, Stream-API, kein Download). Parakeet v3 (FluidAudio) bleibt ein **optionaler Genauigkeits-Download** in den Einstellungen, später ergänzbar. Alles hinter Protokoll `Transcriber`.

**Sprachausgabe (TTS)**
- **Default:** `AVSpeechSynthesizer` mit Enhanced/Premium-Stimmen (Nutzer lädt sie in iOS-Einstellungen → Bedienungshilfen → Gesprochene Inhalte). Standardstimme klingt roboterhaft, daher in der App Hinweis + Stimmenauswahl (de-DE weiblich/männlich, en-US/en-GB weiblich/männlich).
- **Optional (Download):** **Piper** (MIT-Engine; deutsche Stimmen z. B. Thorsten, Kerstin) oder **Kokoro-82M** (Apache 2.0; Englisch gut, deutsche Community-Feintunes wie „Martin“ existieren, teils als CoreML für iOS 18+). Laufzeit z. B. **sherpa-onnx** (Piper/Kokoro auf iOS). **Achtung Lizenzen:** Piper-Stimmen haben je Stimme eigene Lizenz, Quellen widersprechen sich bei Thorsten (CC0 / MIT / nicht-kommerziell). Vor Aufnahme in die App die Modellkarte von `rhasspy/piper-voices` prüfen; nur Stimmen mit klar kommerzieller Freigabe einbauen.
- Stimmenwahl: Einstellungen → „Stimme“ mit Vorhören, Download-Fortschritt, Löschen.

**Sprachmodell (LLM)**
- **Default:** Apple **Foundation Models** (Geräte mit Apple Intelligence). **Geräte ohne Apple Intelligence** bekommen das kleine lokale Modell als Fallback (Download). Kein Download, App-Store-unkritisch, Deutsch unterstützt, Tool-Calling und Guided Generation für „lege Aufgabe an“.
- **Fallback/Wahl für ältere Geräte:** kleines Modell per **MLX Swift** oder **llama.cpp** (GGUF), z. B. Gemma 3 (1B/4B), Qwen3 (1.7B/4B), Llama 3.2 3B. Quantisiert 4-bit. Gemma-Lizenz verlangt Weitergabe der Nutzungsrichtlinien, Llama verlangt Attribution → in „Lizenzen“-Screen aufnehmen.
- **App Store (Guideline 2.5.2):** Verboten ist das Nachladen von *ausführbarem Code*, der Funktionen ändert. Modellgewichte als *Daten* nachzuladen ist gängige Praxis; ein Apple-DTS-Mitarbeiter sah dazu im Forum keinen Konflikt, aber **keine offizielle Freigabe**. → Modelle als Daten laden (kein Code, keine Dylibs), UI-Text nie „installieren“ sagen, sondern „herunterladen“, und vor Einreichung ggf. bei App Review nachfragen. Mikrofon-Zugriff + KI → mehr Prüfung: Datenschutz-Texte und Privacy Manifest sauber halten.
- Hinweis: Das ist Rechercheergebnis aus Foren, nicht der volle Guideline-Text. Vor Release den aktuellen Wortlaut lesen.

## 2. Architektur
```
Mikrofon → AudioCapture (AVAudioEngine, actor)
        → VAD/Endpointing (Silero-VAD oder SpeechAnalyzer-Pausen)
        → Transcriber (Protokoll: SpeechAnalyzer | Parakeet | WhisperKit)  ──▶ Live-Text in der UI
        → ConversationEngine (actor)
            ├─ LLM (Protokoll: FoundationModels | MLX/llama.cpp)
            ├─ Filler-Scheduler
            └─ Tools: createNote / createTask / createEvent (SwiftData)
        → Speaker (Protokoll: AVSpeech | Piper/Kokoro via sherpa-onnx) → Lautsprecher
```
- **Barge-in:** Spricht der Nutzer, während X7 redet → TTS sofort stoppen (Echo-Cancel über `.voiceChat`-Modus bzw. `setVoiceProcessingEnabled(true)`).
- **AudioSession:** `.playAndRecord`, Modus `.voiceChat`, Optionen `.defaultToSpeaker`, `.allowBluetooth`. (Nicht mehr `.record/.measurement`, das verhindert Antworten.)
- **Streaming:** LLM-Tokens satzweise an TTS geben, damit die Stimme beginnt, bevor die Antwort fertig ist.
- **Namen:** Nutzername aus Einstellungen. Ohne Namen Begrüßung „Hi, ich bin James.“ (Assistentenname einstellbar). Persona im System-Prompt: kein „ich bin eine KI“-Gerede, kurze gesprochene Sätze, nachfragen statt Monolog.

## 3. Füllsätze (Gefühl von Flüssigkeit)
- **Ebene 1 – Bestätigung (sofort nach Sprechpause, ~0,3–0,6 s):** „Mhm.“, „Okay.“, „Verstehe.“, „Interessant.“
- **Ebene 2 – Denkzeit (wenn LLM > ~1,2 s braucht):** „Gute Idee, Paul. Ich schau mal …“, „Lass mich kurz überlegen.“, „Moment, ich fasse zusammen, was du gesagt hast …“
- **Ebene 3 – Lange Wartezeit (> ~4 s):** „Das wird etwas kniffliger, als ich dachte.“, „Das dauert noch einen Augenblick.“
- Bestand: **~100 Startsätze + 20–40 Pausenfüller**, DE und EN, nach Stimmung kategorisiert (Zustimmung, Überlegen, Zusammenfassen, Rückfrage), `{name}` als Platzhalter. In JSON, nie zweimal hintereinander denselben Satz, Zufall mit Verlauf.
- **Vorab-Rendern:** Füllsätze pro gewählter Stimme einmalig als Audio cachen → keine Rechenzeit, sofortige Wiedergabe. Das ist der Hauptkniff gegen Latenz.
- Kontextbewusst: Zusammenfassungs-Füller erst nach längerer Nutzerrede, keine Zustimmung zu offensichtlichem Unsinn.

## 4. UI
- Vollbild-„Brainstorm“-Modus aus dem Waveform-Knopf (Composer). Große animierte Wellenform/Orb (Regenbogen-Schimmer wiederverwenden), Zustände: *hört zu / denkt / spricht*.
- **Live-Transkript** sichtbar (Nutzer und X7 als Verlauf), kein Titel-Zwang. Am Ende: „Als Notiz speichern“ mit automatisch erzeugtem Titel und Zusammenfassung, plus erkannte Aufgaben/Termine als Vorschläge.
- Einstellungen: Stimme (Vorhören), Sprache, Assistentenname, Modelle (Download/Löschen mit Größenanzeige, WLAN-only), Transkriptions-Engine, Füllsätze an/aus.

## 5. Arbeitspakete (für parallele Agents)
| # | Paket | Inhalt |
|---|---|---|
| 1 | Audio-Fundament | AudioSession, Capture-Actor, VAD, Barge-in, Berechtigungen (Muster aus Crash-Fix) |
| 2 | Transcriber | Protokoll + `SpeechAnalyzer`, danach Parakeet/FluidAudio |
| 3 | Speaker | Protokoll + AVSpeech (Stimmenliste), danach Piper/Kokoro via sherpa-onnx, Download-Manager |
| 4 | ConversationEngine | Foundation Models, Prompt/Persona, Tools in SwiftData, Streaming → TTS |
| 5 | Filler-System | JSON-Bestand, Scheduler, Audio-Cache |
| 6 | UI | Brainstorm-Screen, Live-Transkript, Einstellungen, Modellverwaltung |
| 7 | Fallback-LLM | MLX Swift / llama.cpp, Gemma/Qwen, Download, Lizenz-Screen |

Reihenfolge: 1 → (2,3,4 parallel) → 5,6 → 7 (optional). Jedes Paket mit eigenen Dateien unter `Organi7er/Features/Voice/…`.

## 6. Offene Punkte
1. ~~Mindest-iOS~~ → **26 entschieden.** Folge: Paket 7 (Fallback-LLM) und Parakeet sind optional/später; Nutzer ohne Apple Intelligence brauchen das Fallback-Modell, sonst bekommen sie keine KI-Antworten (Hinweis in der UI).
2. **Lizenzen** der konkreten Stimmen/Modelle (Parakeet, Piper-Stimmen, Gemma) vor Release klären.
3. **App Review:** Download von Modellgewichten ggf. vorab mit Apple abstimmen.
4. Auf dem Gerät testen: Latenz bis zur ersten Silbe (Ziel < 1 s), Akku, Wärme, Speicher bei 3–4B-Modellen (iPhone SE 3 hat nur 4 GB RAM).

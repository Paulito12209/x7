# X7 (Organi7er) – Hinweise für Agents

iOS 26, SwiftUI, XcodeGen (`project.yml`, Projekt mit `xcodegen generate` erzeugen). Quellcode in `Organi7er/`.

## Farben: Hell- und Dunkelmodus (verbindlich)

Die App hat einen echten Hell- und Dunkelmodus. Alle Farben stehen in `Organi7er/Core/Theme.swift`.

1. **Keine harten Farben in Screens:** kein Hex (`Color(hex:)`), kein `.white`, `.black`, `Color.primary`, `.secondary`.
   Nur `Theme`-Tokens. Ausnahme: `#Preview` und Masken (Zeile mit `// color-check: ok` markieren).
2. **Fläche und Schrift immer paarweise:** Fläche `fillX` → Schrift/Icon darauf `onFillX`
   (z. B. `fillAccent`/`onFillAccent`, `fillNote`/`onFillNote`, `fillMuted`/`onFillMuted`, `surface`/`onSurface`).
   Am einfachsten: `.tokenFill(.accent, in: Capsule())` – setzt beides zusammen.
   Status-Tags: `.tokenTag(Theme.textDanger)`.
3. **Text direkt auf `bg`, `surface`, `fillMuted` oder Liquid Glass:** `text`, `textMuted`, `textSoft`,
   `textAccent`, `textNote`, `textDanger`, `textSuccess`. Nie Weiß auf Glas – Glas wird im Hellmodus hell.
   Farbige Buttons deshalb mit voller Fläche (`tokenFill`), nicht mit `.glassEffect(.regular.tint(...))` + Weiß.
4. **Neue Farbe = Hell- und Dunkelwert** über `Color(light:dark:)` in `Theme.swift`, Kontrast nachrechnen und
   als Kommentar dazuschreiben: Text ≥ 4,5 : 1, reine Icons/große Schrift ≥ 3 : 1.
5. **Live-Umschalten:** Modus wird am Fenster gesetzt (`AppearanceController`, `overrideUserInterfaceStyle`).
   Jede neue `.sheet`/`.fullScreenCover`/`.popover`-Wurzel bekommt trotzdem `.appAppearance()`.
   Keine aufgelösten Farben cachen (`Color.resolve`, `cgColor` in `static let`). Ein `Canvas`, der Theme-Farben
   zeichnet, liest `@Environment(\.colorScheme)`, damit er beim Umschalten neu zeichnet.
6. **Prüfen:** `scripts/check-colors.sh` muss „OK“ melden. UI-Änderungen in beiden Modi im Simulator ansehen
   (`xcrun simctl ui <udid> appearance light|dark`).

## Sonstiges

- Sprache in UI und Commits: Deutsch.
- `build/` nicht committen.

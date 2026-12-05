import SwiftUI
import UIKit

// ═══════════════════════════════════════════════════════════════════════════════
// REGELN FÜR FARBEN (Hell- und Dunkelmodus) – bitte vor jeder UI-Änderung lesen
//
// 1. In Screens keine Hex-Werte, kein `.white`, `.black`, `Color.primary`, `.secondary`.
//    Nur Tokens aus `Theme` verwenden. (Ausnahme: `#Preview`.)
// 2. Fläche + Schrift immer paarweise:
//      Fläche `fillX` / `surface` / `bg`  →  Schrift/Icon darauf `onFillX` / `onSurface` / `text…`.
//    Am einfachsten mit `.tokenFill(.accent, in: Capsule())` (setzt beides zusammen).
//    Nie z. B. `onFillAccent` (Weiß) auf `surface` oder auf Liquid Glass legen –
//    Glas wird im Hellmodus hell. Schrift auf Glas = `text…`-Tokens.
// 3. `text…`-Tokens sind für Schrift direkt auf `bg`, `surface`, `fillMuted` oder Glas.
// 4. Neue Farbe = Hell- UND Dunkelwert über `Color(light:dark:)` + Kontrast nachrechnen:
//    Text ≥ 4,5 : 1, reine Icons / große Schrift ≥ 3 : 1 (WCAG). Wert hier mit Ergebnis kommentieren.
// 5. Keine aufgelösten Farben cachen (`Color.resolve`, `UIColor.cgColor` in `static let`):
//    Tokens bleiben dynamisch, damit der Modus live wechselt.
// 6. Jede neue `.sheet`/`.fullScreenCover`/`.popover`-Wurzel bekommt `.appAppearance()`.
// Prüfen: `scripts/check-colors.sh`
// ═══════════════════════════════════════════════════════════════════════════════

/// Semantische Farben. Kontrastwerte in Klammern: hell / dunkel, gegen die genannte Fläche.
enum Theme {
    // MARK: Hintergründe

    static let bg = Color(light: 0xF5F6F8, dark: 0x0B0B0C)
    /// Karten, Zeilen. Schrift darauf: `onSurface` bzw. `text…`.
    static let surface = Color(light: 0xFFFFFF, dark: 0x141416)

    // MARK: Text direkt auf bg / surface / fillMuted / Glas

    static let text = Color(light: 0x0B1220, dark: 0xF4F7FB)        // 17,3 / 18,3 auf bg
    static let textMuted = Color(light: 0x3B475A, dark: 0xB3C2DB)   // 8,7 / 10,2
    /// Inaktive Reiter-Icons in der Navigationsleiste: Hell heller, Dunkel ~10 % dunkler als `textMuted`.
    /// Reine Icons ≥ 3 : 1: hell 0x68758A auf bg ≈ 4,3 : 1, dunkel 0xA1AFC5 auf bg ≈ 8,5 : 1.
    static let navInactive = Color(light: 0x68758A, dark: 0xA1AFC5)
    static let textSoft = Color(light: 0x5B6878, dark: 0x8399BE)    // 5,3 / 6,4 (auf fillMuted 4,7 / 5,1)
    /// Platzhalter im Composer: neutrales Grau (die anderen Schriftfarben sind bläulich). Auf Composer-Glas über bg (≈ #26272A / ≈ #F2F3F5):
    static let textPlaceholder = Color(light: 0x666B74, dark: 0x9A9FA7) // hell 4,9 : 1; dunkel auf bg 7,4 / Composer 1E2024 6,1 / Sheet-Zelle 2C2C2E 5,2 : 1
    /// Blau als Schrift/Link/Icon (auf Tag-Fläche 15 %: 5,3 / 5,7).
    static let textAccent = Color(light: 0x1D4ED8, dark: 0x60A5FA)  // 6,2 / 7,7
    /// Notiz-Gelb als Schrift (Tag, „Rückgängig“, Jetzt-Zeit). Dunkel = Notiz-Gelb.
    static let textNote = Color(light: 0x7A5F00, dark: 0xB39500)    // 5,6 / 6,8 (Tag: 4,9 / 5,1)
    static let textDanger = Color(light: 0xB91C1C, dark: 0xF87171)  // 6,0 / 7,1 (Tag: 5,0 / 5,4)
    static let textSuccess = Color(light: 0x15803D, dark: 0x22C55E) // 4,6 / 8,6

    // MARK: Icons / Grafik (≥ 3 : 1)

    /// Notiz-Gelb für Punkte, Linien, Flaggen auf hellem Grund.
    static let iconNote = Color(light: 0x9A7B00, dark: 0xB39500)    // 3,7 / 6,8
    /// Termin-Blau (Navy) als Icon.
    static let iconEvent = Color(light: 0x3A5A8F, dark: 0x7C9BD6)   // 6,4 / 7,0

    // MARK: Flächen + zugehörige Schrift (immer paarweise verwenden)

    static let onSurface = text

    /// Silber-Fläche für Composer-Zeile und Diktat-Knopf (auf dem Liquid-Glass-Composer-Bereich, daher selbst kein Glas).
    /// Composer-Zeile einfarbig `fillComposerTop`, Diktat-Knopf Verlauf oben → unten. Schrift darauf `onFillComposer` (= text) bzw. `textPlaceholder`:
    ///   text: hell 17 : 1 / dunkel 16 : 1; textPlaceholder: hell 4,8 : 1 (auf F1F3F6) / dunkel 6,1 : 1 (auf 1E2024).
    static let fillComposerTop = Color(light: 0xFFFFFF, dark: 0x1E2024)
    static let fillComposerBottom = Color(light: 0xF1F3F6, dark: 0x141518)
    static let onFillComposer = text
    /// Punktraster auf der Composer-Fläche (wie die Hero-Landschaft), sehr dezent. Reine Deko.
    static let dotComposer = Color(light: 0x0B1220, dark: 0xFFFFFF, lightAlpha: 0.10, darkAlpha: 0.10)
    /// Wandernder heller Schein im Diktat-Knopf: etwas heller als die Fläche, kein Lichtpunkt. Reine Deko.
    static let glowComposer = Color(light: 0xFFFFFF, dark: 0x4A4E57)

    static let fillMuted = Color(light: 0xE6E9EE, dark: 0x26282D)
    static let onFillMuted = text                                   // 15,4 / 13,7

    /// Pillen-Button ohne Rand: nur dezent heller als `bg` (Dunkel: ≈ +10 % relativ zur Helligkeit, nicht +10 Punkte). Schrift: `onFillPill`.
    static let fillPill = Color(light: 0xFFFFFF, dark: 0x161617)
    static let onFillPill = text                                    // Hell 17,6 / Dunkel ≈ 15,4

    /// Blau gefüllt (Auswahl, Planen, AM/PM aktiv, Fertig-Haken, Aufgaben).
    /// Dunkel 2563EB statt 3B82F6, damit Weiß ≥ 4,5 : 1 erreicht.
    static let fillAccent = Color(light: 0x1D4ED8, dark: 0x2563EB)
    static let onFillAccent = Color.white                           // 6,7 / 5,2

    /// Notiz-Gelb gefüllt. Dunkel 30 % dunkler (0xFFD500 × 0,7).
    static let fillNote = Color(light: 0xFFD500, dark: 0xB39500)
    static let onFillNote = Color(hex: 0x061B3A)                    // 12,1 / 5,9

    /// Termine (Navy-Blau, Reiterfarbe).
    static let fillEvent = Color(hex: 0x3F63A8)
    static let onFillEvent = Color.white                            // 5,9

    /// Notizen-Reiter (Gold). Weiß wäre nur 3,0 : 1, daher Navy.
    static let fillGold = Color(hex: 0xB8901F)
    static let onFillGold = Color(hex: 0x061B3A)                    // 5,8

    /// Übersicht-Reiter (Dunkel-Silber).
    static let fillSilver = Color(hex: 0x4B5159)
    static let onFillSilver = Color.white                           // 8,0

    /// Kontakte-Reiter (Grün). 0x2F8F5B wäre mit Weiß nur 4,0 : 1, daher etwas dunkler.
    static let fillContact = Color(hex: 0x25784C)
    static let onFillContact = Color.white                          // 5,4

    /// Such-Pille beim Ziehen: füllt sich von rechts silbern. Schrift darauf: `onFillSearchPull`.
    /// Hell: Silber 0xC3C8D0 gegen 0x0B1220 ≈ 11,1 : 1. Dunkel: 0xD9DDE3 gegen 0x0A0A0B ≈ 14,5 : 1 (Ziel ≥ 4,5 : 1).
    static let fillSearchPull = Color(light: 0xC3C8D0, dark: 0xD9DDE3)
    static let onFillSearchPull = Color(light: 0x0B1220, dark: 0x0A0A0B)

    /// Umgekehrt zum Modus (Logo-Kachel): hell = dunkle Kachel, dunkel = helle Kachel.
    static let fillInverse = text
    static let onFillInverse = bg                                   // 17,3 / 18,3

    /// Flüssiges Silber für das Diktat-Symbol (Punkte), Verlauf von `silverInkDeep` zu `silverInkLight`.
    /// Auf `surface`: hell 0x4A515C gegen Weiß ≈ 8,1 : 1, 0x8C95A3 ≈ 3,0 : 1 (Glanzlicht, reines Icon ≥ 3 : 1).
    /// Dunkel 0x8E96A3 gegen 0x141416 ≈ 6,2 : 1, 0xE3E7EC ≈ 15,0 : 1.
    static let silverInkDeep = Color(light: 0x4A515C, dark: 0x8E96A3)
    static let silverInkLight = Color(light: 0x8C95A3, dark: 0xE3E7EC)

    /// Tab-Container (Termine, Aufgaben): Silber-Tönung auf klarem Glas. Hell 16 % (10 % heller als die frühere 20 %),
    /// dunkel unverändert 20 %. Darunter Kontrast von `tabInactive`: hell 6,1–5,7 : 1, dunkel 8,4–7,5 : 1.
    static let tabContainerTint = Color(light: 0x4A515C, dark: 0x8E96A3, lightAlpha: 0.16, darkAlpha: 0.2)
    /// Schrift der inaktiven Tabs: hell 10 % heller als `textMuted` (#4F596A), dunkel gleich `textMuted`.
    /// Auf dem Container hell ≥ 5,7 : 1 (Text ≥ 4,5 : 1).
    static let tabInactive = Color(light: 0x4F596A, dark: 0xB3C2DB)

    // MARK: Notizpapier (Detailansicht)

    static let paper = Color(light: 0xFBF8EF, dark: 0x1A1814)
    static let onPaper = Color(light: 0x061B3A, dark: 0xF1EBDD)     // 16,1 / 14,9
    static let onPaperMuted = Color(light: 0x4A5568, dark: 0xB8AE98) // 7,1 / 8,1
    static let paperLine = Color(light: 0xE3DAC2, dark: 0x3A3428)

    // MARK: Übersicht-Kopf (Punktlandschaft + große Tageskarte)

    static let heroTop = Color(light: 0xF3F5F8, dark: 0x000000)
    static let heroMid = Color(light: 0xEBEEF2, dark: 0x09090B)
    static let heroBottom = Color(light: 0xE4E8ED, dark: 0x121316)  // textSoft darauf 4,6 / 6,4
    static let heroDot = Color(light: 0x0B1220, dark: 0xFFFFFF)
    /// Große Tageskarte ohne Bild: hell = Graphit, dunkel = mattes Silber.
    static let heroTileTop = Color(light: 0x2E333B, dark: 0xF7F8F9)
    static let heroTileMid = Color(light: 0x1F2329, dark: 0xE9EBEE)
    static let heroTileBottom = Color(light: 0x16181C, dark: 0xDCDFE3)
    static let heroTileGloss = Color(light: 0xFFFFFF, dark: 0xFFFFFF, lightAlpha: 0.10, darkAlpha: 0.6)
    static let onHeroTile = Color(light: 0xF4F7FB, dark: 0x0A0A0B)  // 15,4 / 14,8 (60 %: 5,6 / 4,8)

    // MARK: Übersicht-Kopf, neues Layout (Hell = helles Silber Richtung `bg`, Dunkel = Schwarz)

    /// Oberste Farbe, liegt auch hinter der Statusleiste. Hell: `C9D0DB` um 10 % aufgehellt.
    static let heroSilverTop = Color(light: 0xCED5DF, dark: 0x000000)
    static let heroSilverMid = Color(light: 0xDDE2EA, dark: 0x09090B)
    static let heroSilverBottom = Color(light: 0xEDF0F4, dark: 0x121316)
    /// Punkte der Landschaft: hell dunkelblau (dort mit 70 % Deckkraft), dunkel weiß.
    static let heroSilverDot = Color(light: 0x0B1220, dark: 0xFFFFFF)
    /// Schrift und Icons auf dem Kopf: hell 12,7 : 1 auf Verlaufsanfang und 16,2 : 1 am Ende, dunkel 19,6 / 17,2.
    static let onHeroSilver = Color(light: 0x0B1220, dark: 0xF4F7FB)
    /// Gedämpfte Schrift auf dem Kopf: hell 6,3 : 1 auf Verlaufsanfang, 8,8 : 1 am Ende; dunkel 7,0 / 9,6 (≥ 4,5).
    static let onHeroSilverMuted = Color(light: 0x3B475A, dark: 0xB3C2DB)

    /// Matte Innenkarte der „Als Nächstes“-Karte im Kopf (liegt auf Liquid Glass). Hell Weiß 72 %, dunkel Graphit 72 %.
    /// Schrift darauf `onHeroCard` / `onHeroCardMuted`, gerechnet im ungünstigsten Fall (Glas ohne Eigenfarbe über dem Kopf):
    /// hell auf ≈ F1F3F6 16,8 : 1 / 8,5 : 1; dunkel auf ≈ 1E2024 15,2 : 1 / 9,1 : 1 (≥ 4,5).
    static let heroCardFill = Color(light: 0xFFFFFF, dark: 0x2A2D33, lightAlpha: 0.72, darkAlpha: 0.72)
    static let onHeroCard = Color(light: 0x0B1220, dark: 0xF4F7FB)
    static let onHeroCardMuted = Color(light: 0x3B475A, dark: 0xB3C2DB)

    // MARK: Neues Layout (Kopf, Seitenmenü, Fokus-Karte)

    /// Heutige Wochenkarte im neuen Layout: in beiden Modi dunkel (Verlauf oben → unten). Schrift darauf: `onFillFocus` / `onFillFocusMuted`.
    static let fillFocusTop = Color(light: 0x2A2F38, dark: 0x353C49)
    static let fillFocusBottom = Color(light: 0x16181D, dark: 0x232830)
    /// Hauptschrift auf der Fokus-Karte: hell 12,4 : 1 (oben) / 16,4 : 1 (unten), dunkel 10,2 : 1 / 12,5 : 1.
    static let onFillFocus = Color(hex: 0xF4F6FA)
    /// Zweitschrift (Wochentag-Zeile, Zähler-Label): hell 6,6 : 1, dunkel ≥ 5,7 : 1 (auf der helleren Oberkante).
    static let onFillFocusMuted = Color(hex: 0xB4BBC8)

    /// Spur des Layout-Schalters im Kopf, ausgeschaltet. Gegen `bg` hell 3,2 : 1 / dunkel 3,4 : 1 (Bedienelement ≥ 3 : 1),
    /// weißer Knopf darauf 3,5 : 1 / 5,8 : 1. Eingeschaltet: `fillAccent`.
    static let fillSwitchOff = Color(light: 0x808A9A, dark: 0x5E6677)

    /// Hintergrund des Seitenmenüs, eine Stufe abgesetzt von `bg`. Auf der Fläche: `text` 15,4 / 16,5, `textMuted` 7,7 / 9,9,
    /// `textSoft` 4,7 / 6,2 (Chevron, Zähler).
    static let drawer = Color(light: 0xE6E9EF, dark: 0x141820)
    /// Profilbanner ohne Profilbild. Hell: helles Silber mit dunkler Schrift. Dunkel: Schiefergrau mit weißer Schrift.
    /// Schrift `bannerInk` auf Verlaufsanfang: hell 17,6 : 1 / dunkel 7,2 : 1; auf Verlaufsende: hell 13,1 : 1 / dunkel 11,8 : 1.
    static let mediaBannerTop = Color(light: 0xF4F6FA, dark: 0x4A5775)
    static let mediaBannerBottom = Color(light: 0xD3DAE6, dark: 0x2C3852)
    /// Schrift, Icons und Rillen auf dem Profilbanner (Hell: Dunkelblau, Dunkel: Weiß).
    static let bannerInk = Color(light: 0x0B1220, dark: 0xFFFFFF)
    /// Abdunklung (dunkel) bzw. Aufhellung (hell) über dem Banner, damit die Schrift lesbar bleibt.
    static let bannerScrim = Color(light: 0xFFFFFF, dark: 0x000000)
    /// Kreis des Profilbilds ohne Bild.
    static let bannerAvatar = Color(light: 0xFFFFFF, dark: 0x2A2A2F)
    /// Pixel-Mosaik neben dem Banner, wenn kein Profilbild da ist (Verlauf diagonal nach unten). Nur Deko, keine Schrift darauf.
    static let mosaicStart = Color(light: 0x5A6A8C, dark: 0x3A4663)
    static let mosaicEnd = Color(light: 0x3A4560, dark: 0x1E2534)
    /// Weicher Schatten unter Karten im neuen Layout (leichter als `shadow`).
    static let shadowSoft = Color(light: 0x0D1320, dark: 0x000000, lightAlpha: 0.10, darkAlpha: 0.35)

    // MARK: Fotos / Medien (bewusst in beiden Modi gleich)

    /// Verlauf/Abdunklung über Fotos, Bildbetrachter-Hintergrund.
    static let mediaScrim = Color.black
    /// Schrift/Icons auf abgedunkelten Fotos und auf `mediaScrim`.
    static let onMedia = Color.white
    /// Platzhalter für den Profilkreis ohne Bild (auf dem dunklen Riffelglas).
    static let mediaAvatar = Color(hex: 0x2A2A2F)
    static let mediaFlutedColors = [Color(hex: 0x3A3A40), Color(hex: 0x8E8E96), Color(hex: 0x1A1A1E)]

    // MARK: Linien, Schatten, Abdunklung

    /// Feine Trennlinien und Konturen.
    static let hairline = Color(light: 0x000000, dark: 0xFFFFFF, lightAlpha: 0.12, darkAlpha: 0.12)
    /// Leichte Konturen um gestapelte Karten.
    static let hairlineSoft = Color(light: 0x000000, dark: 0xFFFFFF, lightAlpha: 0.06, darkAlpha: 0.07)
    static let shadow = Color(light: 0x000000, dark: 0x000000, lightAlpha: 0.18, darkAlpha: 0.4)
    /// Backdrop hinter dem offenen Composer: hell = heller Schleier (Glas bleibt hell und lesbar), dunkel = Abdunklung.
    static let scrim = Color(light: 0xF5F6F8, dark: 0x000000, lightAlpha: 0.72, darkAlpha: 0.60)

    /// Grau der iOS-Tastatur (Datum-Panel an Tastaturstelle).
    static let keyboardGray = Color(light: 0xD1D5DB, dark: 0x1E1E20)

    // MARK: Systemsteuerelemente

    /// `.tint` für Toggle, DatePicker, Form-Buttons. Kompromiss wie Apples systemBlue
    /// (Schrift 6,2 / 4,6 auf Zeile, Weiß darauf 6,7 / 3,7). Für eigene Schrift `textAccent`,
    /// für eigene Flächen mit Weiß `fillAccent` nehmen.
    static let tint = Color(light: 0x1D4ED8, dark: 0x3B82F6)
    /// Für `.borderedProminent`: Weiß auf dieser Tönung ≥ 4,5.
    static let tintProminent = fillAccent

    // MARK: Kalender

    /// Kalenderfarbe für Grafik (Punkte, Balken).
    static func calendarColor(_ name: String) -> Color {
        switch name { case "Privat": fillNote; case "Gesundheit": textSuccess; default: textAccent }
    }
    /// Kalenderfarbe als Text/Icon.
    static func calendarInk(_ name: String) -> Color {
        switch name { case "Privat": iconNote; case "Gesundheit": textSuccess; default: textAccent }
    }

    /// Vom Nutzer gewählte Kalenderfarbe (Hex aus SwiftData). Nur für Grafik (Punkte, Balken), nie als Schrift.
    static func userColor(hex: String) -> Color {
        let digits = hex.hasPrefix("#") ? String(hex.dropFirst()) : hex
        return UInt32(digits, radix: 16).map { Color(hex: $0) } ?? textAccent
    }

    /// Schrift/Icon auf einer vom Nutzer gewählten Farbfläche (z. B. Kontakt-Avatar):
    /// Weiß oder Navy, je nachdem was mehr Kontrast bringt (WCAG-Luminanz).
    static func onUserColor(hex: String) -> Color {
        let digits = hex.hasPrefix("#") ? String(hex.dropFirst()) : hex
        guard let v = UInt32(digits, radix: 16) else { return Color.white }
        func lin(_ c: UInt32) -> Double { let x = Double(c) / 255; return x <= 0.03928 ? x / 12.92 : pow((x + 0.055) / 1.055, 2.4) }
        let l = 0.2126 * lin(v >> 16 & 0xFF) + 0.7152 * lin(v >> 8 & 0xFF) + 0.0722 * lin(v & 0xFF)
        let navyL = 0.0109   // 0x061B3A
        let white = 1.05 / (l + 0.05), navy = (l + 0.05) / (navyL + 0.05)
        return white >= navy ? Color.white : Color(hex: 0x061B3A)
    }

    // MARK: Deko (nur Verläufe/Leuchten, nie hinter Schrift ohne Glas/Fläche)

    static let decoRainbow: [Color] = [Color(hex: 0xFF4FA3), Color(hex: 0x8B5CF6), Color(hex: 0x3B82F6),
                                       Color(hex: 0xFF9F1C), Color(hex: 0x22C55E), Color(hex: 0xFF4FA3)]
    static let decoLight = Color.white
    static let decoBirthday: [Color] = [0xB0303A, 0xB36A1F, 0x9A9A22, 0x2F8F4E, 0x2A6FB0, 0x6A3FB0].map { Color(hex: $0) }

    static let margin: CGFloat = 18
}

// MARK: - Flächenpaare

/// Fläche und passende Schrift. `.tokenFill(.accent, in: Capsule())` setzt beides auf einmal.
struct TokenPair {
    let fill: Color
    let on: Color

    static let surface = TokenPair(fill: Theme.surface, on: Theme.onSurface)
    static let muted = TokenPair(fill: Theme.fillMuted, on: Theme.onFillMuted)
    static let pill = TokenPair(fill: Theme.fillPill, on: Theme.onFillPill)
    static let accent = TokenPair(fill: Theme.fillAccent, on: Theme.onFillAccent)
    static let note = TokenPair(fill: Theme.fillNote, on: Theme.onFillNote)
    static let event = TokenPair(fill: Theme.fillEvent, on: Theme.onFillEvent)
    static let gold = TokenPair(fill: Theme.fillGold, on: Theme.onFillGold)
    static let silver = TokenPair(fill: Theme.fillSilver, on: Theme.onFillSilver)
    static let contact = TokenPair(fill: Theme.fillContact, on: Theme.onFillContact)
    static let inverse = TokenPair(fill: Theme.fillInverse, on: Theme.onFillInverse)
    static let paper = TokenPair(fill: Theme.paper, on: Theme.onPaper)
}

extension View {
    /// Hintergrund und Vordergrund aus einem Paar – garantiert lesbar in beiden Modi.
    func tokenFill<S: Shape>(_ pair: TokenPair, in shape: S) -> some View {
        foregroundStyle(pair.on).background(pair.fill, in: shape)
    }

    /// Status-Tag: Schrift in `ink`, Fläche = `ink` mit 15 %. Nur mit `text…`-Tokens verwenden.
    func tokenTag(_ ink: Color) -> some View {
        foregroundStyle(ink)
            .padding(.horizontal, 7)
            .padding(.vertical, 2)
            .background(ink.opacity(0.15), in: Capsule())
    }

    /// Status-Tag auf einem Foto (z. B. Kontaktbild als Kartenhintergrund): weiße Schrift auf dunkler Kapsel,
    /// in beiden Modi gleich. Auf dem abgedunkelten Foto ≥ 4,5 : 1.
    func mediaTag() -> some View {
        foregroundStyle(Theme.onMedia)
            .padding(.horizontal, 7)
            .padding(.vertical, 2)
            .background(Theme.mediaScrim.opacity(0.45), in: Capsule())
    }

    /// Schatten unter Schrift auf Fotos: hält `onMedia` auch auf hellen Bildstellen lesbar, unabhängig vom Motiv.
    /// Zwei Lagen: enger Kontur-Schatten + weicher Hof.
    /// `active: false` (z. B. Schrift auf reiner Kontaktfarbe) lässt den Schatten weg.
    func mediaTextShadow(_ active: Bool = true) -> some View {
        shadow(color: Theme.mediaScrim.opacity(active ? 0.55 : 0), radius: 1, y: 1)
            .shadow(color: Theme.mediaScrim.opacity(active ? 0.35 : 0), radius: 6, y: 2)
    }
}

/// Halo um Bildkarten (wie in der Vorlage): 8 pt breiter Glasrand rundherum, Innenradius konzentrisch.
struct MediaHalo<Content: View>: View {
    var radius: CGFloat = 24
    var width: CGFloat = 8
    @ViewBuilder var content: Content

    var body: some View {
        content
            .clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
            .padding(width)
            .glassEffect(.regular, in: RoundedRectangle(cornerRadius: radius + width, style: .continuous))
    }
}

// MARK: - Farb-Initialisierer

extension Color {
    init(hex: UInt32) {
        self.init(red: Double((hex >> 16) & 0xFF) / 255, green: Double((hex >> 8) & 0xFF) / 255, blue: Double(hex & 0xFF) / 255)
    }

    /// Farbe, die je nach Erscheinungsbild den hellen oder den dunklen Wert zeigt (live, über UIColor-Provider).
    init(light: UInt32, dark: UInt32, lightAlpha: Double = 1, darkAlpha: Double = 1) {
        self.init(uiColor: UIColor { traits in
            traits.userInterfaceStyle == .dark
                ? UIColor(hex: dark, alpha: darkAlpha)
                : UIColor(hex: light, alpha: lightAlpha)
        })
    }
}

extension UIColor {
    convenience init(hex: UInt32, alpha: Double = 1) {
        self.init(red: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255,
                  blue: CGFloat(hex & 0xFF) / 255, alpha: alpha)
    }
}

// MARK: - Erscheinungsbild (Hell / Dunkel / System)

/// Setzt den Modus direkt am Fenster (`overrideUserInterfaceStyle`). Dadurch wechseln App, alle offenen
/// Sheets, Covers, Alerts und System-Picker sofort – auch die gerade offene Einstellungsseite.
/// „System“ (= `.unspecified`) folgt live dem iPhone. Bewusst nicht `preferredColorScheme`:
/// das setzt nach Hell/Dunkel → System nicht zuverlässig zurück und wirkt nur pro Präsentation.
enum AppearanceController {
    /// 0 System, 1 Hell, 2 Dunkel (AppStorage „appearanceMode“).
    @MainActor static func apply(_ mode: Int) {
        let style: UIUserInterfaceStyle = mode == 1 ? .light : mode == 2 ? .dark : .unspecified
        for scene in UIApplication.shared.connectedScenes {
            guard let windowScene = scene as? UIWindowScene else { continue }
            for window in windowScene.windows where window.overrideUserInterfaceStyle != style {
                window.overrideUserInterfaceStyle = style
            }
        }
    }
}

/// Hängt an der App-Wurzel und an jeder Sheet-/Cover-Wurzel: wendet den gespeicherten Modus an
/// und reagiert auf Änderungen (Picker „Modus“ in den Einstellungen).
struct AppAppearance: ViewModifier {
    @AppStorage("appearanceMode") private var mode = 0

    func body(content: Content) -> some View {
        content
            .onAppear { AppearanceController.apply(mode) }
            .onChange(of: mode) { _, new in AppearanceController.apply(new) }
    }
}

extension View {
    func appAppearance() -> some View { modifier(AppAppearance()) }
}

extension Date {
    var dayTitle: String { formatted(.dateTime.weekday(.wide).day().month(.wide).locale(Locale(identifier: "de_DE"))) }
    var timeText: String { formatted(.dateTime.hour().minute().locale(Locale(identifier: "de_DE"))) }
}

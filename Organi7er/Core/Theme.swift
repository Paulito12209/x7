import SwiftUI
import UIKit

/// Semantische Farben. In Screens nur diese Namen verwenden, keine Hex-Werte.
///
/// Jede Farbe hat einen hellen und einen dunklen Wert. Sie wird zur Laufzeit über
/// `UIColor { traits in … }` aufgelöst, folgt also live dem Erscheinungsbild
/// (Einstellung in X7 oder iPhone-Modus bei „System“).
enum Theme {
    // Marken- und Akzentfarben. Blau und Primary sind im Hellmodus dunkler,
    // damit weiße Schrift darauf ≥ 4,5:1 erreicht.
    static let navy = Color(hex: 0x061B3A)
    static let navyLight = Color(hex: 0x3A5A8F)
    static let blue = Color(light: 0x1D4ED8, dark: 0x3B82F6)
    static let primary = Color(light: 0x1E40AF, dark: 0x2563EB)
    /// Notiz-Gelb. Im Dunkelmodus 30 % abgedunkelt (0xFFD500 × 0,7), damit es nicht blendet.
    static let yellow = Color(light: 0xFFD500, dark: 0xB39500)
    /// Gelb als Text oder Icon auf hellem Grund (Kontrast auf Weiß ≥ 4,5:1). Im Dunkelmodus = Notiz-Gelb.
    static let yellowInk = Color(light: 0x8A6D00, dark: 0xB39500)
    /// Schrift auf Gelb: Navy in beiden Modi.
    static let onYellow = navy
    /// Schrift auf farbigen Flächen (Buttons, Pillen, Chips): immer Weiß.
    static let onAccent = Color.white

    static let bg = Color(light: 0xF5F6F8, dark: 0x0B0B0C)
    static let surface = Color(light: 0xFFFFFF, dark: 0x141416)
    static let text = Color(light: 0x0B1220, dark: 0xF4F7FB)
    static let textMuted = Color(light: 0x3B475A, dark: 0xB3C2DB)
    static let textSoft = Color(light: 0x5B6878, dark: 0x8399BE)
    static let border = Color(light: 0xD5DCE6, dark: 0x1A3665)
    static let green = Color(light: 0x15803D, dark: 0x22C55E)
    static let red = Color(light: 0xDC2626, dark: 0xEF4444)

    static func calendarColor(_ name: String) -> Color {
        switch name { case "Privat": yellow; case "Gesundheit": green; default: blue }
    }
    /// Kalenderfarbe als Text/Icon auf hellem Grund (Privat = Gelb wird dort dunkler).
    static func calendarInk(_ name: String) -> Color {
        name == "Privat" ? yellowInk : calendarColor(name)
    }
    static let margin: CGFloat = 18
}

extension Color {
    init(hex: UInt32) {
        self.init(red: Double((hex >> 16) & 0xFF) / 255, green: Double((hex >> 8) & 0xFF) / 255, blue: Double(hex & 0xFF) / 255)
    }

    /// Farbe, die je nach Erscheinungsbild den hellen oder den dunklen Hex-Wert zeigt.
    init(light: UInt32, dark: UInt32) {
        self.init(uiColor: UIColor { traits in
            UIColor(hex: traits.userInterfaceStyle == .dark ? dark : light)
        })
    }
}

extension UIColor {
    convenience init(hex: UInt32) {
        self.init(red: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255, blue: CGFloat(hex & 0xFF) / 255, alpha: 1)
    }
}

/// Erscheinungsbild-Einstellung (SettingsScreen, Picker „Modus“): 0 System, 1 Hell, 2 Dunkel.
/// Hängt an der App-Wurzel und an jeder Sheet-/FullScreen-Wurzel, damit ein Wechsel
/// in den Einstellungen sofort auch die offene Einstellungsseite umfärbt.
struct AppAppearance: ViewModifier {
    @AppStorage("appearanceMode") private var mode = 0

    func body(content: Content) -> some View {
        content.preferredColorScheme(mode == 1 ? .light : mode == 2 ? .dark : nil)
    }
}

extension View {
    func appAppearance() -> some View { modifier(AppAppearance()) }
}

extension Date {
    var dayTitle: String { formatted(.dateTime.weekday(.wide).day().month(.wide).locale(Locale(identifier: "de_DE"))) }
    var timeText: String { formatted(.dateTime.hour().minute().locale(Locale(identifier: "de_DE"))) }
}

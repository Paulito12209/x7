import SwiftUI

/// Semantische Farben. In Screens nur diese Namen verwenden, keine Hex-Werte.
enum Theme {
    static let navy = Color(hex: 0x061B3A)
    static let navyLight = Color(hex: 0x3A5A8F)
    static let blue = Color(hex: 0x3B82F6)
    static let primary = Color(hex: 0x2563EB)
    static let yellow = Color(hex: 0xFFD500)
    static let onYellow = navy

    static let bg = Color(hex: 0x0B0B0C)           // fast schwarz wie im Inbox-Screenshot
    static let surface = Color(hex: 0x141416)
    static let text = Color(hex: 0xF4F7FB)
    static let textMuted = Color(hex: 0xB3C2DB)
    static let textSoft = Color(hex: 0x8399BE)
    static let border = Color(hex: 0x1A3665)
    static let green = Color(hex: 0x22C55E)
    static let red = Color(hex: 0xEF4444)

    static func calendarColor(_ name: String) -> Color {
        switch name { case "Privat": yellow; case "Gesundheit": green; default: blue }
    }
    static let margin: CGFloat = 18
}

extension Color {
    init(hex: UInt32) {
        self.init(red: Double((hex >> 16) & 0xFF) / 255, green: Double((hex >> 8) & 0xFF) / 255, blue: Double(hex & 0xFF) / 255)
    }
}

extension Date {
    var dayTitle: String { formatted(.dateTime.weekday(.wide).day().month(.wide).locale(Locale(identifier: "de_DE"))) }
    var timeText: String { formatted(.dateTime.hour().minute().locale(Locale(identifier: "de_DE"))) }
}

import SwiftUI
import UIKit

/// Menü von links (neues Layout). Liegt unter der Übersicht; die Übersicht rutscht um `width` (82 %) nach rechts.
/// Oben das Profilbanner (halbe Höhe), darunter Papierkorb, Trennlinie, Aufgaben / Kontakte / Notizen,
/// unten Sprachwahl (Liquid-Glass-Pille) und Einstellungen. Rechts neben dem Banner läuft das Pixel-Mosaik.
struct SideMenuView: View {
    /// Breite des Menüs (= Verschiebung der Übersicht).
    var width: CGFloat
    var safeTop: CGFloat
    var safeBottom: CGFloat
    /// Aktiver Reiter (Zeile hervorgehoben).
    var current: AppTab
    var select: (AppTab) -> Void
    var openSettings: () -> Void

    @AppStorage("profileName") private var profileName = ""
    @AppStorage("profileImage") private var profileImage = Data()
    @AppStorage("appLanguage") private var language = "de"
    @AppStorage("newLayout") private var newLayout = true

    /// Randfarben des Profilbilds (rechte Kante), daraus startet das Mosaik. nil = kein Bild.
    @State private var edge: MenuImageEdge?

    private static let languages: [(code: String, name: String)] = [("de", "Deutsch"), ("es", "Español"), ("en", "English")]
    private var languageName: String { Self.languages.first { $0.code == language }?.name ?? "Deutsch" }

    var body: some View {
        GeometryReader { geo in
            // Mindesthöhe: Inhalt des Banners inkl. Layout-Pille, damit sie auch auf kleinen Geräten Platz hat.
            let bannerH = max(min(geo.size.height * 0.4, 360), safeTop + 256)
            let mosaicW = max(geo.size.width - width, 0)
            ZStack(alignment: .topLeading) {
                Theme.drawer

                // Mosaik: nur rechts neben dem Banner, unten und zum Banner hin ohne harte Kante.
                MenuMosaic(start: edge.map { Color(uiColor: $0.top) } ?? Theme.mosaicStart,
                           end: edge.map { Color(uiColor: $0.bottom) } ?? Theme.mosaicEnd)
                    .frame(width: mosaicW, height: bannerH)
                    .mask(
                        LinearGradient(stops: [
                            .init(color: .black, location: 0), // color-check: ok (Maske, nur Alpha)
                            .init(color: .black, location: 0.55), // color-check: ok (Maske, nur Alpha)
                            .init(color: .clear, location: 1),
                        ], startPoint: .top, endPoint: .bottom)
                    )
                    .offset(x: width)

                VStack(spacing: 0) {
                    MenuBanner(width: width, height: bannerH, safeTop: safeTop,
                               imageData: profileImage.isEmpty ? nil : profileImage, name: profileName, newLayout: $newLayout, onEdit: openSettings)

                    // Liste scrollt, falls der Platz nicht reicht; die Fußzeile bleibt immer unten erreichbar.
                    ScrollView {
                        VStack(spacing: 0) {
                            // Papierkorb: ohne eigenen Hintergrund.
                            MenuRow(icon: "trash", label: "Papierkorb", count: 0, chevron: true, height: 52) {}
                                .padding(.top, 4)

                            Rectangle().fill(Theme.hairline).frame(height: 1)
                                .padding(.horizontal, 24).padding(.top, 8).padding(.bottom, 4)

                            // Alle Reiter stehen auch hier im Menü (zusätzlich zur Icon-Leiste unter dem Composer).
                            VStack(spacing: 0) {
                                ForEach([AppTab.overview, .events, .tasks, .contacts, .notes]) { t in
                                    MenuRow(icon: t.icon, label: t.title, height: 46, selected: current == t) { select(t) }
                                }
                            }
                            .padding(.top, 4)

                        }
                    }
                    .scrollIndicators(.hidden)

                    footer
                }
                .frame(width: width, height: geo.size.height, alignment: .top)
            }
            .frame(width: geo.size.width, height: geo.size.height, alignment: .topLeading)
        }
        .ignoresSafeArea()
        .task(id: profileImage) {
            let data = profileImage
            let aspect = width / max(UIScreen.main.bounds.height / 2, 1)
            edge = data.isEmpty ? nil : await Task.detached { MenuImageEdge.sample(data, aspect: aspect) }.value
        }
    }

    /// Unten links Sprachwahl als Liquid-Glass-Pille, rechts daneben das Zahnrad (ohne Kreis).
    private var footer: some View {
        HStack(spacing: 12) {
            Menu {
                Picker("Sprache", selection: $language) {
                    ForEach(Self.languages, id: \.code) { Text($0.name).tag($0.code) }
                }
            } label: {
                HStack(spacing: 10) {
                    Image(systemName: "globe").font(.system(size: 18, weight: .regular))
                    Text(languageName).font(.system(size: 16, weight: .semibold))
                        .lineLimit(1).fixedSize()
                    Image(systemName: "chevron.down").font(.system(size: 12, weight: .semibold))
                }
                .foregroundStyle(Theme.text)
                .fixedSize()
                .padding(.horizontal, 20)
                .frame(height: 50)
                .glassEffect(.regular.interactive(), in: .capsule)
            }
            .accessibilityLabel("Sprache")
            .accessibilityValue(languageName)

            Spacer(minLength: 0)

            ModeSettingsPill(openSettings: openSettings)
        }
        .padding(.horizontal, 16)
        .padding(.top, 8)
        .padding(.bottom, safeBottom + 4)
        .background(alignment: .bottom) {
            // Backdrop unter der Fußzeile: Blur plus `drawer`-Tönung, bis zur Unterkante.
            ZStack {
                Rectangle().fill(.ultraThinMaterial)
                Theme.drawer.opacity(0.8)
            }
            .ignoresSafeArea(edges: .bottom)
            .allowsHitTesting(false)
        }
    }
}

// MARK: - Modus und Einstellungen in einer Pille

/// Eine gemeinsame Liquid-Glass-Pille: links der Modus-Knopf (im Dunkelmodus Mond, im Hellmodus Sonne),
/// rechts das Zahnrad. Der Modus-Knopf schaltet um und schreibt „appearanceMode“ (1 Hell, 2 Dunkel).
private struct ModeSettingsPill: View {
    var openSettings: () -> Void
    @AppStorage("appearanceMode") private var mode = 0
    @Environment(\.colorScheme) private var scheme

    /// Aktiver Modus: bei „System“ der aktuell gültige.
    private var isDark: Bool { mode == 2 || (mode == 0 && scheme == .dark) }

    var body: some View {
        HStack(spacing: 0) {
            Button { mode = isDark ? 1 : 2 } label: {
                Image(systemName: isDark ? "moon.fill" : "sun.max.fill")
                    .font(.system(size: 20, weight: .regular))
                    .foregroundStyle(Theme.text)
                    .frame(width: 50, height: 50)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(isDark ? "Dunkler Modus, zu hell wechseln" : "Heller Modus, zu dunkel wechseln")

            Button(action: openSettings) {
                Image(systemName: "gearshape")
                    .font(.system(size: 24, weight: .regular))
                    .foregroundStyle(Theme.text)
                    .frame(width: 50, height: 50)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Einstellungen")
        }
        .padding(.horizontal, 4)
        .frame(height: 50)
        .glassEffect(.regular.interactive(), in: .capsule)
    }
}

// MARK: - Zeile

private struct MenuRow: View {
    let icon: String
    let label: String
    var count: Int? = nil
    var chevron = false
    var height: CGFloat = 58
    var selected = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 16) {
                Image(systemName: icon)
                    .font(.system(size: 19, weight: .regular))
                    .foregroundStyle(selected ? Theme.text : Theme.textMuted)
                    .frame(width: 24)
                Text(label)
                    .font(.system(size: 17, weight: selected ? .semibold : .medium))
                    .foregroundStyle(Theme.text)
                Spacer(minLength: 8)
                if let count {
                    Text("\(count)").font(.system(size: 15)).foregroundStyle(Theme.textMuted)
                }
                if chevron {
                    Image(systemName: "chevron.right")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(Theme.textSoft)
                }
            }
            .padding(.horizontal, 16)
            .frame(height: height)
            .background(selected ? Theme.hairlineSoft : Color.clear, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
            .contentShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
        }
        .buttonStyle(MenuRowStyle())
        .padding(.horizontal, 12)
    }
}

private struct MenuRowStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .background(configuration.isPressed ? Theme.hairlineSoft : Color.clear, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
    }
}

// MARK: - Profilbanner

/// Profilbild als Hintergrund (unscharf), darüber geriffelte Milchglas-Schicht (senkrechte Streifen), darunter Name.
/// Passt sich dem Modus an: hell = helles Silber mit dunkler Schrift, dunkel = Schiefergrau mit weißer Schrift.
private struct MenuBanner: View {
    let width: CGFloat
    let height: CGFloat
    let safeTop: CGFloat
    let imageData: Data?
    let name: String
    @Binding var newLayout: Bool
    let onEdit: () -> Void

    private var shownName: String {
        let n = name.trimmingCharacters(in: .whitespacesAndNewlines)
        return n.isEmpty ? "Dein Profil" : n
    }

    var body: some View {
        ZStack {
            background
            ribs
            // Abdunkeln (hell: aufhellen), damit die Schrift auch auf Profilfotos lesbar bleibt (≥ 4,5 : 1).
            LinearGradient(stops: [
                .init(color: Theme.bannerScrim.opacity(0.30), location: 0),
                .init(color: Theme.bannerScrim.opacity(0.20), location: 0.5),
                .init(color: Theme.bannerScrim.opacity(0.45), location: 1),
            ], startPoint: .top, endPoint: .bottom)
            VStack(spacing: 0) {
                Text("X7")
                    .font(.system(size: 13, weight: .bold)).tracking(4.2)
                    .foregroundStyle(Theme.bannerInk.opacity(0.9))
                    .padding(.top, safeTop + 7)
                Button(action: onEdit) { avatar }
                    .buttonStyle(.plain)
                    .padding(.top, 22)
                Text(shownName)
                    .font(.system(size: 26, weight: .bold))
                    .foregroundStyle(Theme.bannerInk)
                    .lineLimit(1)
                    .padding(.horizontal, 20)
                    .padding(.top, 12)
                layoutPill
                    .padding(.top, 16)
                Spacer(minLength: 16)
            }
        }
        .frame(width: width, height: height)
        .clipped()
    }

    /// Kleine Glas-Pille unter dem Namen, zentriert: „Neues Layout“ + Schalter, ohne Icon.
    private var layoutPill: some View {
        HStack(spacing: 8) {
            Text("Neues Layout")
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(Theme.text)
            LayoutSwitch(isOn: $newLayout)
                .scaleEffect(0.75)
                .frame(width: 32, height: 18)
        }
        .padding(.horizontal, 14)
        .frame(height: 32)
        .glassEffect(.regular, in: .capsule)
    }

    @ViewBuilder private var background: some View {
        if let imageData, let ui = UIImage(data: imageData) {
            Color.clear
                .overlay { Image(uiImage: ui).resizable().scaledToFill().blur(radius: 8).saturation(0.9).scaleEffect(1.08) }
                .clipped()
        } else {
            LinearGradient(colors: [Theme.mediaBannerTop, Theme.mediaBannerBottom], startPoint: .topLeading, endPoint: .bottomTrailing)
        }
    }

    /// Geriffelt: schmale helle Kante, dann ein dunklerer Streifen, alle 9 pt.
    private var ribs: some View {
        HStack(spacing: 0) {
            ForEach(0..<Int(ceil(width / 9)), id: \.self) { _ in
                HStack(spacing: 0) {
                    Theme.bannerInk.opacity(0.14).frame(width: 2)
                    Theme.bannerScrim.opacity(0.06).frame(width: 7)
                }
            }
        }
        .frame(width: width, alignment: .leading)
        .allowsHitTesting(false)
    }

    private var avatar: some View {
        ZStack {
            Circle().fill(Theme.bannerAvatar)
            if let imageData, let ui = UIImage(data: imageData) {
                Image(uiImage: ui).resizable().scaledToFill()
            } else {
                Text(initials).font(.system(size: 38, weight: .semibold)).foregroundStyle(Theme.bannerInk)
            }
        }
        .frame(width: 104, height: 104)
        .clipShape(Circle())
        .overlay(Circle().strokeBorder(Theme.bannerInk.opacity(0.85), lineWidth: 3))
        .overlay(alignment: .bottomTrailing) {
            Image(systemName: "pencil")
                .font(.system(size: 14, weight: .semibold))
                .frame(width: 32, height: 32)
                .tokenFill(.accent, in: Circle())
                .overlay(Circle().strokeBorder(Theme.bannerInk.opacity(0.9), lineWidth: 2))
                .offset(x: 2, y: 2)
        }
        .accessibilityLabel("Profil bearbeiten")
    }

    private var initials: String {
        let t = name.split(separator: " ").prefix(2).compactMap { $0.first }.map { String($0).uppercased() }.joined()
        return t.isEmpty ? "7" : t
    }
}

// MARK: - Pixel-Mosaik

/// Kacheln von etwa 12 pt. Die Farbe startet an der Randfarbe des Profilbilds (`start`, links oben) und läuft diagonal
/// nach unten nach `end`; jede Kachel weicht leicht ab. Farben werden beim Zeichnen aufgelöst (liest `colorScheme`).
private struct MenuMosaic: View {
    let start: Color
    let end: Color
    @Environment(\.colorScheme) private var scheme

    private let cell: CGFloat = 12

    var body: some View {
        Canvas { ctx, size in
            let traits = UITraitCollection(userInterfaceStyle: scheme == .dark ? .dark : .light)
            let a = Self.rgb(start, traits), b = Self.rgb(end, traits)
            let cols = Int(ceil(size.width / cell)), rows = Int(ceil(size.height / cell))
            for r in 0..<rows {
                for c in 0..<cols {
                    let t = min(max((CGFloat(c) * cell / max(size.width, 1)) * 0.6 + (CGFloat(r) * cell / max(size.height, 1)) * 0.4, 0), 1)
                    let j = (Self.hash(c, r) - 0.5) * 0.09
                    let color = UIColor(red: Self.clamp(a.0 + (b.0 - a.0) * t + j), green: Self.clamp(a.1 + (b.1 - a.1) * t + j),
                                        blue: Self.clamp(a.2 + (b.2 - a.2) * t + j), alpha: 1)
                    ctx.fill(Path(CGRect(x: CGFloat(c) * cell, y: CGFloat(r) * cell, width: cell, height: cell)), with: .color(Color(uiColor: color)))
                }
            }
        }
        .accessibilityHidden(true)
    }

    private static func rgb(_ color: Color, _ traits: UITraitCollection) -> (CGFloat, CGFloat, CGFloat) {
        var r: CGFloat = 0, g: CGFloat = 0, bl: CGFloat = 0, al: CGFloat = 0
        UIColor(color).resolvedColor(with: traits).getRed(&r, green: &g, blue: &bl, alpha: &al)
        return (r, g, bl)
    }
    private static func clamp(_ v: CGFloat) -> CGFloat { min(max(v, 0), 1) }
    private static func hash(_ x: Int, _ y: Int) -> CGFloat {
        let n = sin(Double(x) * 127.1 + Double(y) * 311.7) * 43758.5453
        return CGFloat(n - floor(n))
    }
}

// MARK: - Randfarbe des Profilbilds

/// Mittlere Farbe der rechten Bildkante (oben und unten getrennt), so wie das Banner sie zeigt (scaledToFill, mittig).
struct MenuImageEdge: Equatable {
    let top: UIColor
    let bottom: UIColor

    static func sample(_ data: Data, aspect: CGFloat) -> MenuImageEdge? {
        guard let ui = UIImage(data: data), ui.size.width > 0, ui.size.height > 0, aspect > 0 else { return nil }
        let w = ui.size.width, h = ui.size.height
        let visW = min(w, h * aspect), visH = min(h, w / aspect)
        let x0 = (w - visW) / 2, y0 = (h - visH) / 2
        let strip = visW * 0.1
        let sx = x0 + visW - strip
        let fmt = UIGraphicsImageRendererFormat()
        fmt.scale = 1
        fmt.opaque = true
        let cols = 8, rows = 16
        let small = UIGraphicsImageRenderer(size: CGSize(width: cols, height: rows), format: fmt).image { ctx in
            ctx.cgContext.interpolationQuality = .high
            let kx = CGFloat(cols) / strip, ky = CGFloat(rows) / visH
            ui.draw(in: CGRect(x: -sx * kx, y: -y0 * ky, width: w * kx, height: h * ky))
        }
        guard let cg = small.cgImage else { return nil }
        var buf = [UInt8](repeating: 0, count: cols * rows * 4)
        let drew = buf.withUnsafeMutableBytes { raw -> Bool in
            guard let c = CGContext(data: raw.baseAddress, width: cols, height: rows, bitsPerComponent: 8, bytesPerRow: cols * 4,
                                    space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return false }
            c.draw(cg, in: CGRect(x: 0, y: 0, width: cols, height: rows))
            return true
        }
        guard drew else { return nil }
        func average(_ range: Range<Int>) -> UIColor {
            var r = 0, g = 0, b = 0, n = 0
            for y in range { for x in 0..<cols { let i = (y * cols + x) * 4; r += Int(buf[i]); g += Int(buf[i + 1]); b += Int(buf[i + 2]); n += 1 } }
            let d = CGFloat(max(n, 1) * 255)
            return UIColor(red: CGFloat(r) / d, green: CGFloat(g) / d, blue: CGFloat(b) / d, alpha: 1)
        }
        return MenuImageEdge(top: average(0..<(rows / 2)), bottom: average((rows / 2)..<rows))
    }
}

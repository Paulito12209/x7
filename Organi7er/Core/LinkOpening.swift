import SwiftUI
import UIKit

/// Links und Orte von Einträgen nach außen öffnen (Meeting-Link im Browser/in der App, Ort in einer Karten-App).
enum EntryLink {
    /// Link-Text → URL. Ohne Schema („zoom.us/j/1“) wird `https://` ergänzt. Leer oder unbrauchbar → nil.
    static func url(_ raw: String) -> URL? {
        let s = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !s.isEmpty, !s.contains(" ") else { return nil }
        if let u = URL(string: s), u.scheme != nil { return u }
        guard s.contains(".") else { return nil }
        return URL(string: "https://" + s)
    }

    /// Ort, der selbst schon ein Web-Link ist (z. B. eingefügter Karten-Link) → direkt öffnen statt suchen.
    static func locationURL(_ raw: String) -> URL? {
        let s = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let u = URL(string: s), let scheme = u.scheme?.lowercased(), scheme == "http" || scheme == "https" else { return nil }
        return u
    }
}

/// Karten-Apps, mit denen ein Ort geöffnet werden kann. Gewählte App merkt sich die App unter `mapsApp`.
/// Abfrage, ob Google Maps/Waze installiert sind, braucht `LSApplicationQueriesSchemes` (Config/Info.plist).
enum MapsApp: String, CaseIterable, Identifiable {
    case apple, google, waze

    var id: String { rawValue }

    var title: String {
        switch self {
        case .apple: "Apple Karten"
        case .google: "Google Maps"
        case .waze: "Waze"
        }
    }

    @MainActor var isInstalled: Bool {
        switch self {
        case .apple: true
        case .google: URL(string: "comgooglemaps://").map(UIApplication.shared.canOpenURL) ?? false
        case .waze: URL(string: "waze://").map(UIApplication.shared.canOpenURL) ?? false
        }
    }

    @MainActor static var installed: [MapsApp] { allCases.filter(\.isInstalled) }

    func url(for query: String) -> URL? {
        var c: URLComponents?
        switch self {
        case .apple:
            c = URLComponents(string: "https://maps.apple.com/")
            c?.queryItems = [URLQueryItem(name: "q", value: query)]
        case .google:
            c = URLComponents(string: "comgooglemaps://")
            c?.queryItems = [URLQueryItem(name: "q", value: query)]
        case .waze:
            c = URLComponents(string: "https://waze.com/ul")
            c?.queryItems = [URLQueryItem(name: "q", value: query), URLQueryItem(name: "navigate", value: "yes")]
        }
        return c?.url
    }
}

/// Knopf, der einen Ort in einer Karten-App öffnet. Beim ersten Mal (und wenn die gemerkte App fehlt) fragt er,
/// welche App – sofern mehr als Apple Karten installiert ist. Ist der Ort selbst ein Web-Link, öffnet er den direkt.
struct OpenLocationButton<Label: View>: View {
    let location: String
    @ViewBuilder var label: () -> Label

    @AppStorage("mapsApp") private var savedApp = ""
    @Environment(\.openURL) private var openURL
    @State private var choices: [MapsApp] = []

    var body: some View {
        // Knopfstil setzt der Aufrufer (in Formularzeilen `.borderless`, damit nicht die ganze Zeile auslöst).
        Button(action: open, label: label)
            .confirmationDialog("Standort öffnen mit", isPresented: Binding(
                get: { !choices.isEmpty },
                set: { if !$0 { choices = [] } }
            ), titleVisibility: .visible) {
                ForEach(choices) { app in
                    Button(app.title) {
                        savedApp = app.rawValue
                        open(with: app)
                    }
                }
            }
    }

    private var query: String { location.trimmingCharacters(in: .whitespacesAndNewlines) }

    private func open() {
        guard !query.isEmpty else { return }
        if let url = EntryLink.locationURL(query) { openURL(url); return }
        if let app = MapsApp(rawValue: savedApp), app.isInstalled { open(with: app); return }
        let installed = MapsApp.installed
        if installed.count > 1 { choices = installed } else { open(with: .apple) }
    }

    private func open(with app: MapsApp) {
        if let url = app.url(for: query) { openURL(url) }
    }
}

/// Knopf, der einen Link (z. B. Meeting-Link) außerhalb der App öffnet. Unbrauchbarer Link → nichts.
struct OpenLinkButton<Label: View>: View {
    let link: String
    @ViewBuilder var label: () -> Label
    @Environment(\.openURL) private var openURL

    var body: some View {
        Button(action: { if let url = EntryLink.url(link) { openURL(url) } }, label: label)
    }
}

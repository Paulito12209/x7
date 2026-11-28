import SwiftUI

/// Kopf wie in der Android-App: oben Logo "7" links, rechts Such-Pille und Einstellungs-Knopf (beide Liquid Glass),
/// darunter groß der Seitentitel, optional mit kleiner Zeile (eyebrow) darüber.
struct ScreenHeader<Eyebrow: View>: View {
    let title: String
    var openSearch: () -> Void = {}
    var openSettings: () -> Void = {}
    @ViewBuilder var eyebrow: () -> Eyebrow

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 8) {
                LogoTile()
                Spacer()
                GlassEffectContainer(spacing: 8) {
                    HStack(spacing: 8) {
                        Button(action: openSearch) {
                            HStack(spacing: 8) {
                                Image(systemName: "magnifyingglass").font(.system(size: 16, weight: .medium))
                                Text("Suchen").font(.system(size: 15))
                            }
                            .foregroundStyle(Theme.textMuted)
                            .padding(.leading, 14).padding(.trailing, 24).frame(height: 42)
                        }
                        .glassEffect(.regular.interactive(), in: .capsule)
                        Button(action: openSettings) {
                            Image(systemName: "gearshape").font(.system(size: 17, weight: .medium))
                                .foregroundStyle(Theme.text).frame(width: 42, height: 42)
                        }
                        .glassEffect(.regular.interactive(), in: .circle)
                        .accessibilityLabel("Einstellungen")
                    }
                }
            }
            eyebrow().padding(.top, 14)
            Text(title)
                .font(.system(size: 40, weight: .semibold)).tracking(-1.4)
                .foregroundStyle(Theme.text)
                .padding(.top, 14)
        }
        .padding(.horizontal, Theme.margin).padding(.top, 8)
    }
}

extension ScreenHeader where Eyebrow == EmptyView {
    init(title: String, openSearch: @escaping () -> Void = {}, openSettings: @escaping () -> Void = {}, onNew: (() -> Void)? = nil) {
        self.init(title: title, openSearch: openSearch, openSettings: openSettings, eyebrow: { EmptyView() })
    }
}

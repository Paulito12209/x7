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
                        HeaderProfileAvatar()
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

/// Profilbild als Kreis 42×42 rechts neben der Such-Pille. Ohne Bild: Initiale des Namens, sonst Personen-Symbol.
private struct HeaderProfileAvatar: View {
    @AppStorage("profileImage") private var profileImage = Data()
    @AppStorage("profileName") private var profileName = ""

    var body: some View {
        Group {
            if !profileImage.isEmpty, let ui = UIImage(data: profileImage) {
                Image(uiImage: ui).resizable().scaledToFill()
            } else {
                ZStack {
                    Theme.fillMuted
                    if let initial = profileName.trimmingCharacters(in: .whitespacesAndNewlines).first {
                        Text(String(initial).uppercased()).font(.system(size: 17, weight: .semibold))
                    } else {
                        Image(systemName: "person.fill").font(.system(size: 17, weight: .medium))
                    }
                }
                .foregroundStyle(Theme.onFillMuted)
            }
        }
        .frame(width: 42, height: 42)
        .clipShape(Circle())
        .overlay(Circle().strokeBorder(Theme.hairline, lineWidth: 1))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Profil")
    }
}

extension ScreenHeader where Eyebrow == EmptyView {
    init(title: String, openSearch: @escaping () -> Void = {}, openSettings: @escaping () -> Void = {}, onNew: (() -> Void)? = nil) {
        self.init(title: title, openSearch: openSearch, openSettings: openSettings, eyebrow: { EmptyView() })
    }
}

// SPDX-License-Identifier: GPL-3.0-only
//  Shared CardMuse UI pieces, matching cardmuse.app: light paper background,
//  bold ink headlines with red highlights, deep-red primary buttons.
import SwiftUI

struct PrimaryButtonStyle: ButtonStyle {
    var isLoading = false
    func makeBody(configuration: Configuration) -> some View {
        PrimaryButtonBody(configuration: configuration, isLoading: isLoading)
    }
}

/// Separate view so the style can read whether the button is enabled:
/// a disabled button turns grey instead of looking tappable (a loading one keeps its colour).
private struct PrimaryButtonBody: View {
    let configuration: ButtonStyleConfiguration
    let isLoading: Bool
    @Environment(\.isEnabled) private var isEnabled
    var body: some View {
        let active = isEnabled || isLoading
        ZStack {
            configuration.label.opacity(isLoading ? 0 : 1)
            if isLoading { ProgressView().tint(.white) }
        }
        .font(.system(size: 17, weight: .semibold))
        .foregroundStyle(active ? CardMuseBrand.onAccent : CardMuseBrand.muted)
        .frame(maxWidth: .infinity, minHeight: 52)
        .background((active ? CardMuseBrand.accentHover : CardMuseBrand.line).opacity(configuration.isPressed ? 0.85 : 1),
                    in: RoundedRectangle(cornerRadius: CardMuseBrand.radius, style: .continuous))
        .scaleEffect(configuration.isPressed ? 0.98 : 1)
        .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
        .animation(.easeOut(duration: 0.2), value: active)
    }
}

struct SecondaryButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 16, weight: .semibold))
            .foregroundStyle(CardMuseBrand.ink)
            .frame(maxWidth: .infinity, minHeight: 50)
            .background(CardMuseBrand.surface, in: RoundedRectangle(cornerRadius: CardMuseBrand.radius, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: CardMuseBrand.radius, style: .continuous)
                .strokeBorder(CardMuseBrand.line, lineWidth: 1))
            .opacity(configuration.isPressed ? 0.7 : 1)
    }
}

/// White rounded surface used for grouped content.
struct Surface<Content: View>: View {
    @ViewBuilder var content: Content
    var body: some View {
        VStack(alignment: .leading, spacing: 0) { content }
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(CardMuseBrand.surface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(CardMuseBrand.line.opacity(0.7), lineWidth: 1))
    }
}

/// "Change how your card looks in Apple Wallet." style headline with a red tail.
struct BrandHeadline: View {
    let lead: String
    let highlight: String
    var size: CGFloat = 30
    var body: some View {
        (Text(lead + " ").foregroundColor(CardMuseBrand.ink) + Text(highlight).foregroundColor(CardMuseBrand.accent))
            .font(.system(size: size, weight: .bold))
            .tracking(-0.6)
            .fixedSize(horizontal: false, vertical: true)
    }
}

struct SectionTitle: View {
    let text: String
    var body: some View {
        Text(text.uppercased())
            .font(.system(size: 12, weight: .semibold))
            .tracking(0.8)
            .foregroundStyle(CardMuseBrand.muted)
    }
}

/// A card-shaped image with Wallet proportions and a soft shadow.
struct CardArt: View {
    let image: UIImage?
    var cornerRatio: CGFloat = 0.05
    var body: some View {
        GeometryReader { geo in
            let r = geo.size.width * cornerRatio
            ZStack {
                if let image {
                    Image(uiImage: image).resizable().aspectRatio(contentMode: .fill)
                } else {
                    // Calm placeholder that also reads on a dark background.
                    LinearGradient(colors: [CardMuseBrand.surfaceMuted, CardMuseBrand.line], startPoint: .topLeading, endPoint: .bottomTrailing)
                        .overlay(Image(systemName: "creditcard").font(.title2).foregroundStyle(CardMuseBrand.muted.opacity(0.6)))
                }
            }
            .frame(width: geo.size.width, height: geo.size.height)
            .clipShape(RoundedRectangle(cornerRadius: r, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: r, style: .continuous).strokeBorder(.black.opacity(0.06), lineWidth: 1))
        }
        .aspectRatio(1536.0 / 969.0, contentMode: .fit)
        .shadow(color: .black.opacity(0.12), radius: 10, y: 6)
    }
}

/// Thumbnail loaded from cardmuse.app.
struct RemoteCardArt: View {
    let url: URL?
    @State private var image: UIImage?
    // Show the cached thumbnail at once; a re-render never blanks the card.
    private var seeded: UIImage? { image ?? url.flatMap(ImageCache.cached) }
    var body: some View {
        CardArt(image: seeded)
            .animation(.easeOut(duration: 0.25), value: seeded != nil)
            .task(id: url) {
                guard image == nil, let url else { return }
                image = await ImageCache.shared.image(url)
            }
    }
}

struct StatusMessage: View {
    let text: String
    let isError: Bool
    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: isError ? "exclamationmark.circle.fill" : "checkmark.circle.fill")
                .foregroundStyle(isError ? CardMuseBrand.accent : CardMuseBrand.positive)
            Text(text)
                .font(.callout)
                .foregroundStyle(CardMuseBrand.ink)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .padding(14)
        .background((isError ? CardMuseBrand.accentSoft : CardMuseBrand.positiveSoft),
                    in: RoundedRectangle(cornerRadius: CardMuseBrand.radius, style: .continuous))
    }
}

/// A Close control that stays readable on any background (a dark image stage,
/// a photo, a light sheet) by sitting on its own translucent pill.
struct ClosePill: View {
    var action: () -> Void
    var body: some View {
        Button(action: action) {
            Image(systemName: "xmark")
                .font(.system(size: 14, weight: .bold))
                .foregroundStyle(CardMuseBrand.ink)
                .frame(width: 34, height: 34)
                .background(.ultraThinMaterial, in: Circle())
                .overlay(Circle().strokeBorder(.white.opacity(0.14), lineWidth: 1))
                .shadow(color: .black.opacity(0.18), radius: 6, y: 2)
        }
        .accessibilityLabel(L("Close"))
    }
}

extension View {
    func brandNavigation() -> some View {
        self
            .toolbarBackground(CardMuseBrand.paper, for: .navigationBar)
            .toolbarBackground(.visible, for: .navigationBar)
    }
}

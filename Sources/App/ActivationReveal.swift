// SPDX-License-Identifier: GPL-3.0-only
//  The celebration shown right after a code is accepted. One view, three looks:
//  a design pack (your purchased designs fan in), Full Access, or a 30-day pass.
import SwiftUI

struct ActivationRevealView: View {
    let reveal: ActivationReveal
    var onDone: () -> Void

    @EnvironmentObject private var model: AppModel
    @EnvironmentObject private var catalog: CatalogStore
    @State private var confetti = false
    @State private var badgeIn = false

    var body: some View {
        ZStack {
            CardMuseBrand.paper.ignoresSafeArea()
            RevealGlow().ignoresSafeArea()

            VStack(spacing: 0) {
                Spacer(minLength: 24)

                hero
                    .frame(maxWidth: .infinity)
                    .frame(height: 300)

                Spacer(minLength: 12)

                VStack(spacing: 12) {
                    Image(systemName: "checkmark.seal.fill")
                        .font(.system(size: 30))
                        .foregroundStyle(CardMuseBrand.positive)
                        .scaleEffect(badgeIn ? 1 : 0.2)
                        .opacity(badgeIn ? 1 : 0)
                    BrandHeadline(lead: headline.0, highlight: headline.1, size: 30)
                        .multilineTextAlignment(.center)
                        .appearIn(delay: 0.15)
                    Text(subtitle)
                        .font(.body)
                        .foregroundStyle(CardMuseBrand.muted)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                        .appearIn(delay: 0.28)
                }
                .padding(.horizontal, 28)

                Spacer(minLength: 20)

                Button(L("Start designing"), action: onDone)
                    .buttonStyle(PrimaryButtonStyle())
                    .padding(.horizontal, 24)
                    .padding(.bottom, 22)
                    .appearIn(delay: 0.45)
            }

            if confetti { ConfettiBurst().ignoresSafeArea().allowsHitTesting(false) }
        }
        .task { await catalog.load() }
        .onAppear {
            withAnimation(.spring(response: 0.6, dampingFraction: 0.55).delay(0.1)) { badgeIn = true }
            UINotificationFeedbackGenerator().notificationOccurred(.success)
            // Let the hero settle in before the confetti.
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { confetti = true }
        }
    }

    // MARK: Plan-specific hero

    @ViewBuilder private var hero: some View {
        switch reveal.plan {
        case .pack(let designs):
            PackFan(designs: designs, code: model.accessCode)
        case .fullAccess, .unknown:
            UnlockedMosaic(designs: catalog.designs, badge: nil)
        case .timed(let date):
            UnlockedMosaic(designs: catalog.designs, badge: timedBadge(date))
        }
    }

    private func timedBadge(_ date: Date) -> String {
        // Round up so a pass that is a few hours short of a whole day still reads "30 days".
        let days = max(1, Int((date.timeIntervalSinceNow / 86400).rounded(.up)))
        return L("\(days) days")
    }

    private var headline: (String, String) {
        switch reveal.plan {
        case .pack(let designs):
            return designs.count > 1 ? (L("You're in."), L("Your designs are ready."))
                                     : (L("You're in."), L("Your design is ready."))
        case .fullAccess, .unknown: return (L("Full Access"), L("unlocked."))
        case .timed: return (L("You're in."), L("Every design is yours."))
        }
    }

    private var subtitle: String {
        switch reveal.plan {
        case .pack(let designs):
            return designs.count > 1
                ? L("\(designs.count) designs are on your code. Open any card and put one on it.")
                : L("Your design is on your code. Open any card and put it on.")
        case .fullAccess, .unknown:
            return L("Every design in the Studio is yours. Pick any one for any card, as often as you like.")
        case .timed(let date):
            return L("Every design in the Studio is yours until \(date.formatted(date: .abbreviated, time: .omitted)). Switch them as much as you like.")
        }
    }
}

// MARK: - Backgrounds

private struct RevealGlow: View {
    @State private var on = false
    var body: some View {
        ZStack {
            Circle().fill(CardMuseBrand.accent.opacity(0.18)).frame(width: 420).blur(radius: 90)
                .offset(x: on ? 60 : -40, y: -230).scaleEffect(on ? 1.1 : 0.9)
            Circle().fill(Color(hex: 0xF5DDB2).opacity(0.45)).frame(width: 320).blur(radius: 80)
                .offset(x: on ? -120 : 60, y: 260)
        }
        .onAppear { withAnimation(.easeInOut(duration: 3).repeatForever(autoreverses: true)) { on = true } }
    }
}

// MARK: - Pack: 1 or 3 purchased cards fan in

private struct PackFan: View {
    let designs: [PurchasedDesign]
    let code: String?

    /// The designs reordered so the primary ("chosen", else the first) sits in
    /// the middle of the fan, flanked by the others.
    private var ordered: [PurchasedDesign] {
        var all = Array(designs.prefix(3))
        let heroIndex = all.firstIndex { $0.role == "chosen" } ?? 0
        let hero = all.remove(at: heroIndex)
        all.insert(hero, at: all.count == 2 ? 1 : 0)
        return all
    }

    var body: some View {
        ZStack {
            if designs.count >= 2 {
                let items = Array(ordered.enumerated())
                let n = items.count
                ForEach(items, id: \.element.id) { index, design in
                    PackCard(design: design, code: code)
                        .frame(width: 196)
                        .rotationEffect(.degrees(angle(index, of: n)))
                        .offset(x: offsetX(index, of: n), y: CGFloat(abs(index - (n - 1) / 2)) * 16)
                        .zIndex(index == (n - 1) / 2 ? 3 : Double(2 - abs(index - (n - 1) / 2)))
                        // Side cards first, hero last so it lands on top.
                        .reveal(delay: 0.15 + Double(abs(index - (n - 1) / 2)) * 0.12)
                }
            } else if let design = designs.first {
                PackCard(design: design, code: code)
                    .frame(width: 250)
                    .reveal(delay: 0.2)
            }
        }
    }

    private func angle(_ i: Int, of n: Int) -> Double {
        n == 3 ? [-14, 0, 14][i] : (i == 0 ? -9 : 9)
    }
    private func offsetX(_ i: Int, of n: Int) -> CGFloat {
        n == 3 ? [-96, 0, 96][i] : (i == 0 ? -56 : 56)
    }
}

/// One purchased design, loaded from its artwork hash with the saved code.
struct PackCard: View {
    let design: PurchasedDesign
    let code: String?
    // Seed from the synchronous cache so a re-render never flashes an empty card.
    @State private var image: UIImage?
    private var seeded: UIImage? { image ?? PurchasedArtwork.cached(design.artwork_sha256) }

    var body: some View {
        CardArt(image: seeded)
            .animation(.easeOut(duration: 0.3), value: seeded != nil)
            .shine()
            .overlay(alignment: .bottom) {
                Text(design.name)
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 10).padding(.vertical, 4)
                    .background(.black.opacity(0.42), in: Capsule())
                    .padding(.bottom, 8)
                    .shadow(radius: 4)
            }
            .task(id: design.artwork_sha256) {
                guard image == nil, let code else { return }
                image = await PurchasedArtwork.shared.image(code: code, hash: design.artwork_sha256)
            }
    }
}

// MARK: - Full Access / 30-day: a mosaic of catalogue designs scaling in

private struct UnlockedMosaic: View {
    let designs: [CatalogDesign]
    let badge: String?

    private var picks: [CatalogDesign] {
        // A spread across categories so the mosaic looks varied.
        var seen = Set<String>(); var out: [CatalogDesign] = []
        for d in designs where seen.insert(d.category).inserted { out.append(d); if out.count == 6 { break } }
        if out.count < 6 { out += designs.prefix(6 - out.count) }
        return Array(out.prefix(6))
    }

    var body: some View {
        ZStack {
            VStack(spacing: 10) {
                ForEach(0..<2, id: \.self) { row in
                    HStack(spacing: 10) {
                        ForEach(Array(picks.dropFirst(row * 3).prefix(3).enumerated()), id: \.element.id) { col, design in
                            RemoteCardArt(url: design.thumbURL)
                                .frame(width: 96)
                                .shine()
                                .reveal(delay: 0.12 + Double(row * 3 + col) * 0.08)
                        }
                    }
                }
            }
            .rotation3DEffect(.degrees(8), axis: (x: 1, y: 0, z: 0), perspective: 0.5)

            if let badge {
                Text(badge.uppercased())
                    .font(.system(size: 14, weight: .heavy)).tracking(1)
                    .foregroundStyle(.white)
                    .padding(.horizontal, 14).padding(.vertical, 8)
                    .background(CardMuseBrand.accent, in: Capsule())
                    .rotationEffect(.degrees(-8))
                    .shadow(color: CardMuseBrand.accent.opacity(0.4), radius: 10, y: 4)
                    .offset(x: 96, y: -96)
                    .reveal(delay: 0.7)
            }
        }
    }
}

// MARK: - A card that springs + flips in once

private struct RevealIn: ViewModifier {
    let delay: Double
    @State private var shown = false
    func body(content: Content) -> some View {
        content
            .opacity(shown ? 1 : 0)
            .scaleEffect(shown ? 1 : 0.7)
            .rotation3DEffect(.degrees(shown ? 0 : 70), axis: (x: 0, y: 1, z: 0), perspective: 0.5)
            .onAppear { withAnimation(.spring(response: 0.6, dampingFraction: 0.68).delay(delay)) { shown = true } }
    }
}

private extension View {
    func reveal(delay: Double) -> some View { modifier(RevealIn(delay: delay)) }
}

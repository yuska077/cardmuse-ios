// SPDX-License-Identifier: GPL-3.0-only
import SwiftUI

struct OnboardingView: View {
    @EnvironmentObject var model: AppModel
    @EnvironmentObject var catalog: CatalogStore
    var onFinish: (() -> Void)? = nil
    @State private var page = UserDefaults.standard.integer(forKey: "cm.page") // `-cm.page N` for screenshots

    var body: some View {
        ZStack {
            AmbientBackground(page: page).ignoresSafeArea()

            VStack(spacing: 0) {
                HStack {
                    Image("cardmuse-logo").resizable().scaledToFit().frame(height: 26)
                        .appearIn(delay: 0.05, distance: -10)
                    Spacer()
                    if page < 2 {
                        Button(L("Skip")) { go(2) }
                            .font(.subheadline.weight(.medium))
                            .foregroundStyle(CardMuseBrand.muted)
                            .transition(.opacity)
                    }
                }
                .padding(.horizontal, 24)
                .padding(.top, 12)

                TabView(selection: $page) {
                    WelcomePage(designs: heroDesigns).tag(0)
                    StepsPage(designs: heroDesigns, active: page == 1).tag(1)
                    ActivatePage(onDone: finish, isGuide: onFinish != nil).tag(2)
                }
                .tabViewStyle(.page(indexDisplayMode: .never))
                .onChange(of: page) { _ in UIImpactFeedbackGenerator(style: .soft).impactOccurred() }

                HStack(spacing: 6) {
                    ForEach(0..<3) { i in
                        Capsule().fill(i == page ? CardMuseBrand.accent : CardMuseBrand.ink.opacity(0.12))
                            .frame(width: i == page ? 24 : 7, height: 7)
                    }
                }
                .animation(.spring(response: 0.35, dampingFraction: 0.7), value: page)
                .padding(.bottom, 10)

                if page < 2 {
                    Button(page == 0 ? L("Get started") : L("Continue")) { go(page + 1) }
                        .buttonStyle(PrimaryButtonStyle())
                        .padding(.horizontal, 24)
                        .padding(.bottom, 20)
                        .appearIn(delay: 0.9)
                }
            }

        }
        .task { await catalog.load() }
    }

    private var heroDesigns: [CatalogDesign] {
        let wanted = ["Metal & Banks", "Automotive", "Art"]
        var picks: [CatalogDesign] = []
        for category in wanted {
            picks += catalog.designs.filter { $0.category == category }.prefix(2)
        }
        return picks.isEmpty ? Array(catalog.designs.prefix(6)) : picks
    }

    private func go(_ target: Int) {
        withAnimation(.spring(response: 0.5, dampingFraction: 0.86)) { page = target }
    }

    private func finish() {
        if let onFinish { onFinish(); return }
        // Activation plays the global reveal, which completes onboarding on dismiss.
        // This path is the "explore first" skip, so just drop into the app.
        withAnimation(.easeInOut(duration: 0.45)) { model.onboardingDone = true }
    }
}

// MARK: - Background

/// Soft warm glow that drifts as pages change.
private struct AmbientBackground: View {
    let page: Int
    var body: some View {
        ZStack {
            CardMuseBrand.paper
            Circle()
                .fill(CardMuseBrand.accent.opacity(0.18))
                .frame(width: 420)
                .blur(radius: 90)
                .offset(x: page == 0 ? 120 : page == 1 ? -140 : 60, y: page == 2 ? 260 : -200)
            Circle()
                .fill(Color(hex: 0xF5DDB2).opacity(0.5))
                .frame(width: 320)
                .blur(radius: 80)
                .offset(x: page == 1 ? 150 : -130, y: 220)
        }
        .animation(.easeInOut(duration: 1.1), value: page)
    }
}

// MARK: - Page 1: welcome

private struct WelcomePage: View {
    let designs: [CatalogDesign]
    @State private var front = 0
    @State private var flipped = false
    private let timer = Timer.publish(every: 2.8, on: .main, in: .common).autoconnect()

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Spacer(minLength: 0)
            ZStack {
                if designs.count >= 3 {
                    RemoteCardArt(url: designs[(front + 1) % designs.count].thumbURL)
                        .frame(width: 230)
                        .rotationEffect(.degrees(-11))
                        .offset(x: -58, y: 18)
                        .floating(amplitude: 5, period: 5.2, phase: 1)
                        .appearIn(delay: 0.25, distance: 60)
                    RemoteCardArt(url: designs[(front + 2) % designs.count].thumbURL)
                        .frame(width: 230)
                        .rotationEffect(.degrees(10))
                        .offset(x: 58, y: 22)
                        .floating(amplitude: 5, period: 4.6, phase: 2.2)
                        .appearIn(delay: 0.35, distance: 60)
                    RemoteCardArt(url: designs[front].thumbURL)
                        .frame(width: 262)
                        .shine()
                        .rotation3DEffect(.degrees(flipped ? 180 : 0), axis: (x: 0, y: 1, z: 0), perspective: 0.45)
                        .floating(amplitude: 7, period: 4)
                        .appearIn(delay: 0.15, distance: 80)
                        .id(front)
                        .transition(.asymmetric(insertion: .scale(scale: 0.9).combined(with: .opacity),
                                                removal: .opacity))
                } else {
                    CardArt(image: nil).frame(width: 262).shine()
                }
            }
            .frame(maxWidth: .infinity, minHeight: 250)
            .tilt()
            Spacer(minLength: 0)

            BrandHeadline(lead: L("Change how your card looks"), highlight: L("in Apple Wallet."), size: 34)
                .appearIn(delay: 0.45)
            Text(L("Pick one of 500+ designs or your own photo and put it on your card right here on your iPhone. No computer, no cable."))
                .font(.body)
                .foregroundStyle(CardMuseBrand.muted)
                .appearIn(delay: 0.6)
            Spacer(minLength: 8)
        }
        .padding(.horizontal, 24)
        .onReceive(timer) { _ in
            guard designs.count >= 3 else { return }
            withAnimation(.spring(response: 0.6, dampingFraction: 0.8)) { front = (front + 1) % designs.count }
        }
    }
}

// MARK: - Page 2: how it works with a live before/after card

private struct StepsPage: View {
    let designs: [CatalogDesign]
    let active: Bool
    @State private var showDesign = false
    private let timer = Timer.publish(every: 2.2, on: .main, in: .common).autoconnect()

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            Spacer(minLength: 0)
            ZStack {
                PlainBankCard()
                    .opacity(showDesign ? 0 : 1)
                    .rotation3DEffect(.degrees(showDesign ? -90 : 0), axis: (x: 0, y: 1, z: 0), perspective: 0.5)
                RemoteCardArt(url: designs.dropFirst(3).first?.thumbURL ?? designs.first?.thumbURL)
                    .shine(period: 2.6)
                    .opacity(showDesign ? 1 : 0)
                    .rotation3DEffect(.degrees(showDesign ? 0 : 90), axis: (x: 0, y: 1, z: 0), perspective: 0.5)
            }
            .frame(width: 250)
            .frame(maxWidth: .infinity)
            .overlay(alignment: .bottomTrailing) {
                Text(showDesign ? L("After") : L("Before"))
                    .font(.caption.weight(.bold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 10).padding(.vertical, 5)
                    .background(showDesign ? CardMuseBrand.accent : CardMuseBrand.ink, in: Capsule())
                    .offset(x: -40, y: 12)
                    .contentTransition(.opacity)
            }

            if active {
                BrandHeadline(lead: L("Three steps."), highlight: L("About a minute."), size: 30)
                    .appearIn(delay: 0.05)
                VStack(spacing: 10) {
                    StepRow(number: 1, title: L("Pick a design"), detail: L("Browse the studio, open a design you bought, or choose a photo."))
                        .appearIn(delay: 0.15)
                    StepRow(number: 2, title: L("Choose your card"), detail: L("CardMuse shows the payment cards in your Apple Wallet."))
                        .appearIn(delay: 0.25)
                    StepRow(number: 3, title: L("Apply"), detail: L("Reopen Wallet and your card has the new look. Restore the original any time."))
                        .appearIn(delay: 0.35)
                }
                Label(L("Only the picture changes. Your card, bank and Apple Pay stay the same."), systemImage: "lock.shield")
                    .font(.footnote)
                    .foregroundStyle(CardMuseBrand.muted)
                    .appearIn(delay: 0.5)
            }
            Spacer(minLength: 6)
        }
        .padding(.horizontal, 24)
        .onReceive(timer) { _ in
            guard active else { return }
            withAnimation(.spring(response: 0.7, dampingFraction: 0.8)) { showDesign.toggle() }
        }
    }
}

/// A neutral "before" card: plain gradient with a chip, no real bank branding.
struct PlainBankCard: View {
    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width
            ZStack(alignment: .topLeading) {
                LinearGradient(colors: [Color(hex: 0x3A3F4B), Color(hex: 0x1D2129)], startPoint: .topLeading, endPoint: .bottomTrailing)
                RoundedRectangle(cornerRadius: w * 0.02)
                    .fill(LinearGradient(colors: [Color(hex: 0xE8D7A6), Color(hex: 0xB89B5E)], startPoint: .top, endPoint: .bottom))
                    .frame(width: w * 0.13, height: w * 0.1)
                    .offset(x: w * 0.08, y: geo.size.height * 0.36)
                Text(L("Your bank card"))
                    .font(.system(size: w * 0.055, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.85))
                    .offset(x: w * 0.08, y: geo.size.height * 0.1)
            }
            .clipShape(RoundedRectangle(cornerRadius: w * 0.05, style: .continuous))
        }
        .aspectRatio(1536.0 / 969.0, contentMode: .fit)
        .shadow(color: .black.opacity(0.18), radius: 12, y: 8)
    }
}

private struct StepRow: View {
    let number: Int
    let title: String
    let detail: String
    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            Text("\(number)")
                .font(.system(size: 15, weight: .bold))
                .foregroundStyle(.white)
                .frame(width: 30, height: 30)
                .background(CardMuseBrand.accent, in: Circle())
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(.headline).foregroundStyle(CardMuseBrand.ink)
                Text(detail).font(.subheadline).foregroundStyle(CardMuseBrand.muted)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .padding(14)
        .background(CardMuseBrand.surface.opacity(0.9), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }
}

// MARK: - Page 3: activate

private struct ActivatePage: View {
    @EnvironmentObject var model: AppModel
    var onDone: () -> Void
    var isGuide: Bool

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                if model.hasCode {
                    // Already activated (reopened guide, or a reinstall with a saved
                    // code): show what's unlocked instead of asking for a code again.
                    ActivatedSummary(isGuide: isGuide, onDone: onDone)
                } else {
                    ZStack {
                        Circle().fill(CardMuseBrand.accentSoft).frame(width: 84, height: 84)
                        Image(systemName: "key.fill").font(.system(size: 34, weight: .semibold)).foregroundStyle(CardMuseBrand.accent)
                            .rotationEffect(.degrees(-20))
                    }
                    .padding(.top, 28)
                    .appearIn()
                    BrandHeadline(lead: L("Activate"), highlight: L("CardMuse."), size: 32).appearIn(delay: 0.1)
                    Text(L("Paste the access code from your cardmuse.app order email. Codes bought for Mac or Windows work here too."))
                        .foregroundStyle(CardMuseBrand.muted)
                        .appearIn(delay: 0.2)
                    // Activation plays the app-wide reveal; no local callback needed.
                    AccessCodeForm().appearIn(delay: 0.3)
                    Button(L("Explore designs first"), action: onDone)
                        .buttonStyle(SecondaryButtonStyle())
                        .appearIn(delay: 0.4)
                }
            }
            .padding(.horizontal, 24)
            .padding(.bottom, 24)
        }
        .scrollDismissesKeyboard(.interactively)
    }
}

/// Shown on the guide's last page when a code is already active: the current
/// plan and, for a design pack, the designs it unlocked.
struct ActivatedSummary: View {
    @EnvironmentObject var model: AppModel
    var isGuide: Bool
    var onDone: () -> Void

    /// The page this sits on already has this much horizontal padding; the
    /// designs row cancels it so the cards scroll to the screen edges.
    private let pageInset: CGFloat = 24

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack(spacing: 12) {
                ZStack {
                    Circle().fill(CardMuseBrand.positiveSoft).frame(width: 56, height: 56)
                    Image(systemName: "checkmark.seal.fill").font(.system(size: 26)).foregroundStyle(CardMuseBrand.positive)
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text(L("You're activated")).font(.title3.bold()).foregroundStyle(CardMuseBrand.ink)
                    Text(model.scopeLabel).font(.subheadline).foregroundStyle(CardMuseBrand.muted)
                }
            }
            .padding(.top, 24)
            .appearIn()

            planVisual.appearIn(delay: 0.12)

            Surface {
                HStack(spacing: 12) {
                    SectionTitle(text: L("Access code"))
                    Spacer(minLength: 8)
                    Text(model.maskedCode)
                        .font(.system(.callout, design: .monospaced))
                        .foregroundStyle(CardMuseBrand.ink)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                }
                .padding(.horizontal, 16)
                .frame(minHeight: 52)
            }
            .appearIn(delay: 0.2)

            VStack(alignment: .leading, spacing: 10) {
                SectionTitle(text: L("What next"))
                NextStepRow(number: 1, title: L("Open Cards"), detail: L("Your Wallet cards are listed there."))
                NextStepRow(number: 2, title: L("Pick a design"), detail: L("Your designs sit at the top, or use your own photo."))
                NextStepRow(number: 3, title: L("Apply"), detail: L("Reopen Wallet to see the new look."))
            }
            .appearIn(delay: 0.28)

            Button(isGuide ? L("Got it") : L("Start designing"), action: onDone)
                .buttonStyle(PrimaryButtonStyle())
                .padding(.top, 4)
                .appearIn(delay: 0.38)
        }
    }

    @ViewBuilder private var planVisual: some View {
        switch model.plan {
        case .pack(let designs) where designs.count > 1:
            // Full-bleed row: the first card lines up with the text, the rest
            // scroll out to the screen edges. No background, so no band shows.
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 12) {
                    ForEach(designs) { design in
                        PackCard(design: design, code: model.accessCode).frame(width: 170)
                    }
                }
                .padding(.horizontal, pageInset)
                .padding(.top, 12)
                .padding(.bottom, 24)
            }
            .padding(.horizontal, -pageInset)
            .padding(.top, -8)
            .padding(.bottom, -10)
        case .pack(let designs):
            if let design = designs.first {
                PackCard(design: design, code: model.accessCode).frame(maxWidth: 230)
            }
        case .fullAccess, .timed:
            HStack(spacing: 10) {
                Image(systemName: "square.grid.2x2.fill").foregroundStyle(CardMuseBrand.accent)
                Text(L("Every design in the Studio is yours."))
                    .font(.subheadline.weight(.medium)).foregroundStyle(CardMuseBrand.ink)
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(CardMuseBrand.accentSoft, in: RoundedRectangle(cornerRadius: CardMuseBrand.radius, style: .continuous))
        case .unknown:
            EmptyView()
        }
    }
}

/// Compact numbered row for the "What next" block of `ActivatedSummary`.
private struct NextStepRow: View {
    let number: Int
    let title: String
    let detail: String
    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Text("\(number)")
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(.white)
                .frame(width: 26, height: 26)
                .background(CardMuseBrand.accent, in: Circle())
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.subheadline.weight(.semibold)).foregroundStyle(CardMuseBrand.ink)
                Text(detail).font(.footnote).foregroundStyle(CardMuseBrand.muted)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .padding(12)
        .background(CardMuseBrand.surface.opacity(0.9), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }
}

// MARK: - Code entry (shared)

/// Code entry used by onboarding, the Access tab and Apply.
struct AccessCodeForm: View {
    @EnvironmentObject var model: AppModel
    var onActivated: () -> Void = {}
    @State private var code = ""
    @State private var shake = 0
    @FocusState private var focused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            TextField("CM-L-XXXXXX-XXXXXX-XXXXXX-XXXXXX", text: $code)
                // The whole 32-character code fits on one line on every iPhone width.
                .font(.system(size: 14.5, weight: .medium, design: .monospaced))
                .minimumScaleFactor(0.8)
                .textInputAutocapitalization(.characters)
                .autocorrectionDisabled()
                .focused($focused)
                .submitLabel(.go)
                .onSubmit(submit)
                .onChange(of: code) { _ in if model.accessMessage != nil && !model.isChecking { model.accessMessage = nil } }
                .padding(.horizontal, 14)
                .frame(minHeight: 54)
                .background(CardMuseBrand.surface, in: RoundedRectangle(cornerRadius: CardMuseBrand.radius, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: CardMuseBrand.radius, style: .continuous)
                    .strokeBorder(focused ? CardMuseBrand.accent : CardMuseBrand.line, lineWidth: focused ? 1.5 : 1))
                .modifier(ShakeEffect(shakes: CGFloat(shake)))
                .animation(.easeOut(duration: 0.15), value: focused)
            HStack {
                Button {
                    guard !model.isChecking else { return }
                    guard let pasted = UIPasteboard.general.string, !pasted.isEmpty else {
                        model.accessMessage = L("Nothing to paste. Copy the code from your order email first.")
                        return
                    }
                    code = AccessClient.normalize(pasted) ?? pasted.trimmingCharacters(in: .whitespacesAndNewlines)
                    submit()
                } label: { Label(L("Paste code"), systemImage: "doc.on.clipboard") }
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(CardMuseBrand.accentHover)
                    .disabled(model.isChecking)
                Spacer()
                Link(destination: URL(string: "https://cardmuse.app/#pricing")!) {
                    Label(L("Get a code"), systemImage: "arrow.up.right")
                }
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(CardMuseBrand.accentHover)
            }
            if let message = model.accessMessage {
                StatusMessage(text: message, isError: true)
                    .transition(.move(edge: .top).combined(with: .opacity))
            }
            Button(L("Activate"), action: submit)
                .buttonStyle(PrimaryButtonStyle(isLoading: model.isChecking))
                .disabled(code.isEmpty || model.isChecking)
        }
        .animation(.spring(response: 0.4, dampingFraction: 0.8), value: model.accessMessage)
        #if DEBUG
        // `-cm.code TEXT` types and submits a code (Simulator checks only).
        .onAppear {
            if let test = UserDefaults.standard.string(forKey: "cm.code"), code.isEmpty { code = test; submit() }
        }
        #endif
    }

    private func submit() {
        guard !model.isChecking else { return }
        focused = false
        if let clean = AccessClient.normalize(code), clean != code { code = clean }
        Task {
            if await model.activate(code) {
                UINotificationFeedbackGenerator().notificationOccurred(.success)
                onActivated()
            } else {
                UINotificationFeedbackGenerator().notificationOccurred(.error)
                withAnimation(.linear(duration: 0.4)) { shake += 1 }
            }
        }
    }
}

struct ShakeEffect: GeometryEffect {
    var shakes: CGFloat
    var animatableData: CGFloat {
        get { shakes }
        set { shakes = newValue }
    }
    func effectValue(size: CGSize) -> ProjectionTransform {
        ProjectionTransform(CGAffineTransform(translationX: 8 * sin(shakes * .pi * 6), y: 0))
    }
}

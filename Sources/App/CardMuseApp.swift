// SPDX-License-Identifier: GPL-3.0-only
import SwiftUI

@main
struct CardMuseApp: App {
    @StateObject private var store = CardStore.shared
    @StateObject private var model = AppModel.shared
    @StateObject private var catalog = CatalogStore.shared

    init() {
        let tab = UITabBarAppearance()
        tab.configureWithOpaqueBackground()
        // Dynamic so the bar follows light / dark like the rest of the app.
        tab.backgroundColor = UIColor { $0.userInterfaceStyle == .dark ? UIColor(hex: 0x15151A) : UIColor(hex: 0xF5F4EF) }
        UITabBar.appearance().standardAppearance = tab
        UITabBar.appearance().scrollEdgeAppearance = tab
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .animation(.easeInOut(duration: 0.45), value: model.onboardingDone)
                .environmentObject(store)
                .environmentObject(model)
                .environmentObject(catalog)
                .tint(CardMuseBrand.accentHover)
                .onAppear {
                    Hotd0g.installLogger()
                    store.scanCards()
                    // Re-check the saved code quietly; the remembered plan is shown meanwhile.
                    Task { await model.refresh() }
                }
        }
    }
}

struct RootView: View {
    @EnvironmentObject var model: AppModel
    @EnvironmentObject var store: CardStore
    @Environment(\.scenePhase) private var scenePhase
    // Launch argument `-cm.tab N` opens a tab directly (used for screenshots).
    @State private var tab = UserDefaults.standard.integer(forKey: "cm.tab")
    @State private var splash = !UserDefaults.standard.bool(forKey: "cm.nosplash")

    var body: some View {
        ZStack {
            if model.onboardingDone {
                TabView(selection: $tab) {
                    CardsView().tabItem { Label(L("Cards"), systemImage: "creditcard") }.tag(0)
                    StudioView().tabItem { Label(L("Studio"), systemImage: "square.grid.2x2") }.tag(1)
                    AccountView().tabItem { Label(L("Access"), systemImage: "key") }.tag(2)
                }
                .tint(CardMuseBrand.accentHover)
                .onChange(of: tab) { _ in UISelectionFeedbackGenerator().selectionChanged() }
                .transition(.opacity.combined(with: .scale(scale: 1.03)))
            } else {
                OnboardingView()
                    .transition(.opacity)
            }
            Color.clear
                #if DEBUG
                .onAppear {
                    if let r = UserDefaults.standard.string(forKey: "cm.reveal") { model.debugActivate(r, reveal: true) }
                    else if let a = UserDefaults.standard.string(forKey: "cm.active") { model.debugActivate(a, reveal: false) }
                }
                #endif
                .allowsHitTesting(false)
            if splash {
                SplashView { withAnimation(.easeInOut(duration: 0.5)) { splash = false } }
                    .transition(.opacity)
                    .zIndex(10)
            }
        }
        // The activation reveal plays over everything, from whichever screen the
        // code was entered. Dismissing it also completes onboarding if it was open.
        .fullScreenCover(item: $model.reveal) { reveal in
            ActivationRevealView(reveal: reveal) {
                model.reveal = nil
                if !model.onboardingDone {
                    withAnimation(.easeInOut(duration: 0.45)) { model.onboardingDone = true }
                }
            }
            .environmentObject(model)
            .environmentObject(CatalogStore.shared)
        }
        // Coming back from Apple Wallet (a card just added, or Wallet reopened
        // after an apply) re-reads the cards, so a new card appears on its own.
        .onChange(of: scenePhase) { phase in
            if phase == .active, model.onboardingDone { store.scanCards() }
        }
    }
}

/// Brand intro: the peel mark springs in, the wordmark follows, then it lifts away.
struct SplashView: View {
    var onDone: () -> Void
    @State private var mark = false
    @State private var word = false
    @State private var lift = false

    var body: some View {
        ZStack {
            CardMuseBrand.paper.ignoresSafeArea()
            Circle()
                .fill(CardMuseBrand.accent.opacity(0.16))
                .frame(width: 360)
                .blur(radius: 70)
                .scaleEffect(mark ? 1.2 : 0.4)
            VStack(spacing: 18) {
                Image("cardmuse-symbol")
                    .resizable().scaledToFit()
                    .frame(width: 96)
                    .rotationEffect(.degrees(mark ? 0 : -35))
                    .scaleEffect(mark ? 1 : 0.3)
                    .opacity(mark ? 1 : 0)
                Image("cardmuse-logo")
                    .resizable().scaledToFit()
                    .frame(height: 30)
                    .opacity(word ? 1 : 0)
                    .offset(y: word ? 0 : 12)
            }
            .scaleEffect(lift ? 1.08 : 1)
            .opacity(lift ? 0 : 1)
        }
        .onAppear {
            withAnimation(.spring(response: 0.6, dampingFraction: 0.6)) { mark = true }
            withAnimation(.easeOut(duration: 0.45).delay(0.35)) { word = true }
            withAnimation(.easeIn(duration: 0.35).delay(1.15)) { lift = true }
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.45) { onDone() }
            UIImpactFeedbackGenerator(style: .soft).impactOccurred(intensity: 0.6)
        }
    }
}

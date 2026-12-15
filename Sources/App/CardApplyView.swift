// SPDX-License-Identifier: GPL-3.0-only
import SwiftUI

/// Position the design on the card, check access online, then write it to Wallet.
struct CardApplyView: View {
    let card: WalletCard
    let design: PendingDesign
    var embedded = false

    @EnvironmentObject var model: AppModel
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL

    @State private var zoom: CGFloat = 1
    @State private var zoomStart: CGFloat = 1
    @State private var offset: CGSize = .zero
    @State private var dragStart: CGSize = .zero
    @State private var viewport: CGSize = .zero
    @State private var phase: Phase = .editing
    @State private var message: String?
    @State private var needsCode = false

    enum Phase { case editing, applying, done }
    private let aspect: CGFloat = 1536.0 / 969.0

    var body: some View {
        if embedded {
            content
        } else {
            NavigationStack {
                content.toolbar {
                    ToolbarItem(placement: .cancellationAction) { Button(L("Close")) { dismiss() } }
                }
            }
            .tint(CardMuseBrand.accentHover)
        }
    }

    private var content: some View {
        VStack(spacing: 18) {
            if phase == .done { success } else { editor }
        }
        .padding(20)
        .frame(maxHeight: .infinity, alignment: .top)
        .background(CardMuseBrand.paper.ignoresSafeArea())
        .overlay { if phase == .done { ConfettiBurst().ignoresSafeArea() } }
        .navigationTitle(design.name)
        .navigationBarTitleDisplayMode(.inline)
        // Entering the code continues straight into the apply that asked for it.
        .sheet(isPresented: $needsCode, onDismiss: {
            if model.hasCode, phase == .editing { Task { await apply() } }
        }) { ActivateSheet() }
    }

    // MARK: Editor

    private var editor: some View {
        VStack(spacing: 18) {
            GeometryReader { geo in
                let size = CGSize(width: geo.size.width, height: geo.size.width / aspect)
                Image(uiImage: design.image)
                    .resizable()
                    .aspectRatio(contentMode: .fill)
                    .frame(width: size.width * zoom, height: size.height * zoom)
                    .offset(offset)
                    .frame(width: size.width, height: size.height)
                    .clipShape(RoundedRectangle(cornerRadius: size.width * 0.05, style: .continuous))
                    .shadow(color: .black.opacity(0.18), radius: 14, y: 8)
                    .gesture(DragGesture()
                        .onChanged { value in
                            guard !design.exact else { return }
                            offset = CGSize(width: dragStart.width + value.translation.width,
                                            height: dragStart.height + value.translation.height)
                        }
                        .onEnded { _ in dragStart = offset }
                        .simultaneously(with: MagnificationGesture()
                            .onChanged { value in
                                guard !design.exact else { return }
                                zoom = min(3, max(1, zoomStart * value))
                            }
                            .onEnded { _ in zoomStart = zoom }))
                    .onTapGesture(count: 2) {
                        guard !design.exact else { return }
                        UIImpactFeedbackGenerator(style: .light).impactOccurred()
                        withAnimation(.spring(response: 0.4, dampingFraction: 0.8)) {
                            zoom = 1; zoomStart = 1; offset = .zero; dragStart = .zero
                        }
                    }
                    .onAppear { viewport = size }
                    .onChange(of: geo.size) { new in viewport = CGSize(width: new.width, height: new.width / aspect) }
            }
            .aspectRatio(aspect, contentMode: .fit)

            if design.exact {
                Label(L("Applied exactly as purchased"), systemImage: "checkmark.seal")
                    .font(.footnote).foregroundStyle(CardMuseBrand.muted)
            } else {
                HStack(spacing: 12) {
                    Image(systemName: "minus.magnifyingglass").foregroundStyle(CardMuseBrand.muted)
                    Slider(value: $zoom, in: 1...3) { editing in if !editing { zoomStart = zoom } }.tint(CardMuseBrand.accent)
                    Image(systemName: "plus.magnifyingglass").foregroundStyle(CardMuseBrand.muted)
                }
                Text(L("Drag and pinch to position. Double-tap to reset."))
                    .font(.footnote).foregroundStyle(CardMuseBrand.muted)
            }

            if let message { StatusMessage(text: message, isError: true) }

            Spacer(minLength: 0)

            Button(L("Apply to ") + card.label) { Task { await apply() } }
                .buttonStyle(PrimaryButtonStyle(isLoading: phase == .applying))
                .disabled(phase == .applying)
            Button(L("Restore original design")) { restore() }
                .buttonStyle(SecondaryButtonStyle())
                .disabled(phase == .applying)
        }
    }

    // MARK: Success

    private var success: some View {
        VStack(spacing: 20) {
            Spacer(minLength: 0)
            CardArt(image: design.image)
                .shine(period: 2.4)
                .floating(amplitude: 5, period: 4)
                .tilt()
                .padding(.horizontal, 12)
                .appearIn(distance: 60)
            Image(systemName: "checkmark.circle.fill").font(.system(size: 44)).foregroundStyle(CardMuseBrand.positive)
                .appearIn(delay: 0.2)
            BrandHeadline(lead: L("Done."), highlight: L("Your card has a new look."), size: 24)
                .multilineTextAlignment(.center)
                .appearIn(delay: 0.3)
            Text(L("Close Wallet completely (swipe it away), then open it again to see the new design."))
                .font(.subheadline).foregroundStyle(CardMuseBrand.muted).multilineTextAlignment(.center)
                .appearIn(delay: 0.4)
            Spacer(minLength: 0)
            Button(L("Open Wallet")) { openURL(URL(string: "shoebox://")!) }
                .buttonStyle(PrimaryButtonStyle())
            Button(L("Done")) { dismiss() }
                .buttonStyle(SecondaryButtonStyle())
        }
    }

    // MARK: Actions

    private func apply() async {
        message = nil
        let state = PlatformSupport.probe()
        guard state.isSupported else { message = PlatformSupport.message(for: state); return }
        guard let code = model.accessCode else { needsCode = true; return }

        phase = .applying
        do {
            _ = try await AccessClient.authorize(code: code, artwork: design.source)
            let output = CGSize(width: 1536, height: 969)
            let rendered = design.exact
                ? Skins.cropAndRender(design.image, zoom: 1, offset: .zero, viewportSize: output, outputSize: output)
                : Skins.cropAndRender(Skins.fixedOrientation(design.image), zoom: zoom, offset: offset,
                                      viewportSize: viewport == .zero ? output : viewport, outputSize: output)
            guard let png = rendered else { throw CardError.renderFailed }
            try CardStore.shared.applySkin(card: card, pngData: png)
            AppliedLog.record(card.id, design: design.name)
            await AccessClient.recordApplied(code: code, artwork: design.source)
            UINotificationFeedbackGenerator().notificationOccurred(.success)
            withAnimation(.spring(response: 0.4)) { phase = .done }
            CardStore.shared.scanCards()
        } catch {
            phase = .editing
            message = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
            UINotificationFeedbackGenerator().notificationOccurred(.error)
        }
    }

    private func restore() {
        message = nil
        do {
            try CardStore.shared.restoreOriginals(card: card)
            CardStore.shared.scanCards()
            UINotificationFeedbackGenerator().notificationOccurred(.success)
            dismiss()
        } catch {
            message = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
        }
    }
}

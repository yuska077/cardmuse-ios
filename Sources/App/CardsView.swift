// SPDX-License-Identifier: GPL-3.0-only
import SwiftUI

/// The first screen: the designs on the saved code, a place for your own
/// picture, then the payment cards found in Apple Wallet.
struct CardsView: View {
    @EnvironmentObject var store: CardStore
    @EnvironmentObject var model: AppModel
    /// A Wallet card whose design is being chosen (per-card picker).
    @State private var picking: WalletCard?
    /// A design chosen first (shelf or own photo); the sheet asks which card.
    @State private var chosen: PendingDesign?
    @State private var notice: String?

    private let inset: CGFloat = 20

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    BrandHeadline(lead: L("Your cards."), highlight: L("Your design."), size: 28)
                        .padding(.top, 4)
                        .padding(.horizontal, inset)

                    if let message = PlatformSupport.message(for: store.support) {
                        StatusMessage(text: message, isError: true)
                            .padding(.horizontal, inset)
                    }
                    if !model.hasCode {
                        ActivateNudge()
                            .padding(.horizontal, inset)
                            .appearIn(delay: 0.05, distance: 20)
                    }
                    if let notice {
                        StatusMessage(text: notice, isError: false)
                            .padding(.horizontal, inset)
                            .transition(.move(edge: .top).combined(with: .opacity))
                    }

                    // Edge to edge: the row scrolls to the screen edges while its
                    // cards start at the same inset as everything else.
                    PurchasedShelf(inset: inset) { pending in chosen = pending }

                    OwnPhotoTile { pending in chosen = pending }
                        .padding(.horizontal, inset)
                        .appearIn(delay: 0.1, distance: 20)

                    cardsSection
                        .padding(.horizontal, inset)
                }
                .padding(.bottom, 90)
            }
            .refreshable { await store.scanCardsAsync() }
            .background(CardMuseBrand.paper.ignoresSafeArea())
            .navigationBarTitleDisplayMode(.inline)
            .brandNavigation()
            .toolbar {
                ToolbarItem(placement: .principal) {
                    Image("cardmuse-logo").resizable().scaledToFit().frame(height: 24)
                        .accessibilityLabel(CardMuseBrand.name)
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button { store.scanCards() } label: { Image(systemName: "arrow.clockwise") }
                        .disabled(store.isScanning)
                }
            }
            #if DEBUG
            // `-cm.pick YES` opens the picker for the first card (screenshots only).
            .onReceive(store.$cards) { cards in
                if UserDefaults.standard.bool(forKey: "cm.pick"), picking == nil, let first = cards.first { picking = first }
            }
            #endif
            .sheet(item: $picking) { card in
                DesignPickerView(card: card)
            }
            .sheet(item: $chosen, onDismiss: { store.scanCards() }) { design in
                CardChooserSheet(design: design)
            }
        }
        .tint(CardMuseBrand.accentHover)
        .animation(.spring(response: 0.4, dampingFraction: 0.85), value: notice)
    }

    // MARK: Wallet cards

    private var cardsSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline) {
                SectionTitle(text: L("Your cards"))
                Spacer()
                if !store.cards.isEmpty {
                    Text(L("Tap a card to change it"))
                        .font(.caption).foregroundStyle(CardMuseBrand.muted)
                }
            }

            if store.cards.isEmpty {
                if store.isScanning {
                    ScanningView()
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 28)
                } else {
                    EmptyWalletView()
                }
            }

            ForEach(Array(store.cards.enumerated()), id: \.element.id) { index, card in
                Button { picking = card } label: { WalletCardTile(card: card) }
                    .buttonStyle(PressScale())
                    .contextMenu {
                        Button { picking = card } label: { Label(L("Change design"), systemImage: "paintbrush") }
                        if card.appliedAt != nil {
                            Button(role: .destructive) { restore(card) } label: {
                                Label(L("Restore original design"), systemImage: "arrow.uturn.backward")
                            }
                        }
                    }
                    // Only the first few rows stagger; the rest appear together.
                    .appearIn(delay: 0.14 + 0.06 * Double(min(index, 5)), distance: 24)
            }
        }
    }

    private func restore(_ card: WalletCard) {
        do {
            try store.restoreOriginals(card: card)
            UINotificationFeedbackGenerator().notificationOccurred(.success)
            notice = L("Original design restored. Reopen Wallet to see it.")
            store.scanCards()
        } catch {
            notice = (error as? LocalizedError)?.errorDescription
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 4) { notice = nil }
    }
}

/// One Wallet card as a compact row: its current face on the left, name and
/// the action on the right, so several cards fit under the shelf.
private struct WalletCardTile: View {
    let card: WalletCard
    var body: some View {
        HStack(spacing: 14) {
            // No finger tilt here: a drag on a list tile must scroll the list.
            CardArt(image: card.thumbnailPNG.flatMap(UIImage.init(data:)))
                .frame(width: 148)
                .shine()
                .overlay(alignment: .topLeading) {
                    if card.appliedAt != nil {
                        Label(L("CardMuse"), systemImage: "sparkles")
                            .font(.system(size: 10, weight: .bold))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 7).padding(.vertical, 3)
                            .background(CardMuseBrand.accent, in: Capsule())
                            .padding(6)
                    }
                }

            VStack(alignment: .leading, spacing: 4) {
                Text(card.displayName)
                    .font(.headline)
                    .foregroundStyle(CardMuseBrand.ink)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
                if !card.subtitle.isEmpty {
                    Text(card.subtitle)
                        .font(.caption)
                        .foregroundStyle(CardMuseBrand.muted)
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)
                }
                Spacer(minLength: 6)
                HStack(spacing: 4) {
                    Text(L("Change design"))
                        .font(.subheadline.weight(.semibold))
                    Image(systemName: "chevron.right").font(.caption.weight(.bold))
                }
                .foregroundStyle(CardMuseBrand.accentHover)
            }
            .padding(.vertical, 2)

            Spacer(minLength: 0)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(CardMuseBrand.surface, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(CardMuseBrand.line.opacity(0.7), lineWidth: 1))
        .contentShape(Rectangle())
    }
}

private struct ActivateNudge: View {
    @EnvironmentObject var model: AppModel
    @State private var showing = false
    var body: some View {
        Button { showing = true } label: {
            HStack(spacing: 12) {
                ZStack {
                    RoundedRectangle(cornerRadius: 12, style: .continuous).fill(CardMuseBrand.surface)
                    Image(systemName: "key.fill").font(.system(size: 18, weight: .semibold))
                        .foregroundStyle(CardMuseBrand.accent)
                }
                .frame(width: 42, height: 42)
                VStack(alignment: .leading, spacing: 2) {
                    Text(L("Add your access code")).font(.subheadline.weight(.semibold)).foregroundStyle(CardMuseBrand.ink)
                    Text(L("Needed to apply designs. Codes from cardmuse.app work here."))
                        .font(.caption).foregroundStyle(CardMuseBrand.muted)
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right").font(.caption.weight(.bold)).foregroundStyle(CardMuseBrand.accentHover)
            }
            .padding(14)
            .background(CardMuseBrand.accentSoft, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        }
        .buttonStyle(PressScale())
        .sheet(isPresented: $showing) { ActivateSheet() }
    }
}

struct ActivateSheet: View {
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    BrandHeadline(lead: L("Enter your"), highlight: L("access code."), size: 26)
                    Text(L("You'll find it in your cardmuse.app order email. It starts with CM-L-."))
                        .foregroundStyle(CardMuseBrand.muted)
                    AccessCodeForm { dismiss() }
                }
                .padding(20)
            }
            .background(CardMuseBrand.paper.ignoresSafeArea())
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button(L("Close")) { dismiss() } } }
        }
        .presentationDetents([.medium, .large])
        .tint(CardMuseBrand.accentHover)
    }
}

private struct EmptyWalletView: View {
    var body: some View {
        VStack(spacing: 12) {
            Image(systemName: "wallet.pass").font(.system(size: 40)).foregroundStyle(CardMuseBrand.muted)
            Text(L("No payment cards found")).font(.headline).foregroundStyle(CardMuseBrand.ink)
            Text(L("Add a card to Apple Wallet, then pull down to refresh."))
                .font(.subheadline).foregroundStyle(CardMuseBrand.muted).multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 32)
        .padding(.horizontal, 16)
        .background(CardMuseBrand.surface, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(CardMuseBrand.line.opacity(0.7), lineWidth: 1))
    }
}

/// Shown while Wallet is being read for the first time.
private struct ScanningView: View {
    var body: some View {
        VStack(spacing: 14) {
            PlainBankCard().frame(width: 180).floating(amplitude: 4, period: 2.4)
            HStack(spacing: 8) {
                ProgressView().controlSize(.small)
                Text(L("Reading your Wallet…")).font(.subheadline.weight(.medium)).foregroundStyle(CardMuseBrand.muted)
            }
        }
        .transition(.opacity)
    }
}

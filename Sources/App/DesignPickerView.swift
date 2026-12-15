// SPDX-License-Identifier: GPL-3.0-only
import SwiftUI

/// Choose what goes on one Wallet card. Everything is on one scroll, in the
/// order people look for it: the designs bought with the code (as pictures),
/// your own photo, then the Studio catalogue.
struct DesignPickerView: View {
    let card: WalletCard
    @EnvironmentObject var model: AppModel
    @Environment(\.dismiss) private var dismiss
    @State private var pending: PendingDesign?
    @State private var busy = false
    @State private var error: String?
    @State private var showActivate = false

    var body: some View {
        NavigationStack {
            VStack(spacing: 12) {
                HStack(spacing: 14) {
                    CardArt(image: card.thumbnailPNG.flatMap(UIImage.init(data:))).frame(width: 84)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(card.label).font(.headline).foregroundStyle(CardMuseBrand.ink).lineLimit(1)
                        Text(L("Choose a new design")).font(.subheadline).foregroundStyle(CardMuseBrand.muted)
                    }
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, 20)

                if let error {
                    StatusMessage(text: error, isError: true)
                        .padding(.horizontal, 20)
                        .transition(.move(edge: .top).combined(with: .opacity))
                }

                StudioGrid(header: { sources }, onPick: { design in
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    Task { await loadStudio(design) }
                })
            }
            .padding(.top, 8)
            .background(CardMuseBrand.paper.ignoresSafeArea())
            .animation(.spring(response: 0.4, dampingFraction: 0.85), value: error)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button(L("Close")) { dismiss() } } }
            .overlay {
                if busy {
                    ProgressView()
                        .controlSize(.large)
                        .padding(22)
                        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                        .transition(.opacity)
                }
            }
            .navigationDestination(isPresented: Binding(get: { pending != nil }, set: { if !$0 { pending = nil } })) {
                if let design = pending { CardApplyView(card: card, design: design, embedded: true) }
            }
            .sheet(isPresented: $showActivate) { ActivateSheet() }
            .task { await model.refresh() }
        }
        .tint(CardMuseBrand.accentHover)
    }

    // MARK: Sources above the catalogue

    /// Scrolls with the grid: bought designs, own photo, the code nudge when
    /// there is no code yet, then the Studio heading.
    private var sources: some View {
        VStack(alignment: .leading, spacing: 18) {
            if !model.packDesigns.isEmpty {
                PurchasedShelf(inset: 20) { pending = $0 }
                    .appearIn(delay: 0.05)
            }

            OwnPhotoTile { pending = $0 }
                .padding(.horizontal, 20)
                .appearIn(delay: 0.12)

            if !model.hasCode {
                activateRow
                    .padding(.horizontal, 20)
                    .appearIn(delay: 0.18)
            }

            VStack(alignment: .leading, spacing: 4) {
                SectionTitle(text: L("Studio"))
                if model.studioLocked {
                    Text(L("Studio designs need Full Access. Your pack designs are above."))
                        .font(.caption)
                        .foregroundStyle(CardMuseBrand.muted)
                }
            }
            .padding(.horizontal, 20)
            .padding(.top, 2)
            .appearIn(delay: 0.22)
        }
        .padding(.top, 4)
    }

    private var activateRow: some View {
        Button { showActivate = true } label: {
            HStack(spacing: 12) {
                Image(systemName: "key.fill").foregroundStyle(CardMuseBrand.accent)
                VStack(alignment: .leading, spacing: 2) {
                    Text(L("Add your access code"))
                        .font(.subheadline.weight(.semibold)).foregroundStyle(CardMuseBrand.ink)
                    Text(L("Needed to apply a design. Your bought designs show up here."))
                        .font(.caption).foregroundStyle(CardMuseBrand.muted)
                        .multilineTextAlignment(.leading)
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right").font(.caption.weight(.bold)).foregroundStyle(CardMuseBrand.muted)
            }
            .padding(14)
            .background(CardMuseBrand.accentSoft, in: RoundedRectangle(cornerRadius: CardMuseBrand.radius, style: .continuous))
        }
        .buttonStyle(PressScale())
    }

    // MARK: Loading a Studio design

    private func loadStudio(_ design: CatalogDesign) async {
        guard !busy else { return }
        error = nil
        withAnimation(.easeOut(duration: 0.15)) { busy = true }
        defer { withAnimation(.easeOut(duration: 0.15)) { busy = false } }
        do {
            let data = try await CatalogStore.artwork(for: design)
            guard let image = UIImage(data: data) else { throw CardError.invalidImage }
            pending = PendingDesign(name: design.name, image: image, source: data, exact: false)
        } catch {
            self.error = (error as? LocalizedError)?.errorDescription ?? L("Couldn't load this design. Check your connection.")
        }
    }
}

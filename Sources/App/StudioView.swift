// SPDX-License-Identifier: GPL-3.0-only
import SwiftUI

extension AppModel {
    /// The saved code is a design pack: Studio designs outside it need Full Access.
    /// (An unchecked code is not treated as a pack, so nothing is mislabelled.)
    var studioLocked: Bool {
        if case .pack = plan { return true }
        return false
    }
}

/// Searchable grid of cardmuse.app designs. `onPick` receives the tapped design.
/// `header` scrolls together with the grid and sits above the search field; it
/// sets its own side padding, so a shelf inside it can run edge to edge.
struct StudioGrid<Header: View>: View {
    @EnvironmentObject var catalog: CatalogStore
    @EnvironmentObject var model: AppModel
    @State private var category = "All"
    @State private var query = ""
    private let header: Header
    private let onPick: (CatalogDesign) -> Void

    init(@ViewBuilder header: () -> Header, onPick: @escaping (CatalogDesign) -> Void) {
        self.header = header()
        self.onPick = onPick
    }

    private var filtered: [CatalogDesign] {
        catalog.designs.filter { design in
            (category == "All" || design.category == category) &&
            (query.isEmpty || design.name.localizedCaseInsensitiveContains(query) || design.category.localizedCaseInsensitiveContains(query))
        }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                header

                HStack(spacing: 8) {
                    Image(systemName: "magnifyingglass").foregroundStyle(CardMuseBrand.muted)
                    TextField(L("Search designs"), text: $query).autocorrectionDisabled()
                    if !query.isEmpty {
                        Button { query = "" } label: {
                            Image(systemName: "xmark.circle.fill").foregroundStyle(CardMuseBrand.muted.opacity(0.6))
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(L("Clear search"))
                    }
                }
                .padding(.horizontal, 14).frame(height: 44)
                .background(CardMuseBrand.surface, in: RoundedRectangle(cornerRadius: CardMuseBrand.radius, style: .continuous))
                .padding(.horizontal, 20)

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(["All"] + catalog.categories, id: \.self) { item in
                            Button { withAnimation(.easeOut(duration: 0.15)) { category = item } } label: {
                                Text(item == "All" ? L("All") : item)
                                    .font(.subheadline.weight(.semibold))
                                    .padding(.horizontal, 14).frame(height: 34)
                                    .foregroundStyle(category == item ? CardMuseBrand.paper : CardMuseBrand.ink)
                                    .background(category == item ? CardMuseBrand.ink : CardMuseBrand.surface, in: Capsule())
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.horizontal, 20)
                }

                if catalog.isLoading && catalog.designs.isEmpty {
                    ProgressView().frame(maxWidth: .infinity).padding(.top, 40)
                } else if let error = catalog.error {
                    StatusMessage(text: error, isError: true).padding(.horizontal, 20)
                } else {
                    LazyVGrid(columns: [GridItem(.flexible(), spacing: 14), GridItem(.flexible(), spacing: 14)], spacing: 18) {
                        ForEach(filtered) { design in
                            Button { onPick(design) } label: {
                                VStack(alignment: .leading, spacing: 8) {
                                    RemoteCardArt(url: design.thumbURL)
                                        .overlay(alignment: .topTrailing) {
                                            if model.studioLocked {
                                                Image(systemName: "lock.fill")
                                                    .font(.system(size: 10, weight: .bold))
                                                    .foregroundStyle(.white)
                                                    .frame(width: 22, height: 22)
                                                    .background(.black.opacity(0.45), in: Circle())
                                                    .padding(6)
                                                    .accessibilityLabel(L("Needs Full Access"))
                                            }
                                        }
                                    Text(design.name)
                                        .font(.caption.weight(.medium))
                                        .foregroundStyle(CardMuseBrand.ink)
                                        .lineLimit(2, reservesSpace: true)
                                        .multilineTextAlignment(.leading)
                                }
                            }
                            .buttonStyle(PressScale())
                        }
                    }
                    .animation(.spring(response: 0.45, dampingFraction: 0.85), value: category)
                    .padding(.horizontal, 20)
                    if filtered.isEmpty {
                        Text(L("No designs match your search."))
                            .foregroundStyle(CardMuseBrand.muted)
                            .frame(maxWidth: .infinity)
                            .padding(.top, 30)
                    }
                }
            }
            .padding(.bottom, 90)
        }
        .scrollDismissesKeyboard(.immediately)
        .task { await catalog.load() }
    }
}

extension StudioGrid where Header == EmptyView {
    init(onPick: @escaping (CatalogDesign) -> Void) {
        self.init(header: { EmptyView() }, onPick: onPick)
    }
}

/// Studio tab: your own designs first (bought ones and your photo), then the
/// catalogue; tapping a catalogue design opens a full preview.
struct StudioView: View {
    @EnvironmentObject var model: AppModel
    @State private var preview: CatalogDesign?
    @State private var chosen: PendingDesign?

    var body: some View {
        NavigationStack {
            StudioGrid(header: {
                VStack(alignment: .leading, spacing: 18) {
                    BrandHeadline(lead: L("Design"), highlight: L("studio."), size: 28)
                        .padding(.horizontal, 20)
                        .padding(.top, 4)
                    if !model.packDesigns.isEmpty {
                        PurchasedShelf(inset: 20) { chosen = $0 }
                            .appearIn(delay: 0.05)
                    }
                    OwnPhotoTile { chosen = $0 }
                        .padding(.horizontal, 20)
                        .appearIn(delay: 0.12)
                    VStack(alignment: .leading, spacing: 4) {
                        SectionTitle(text: L("All designs"))
                        if model.studioLocked {
                            Text(L("Studio designs need Full Access. Your pack designs are above."))
                                .font(.caption)
                                .foregroundStyle(CardMuseBrand.muted)
                        }
                    }
                    .padding(.horizontal, 20)
                    .padding(.top, 2)
                    .appearIn(delay: 0.18)
                }
            }, onPick: { design in
                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                preview = design
            })
            .background(CardMuseBrand.paper.ignoresSafeArea())
            .navigationBarTitleDisplayMode(.inline)
            .brandNavigation()
            .toolbar {
                ToolbarItem(placement: .principal) {
                    Image("cardmuse-logo").resizable().scaledToFit().frame(height: 24)
                        .accessibilityLabel(CardMuseBrand.name)
                }
            }
            .sheet(item: $preview) { design in DesignPreviewSheet(design: design) }
            .sheet(item: $chosen) { design in CardChooserSheet(design: design) }
            .onReceive(CatalogStore.shared.$designs) { designs in
                // `-cm.preview YES` opens the first design (screenshots only).
                if UserDefaults.standard.bool(forKey: "cm.preview"), preview == nil, let first = designs.first { preview = first }
            }
        }
        .tint(CardMuseBrand.accentHover)
    }
}

/// Big, tiltable look at one design on a dark Wallet-like stage, then pick the card.
struct DesignPreviewSheet: View {
    let design: CatalogDesign
    @EnvironmentObject var store: CardStore
    @EnvironmentObject var model: AppModel
    @Environment(\.dismiss) private var dismiss
    @State private var target: WalletCard?
    @State private var full: UIImage?
    @State private var data: Data?
    @State private var pending: PendingDesign?
    @State private var error: String?
    @State private var loading = false

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                ZStack {
                    LinearGradient(colors: [Color(hex: 0x1B1C21), Color(hex: 0x0E0F12)], startPoint: .top, endPoint: .bottom)
                    Circle().fill(CardMuseBrand.accent.opacity(0.22)).frame(width: 300).blur(radius: 80).offset(y: 40)
                    // The thumbnail shows at once; the full artwork fades in on top,
                    // so the card never blinks when it swaps in.
                    ZStack {
                        RemoteCardArt(url: design.thumbURL)
                        if let full {
                            CardArt(image: full).transition(.opacity)
                        }
                    }
                    .animation(.easeInOut(duration: 0.35), value: full != nil)
                    .shine()
                    .floating(amplitude: 6, period: 4.2)
                    .tilt()
                    .padding(.horizontal, 34)
                    .appearIn(distance: 40)
                }
                .frame(height: 330)
                .overlay(alignment: .topLeading) {
                    ClosePill { dismiss() }
                        .padding(.leading, 16)
                        .padding(.top, 54)
                }

                ScrollView {
                    VStack(alignment: .leading, spacing: 18) {
                        VStack(alignment: .leading, spacing: 4) {
                            SectionTitle(text: design.category)
                            Text(design.name).font(.title2.bold()).foregroundStyle(CardMuseBrand.ink)
                        }
                        .appearIn(delay: 0.05)

                        if model.studioLocked {
                            packNote.appearIn(delay: 0.1)
                        }

                        if store.cards.isEmpty {
                            noCardsNote.appearIn(delay: 0.15)
                        } else {
                            VStack(alignment: .leading, spacing: 10) {
                                SectionTitle(text: L("Put it on"))
                                ScrollView(.horizontal, showsIndicators: false) {
                                    HStack(spacing: 12) {
                                        ForEach(store.cards) { card in
                                            Button { withAnimation(.spring(response: 0.3)) { target = card } } label: {
                                                VStack(spacing: 6) {
                                                    CardArt(image: card.thumbnailPNG.flatMap(UIImage.init(data:)))
                                                        .frame(width: 110)
                                                        .overlay(RoundedRectangle(cornerRadius: 7, style: .continuous)
                                                            .strokeBorder(target?.id == card.id ? CardMuseBrand.accent : .clear, lineWidth: 3)
                                                            .padding(-4))
                                                    Text(card.label).font(.caption.weight(.medium)).lineLimit(1)
                                                        .foregroundStyle(CardMuseBrand.ink).frame(width: 110)
                                                }
                                                .padding(.vertical, 6)
                                            }
                                            .buttonStyle(PressScale())
                                        }
                                    }
                                    .padding(.horizontal, 4)
                                }
                            }
                            .appearIn(delay: 0.15)
                        }

                        if let error { StatusMessage(text: error, isError: true) }

                        Button(target.map { L("Use on ") + $0.label } ?? L("Choose a card")) { Task { await use() } }
                            .buttonStyle(PrimaryButtonStyle(isLoading: loading))
                            .disabled(target == nil || loading)
                            .appearIn(delay: 0.2)
                    }
                    .padding(20)
                }
                .background(CardMuseBrand.paper)
            }
            .ignoresSafeArea(edges: .top)
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(.hidden, for: .navigationBar)
            .navigationDestination(isPresented: Binding(get: { pending != nil }, set: { if !$0 { pending = nil } })) {
                if let pending, let target { CardApplyView(card: target, design: pending, embedded: true) }
            }
            .task {
                if store.cards.count == 1 { target = store.cards[0] }
                if let bytes = try? await CatalogStore.artwork(for: design), let image = UIImage(data: bytes) {
                    data = bytes
                    withAnimation(.easeInOut(duration: 0.3)) { full = image }
                }
            }
        }
        .tint(CardMuseBrand.accentHover)
    }

    /// Calm, neutral note for pack codes: the design can be looked at, and the
    /// way to get it is one tap away. The server still has the final word on Apply.
    private var packNote: some View {
        Surface {
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: "lock.fill")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(CardMuseBrand.muted)
                    .frame(width: 32, height: 32)
                    .background(CardMuseBrand.paper, in: Circle())
                VStack(alignment: .leading, spacing: 8) {
                    Text(L("This design isn't in your pack. Studio designs need Full Access."))
                        .font(.callout)
                        .foregroundStyle(CardMuseBrand.ink)
                        .fixedSize(horizontal: false, vertical: true)
                    Link(destination: URL(string: "https://cardmuse.app/#pricing")!) {
                        Label(L("Get Full Access"), systemImage: "arrow.up.right")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(CardMuseBrand.accentHover)
                    }
                }
                Spacer(minLength: 0)
            }
            .padding(14)
        }
    }

    private var noCardsNote: some View {
        Surface {
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: "wallet.pass")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(CardMuseBrand.muted)
                    .frame(width: 32, height: 32)
                    .background(CardMuseBrand.paper, in: Circle())
                VStack(alignment: .leading, spacing: 4) {
                    Text(L("No payment cards found in Apple Wallet."))
                        .font(.callout.weight(.medium))
                        .foregroundStyle(CardMuseBrand.ink)
                    Text(L("Add a card to Wallet, then come back to put this design on it."))
                        .font(.caption)
                        .foregroundStyle(CardMuseBrand.muted)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
            }
            .padding(14)
        }
    }

    private func use() async {
        error = nil
        loading = true
        defer { loading = false }
        do {
            let bytes: Data
            if let data { bytes = data } else { bytes = try await CatalogStore.artwork(for: design) }
            guard let image = UIImage(data: bytes) else { throw CardError.invalidImage }
            pending = PendingDesign(name: design.name, image: image, source: bytes, exact: false)
        } catch {
            self.error = L("Couldn't download this design. Check your connection.")
        }
    }
}

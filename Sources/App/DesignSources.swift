// SPDX-License-Identifier: GPL-3.0-only
//  Shared building blocks for "where does the design come from":
//  the designs on the saved code, the user's own picture, and the step that
//  asks which Wallet card a chosen design goes on. Used by Cards, Studio and
//  the per-card picker so the three places behave the same.
import SwiftUI
import PhotosUI
import UniformTypeIdentifiers

/// A design ready to apply: the displayed image plus the exact source bytes
/// that are checked against the access code (purchased designs must match).
struct PendingDesign: Identifiable, Hashable {
    let id = UUID()
    let name: String
    let image: UIImage
    let source: Data
    /// Purchased designs are applied exactly as bought (no crop).
    let exact: Bool

    static func == (lhs: PendingDesign, rhs: PendingDesign) -> Bool { lhs.id == rhs.id }
    func hash(into hasher: inout Hasher) { hasher.combine(id) }
}

// MARK: - Purchased artwork (memory + disk cache)

/// The artwork of designs bought with the saved code. Kept in memory and in
/// Caches, so the shelf shows pictures at once on every launch after the first.
actor PurchasedArtwork {
    static let shared = PurchasedArtwork()
    private var memory: [String: Data] = [:]
    private var images: [String: UIImage] = [:]

    /// A synchronous view of decoded artwork, so a card that is re-rendered shows
    /// its picture on the very first frame instead of flashing an empty state.
    private static let liveImages = NSCache<NSString, UIImage>()
    nonisolated static func cached(_ hash: String) -> UIImage? { liveImages.object(forKey: hash as NSString) }
    nonisolated private static func store(_ image: UIImage, _ hash: String) { liveImages.setObject(image, forKey: hash as NSString) }

    private var folder: URL {
        FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("purchased", isDirectory: true)
    }

    /// Exact bytes of a purchased design (hash-checked), from cache or the server.
    func data(code: String, hash: String) async throws -> Data {
        if let hit = memory[hash] { return hit }
        let file = folder.appendingPathComponent(hash + ".png")
        if let disk = try? Data(contentsOf: file), DeviceIdentity.sha256Hex(disk) == hash {
            memory[hash] = disk
            return disk
        }
        let fresh = try await AccessClient.purchasedArtwork(code: code, hash: hash)
        memory[hash] = fresh
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try? fresh.write(to: file, options: .atomic)
        return fresh
    }

    /// Decoded picture for shelves and the reveal; nil when it can't be loaded.
    func image(code: String, hash: String) async -> UIImage? {
        if let hit = images[hash] { return hit }
        if let live = Self.cached(hash) { images[hash] = live; return live }
        guard let data = try? await data(code: code, hash: hash), let image = UIImage(data: data) else { return nil }
        images[hash] = image
        Self.store(image, hash)
        return image
    }

    #if DEBUG
    /// Simulator screenshots only: stand-in artwork for the demo pack.
    func seed(hash: String, data: Data) { memory[hash] = data; if let img = UIImage(data: data) { images[hash] = img; Self.store(img, hash) } }
    #endif

    func clear() {
        memory.removeAll()
        images.removeAll()
        Self.liveImages.removeAllObjects()
        try? FileManager.default.removeItem(at: folder)
    }
}

extension PendingDesign {
    /// A purchased design, applied exactly as bought.
    static func purchased(_ design: PurchasedDesign, code: String) async throws -> PendingDesign {
        let data = try await PurchasedArtwork.shared.data(code: code, hash: design.artwork_sha256)
        guard let image = UIImage(data: data) else { throw CardError.invalidImage }
        return PendingDesign(name: design.name, image: image, source: data, exact: true)
    }
}

// MARK: - "Your designs" shelf

/// The designs on the saved code as large pictures in one row. Renders nothing
/// when the code has no purchased designs (Full Access, or no code).
struct PurchasedShelf: View {
    @EnvironmentObject var model: AppModel
    var title: String = L("Your designs")
    var cardWidth: CGFloat = 172
    /// Horizontal inset of the row, so cards line up with the screen's content
    /// while the row itself scrolls edge to edge.
    var inset: CGFloat = 20
    var onPick: (PendingDesign) -> Void

    @State private var loading: String?
    @State private var error: String?

    var body: some View {
        if !model.packDesigns.isEmpty {
            VStack(alignment: .leading, spacing: 4) {
                HStack(alignment: .firstTextBaseline) {
                    SectionTitle(text: title)
                    Spacer()
                    Text(L("Included with your code"))
                        .font(.caption).foregroundStyle(CardMuseBrand.muted)
                }
                .padding(.horizontal, inset)

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 12) {
                        ForEach(Array(model.packDesigns.enumerated()), id: \.element.id) { index, design in
                            Button { pick(design) } label: {
                                PackCard(design: design, code: model.accessCode)
                                    .frame(width: cardWidth)
                                    .overlay {
                                        if loading == design.id {
                                            ProgressView().tint(.white)
                                                .frame(maxWidth: .infinity, maxHeight: .infinity)
                                                .background(.black.opacity(0.35), in: RoundedRectangle(cornerRadius: cardWidth * 0.05, style: .continuous))
                                        }
                                    }
                            }
                            .buttonStyle(PressScale())
                            .disabled(loading != nil)
                            .appearIn(delay: 0.06 * Double(index), distance: 24)
                        }
                    }
                    .padding(.horizontal, inset)
                    // Room for the cards' soft shadow, so the scroll view never cuts it into a visible band.
                    .padding(.top, 12)
                    .padding(.bottom, 24)
                }
                .padding(.top, -6)
                .padding(.bottom, -14)
                if let error {
                    StatusMessage(text: error, isError: true).padding(.horizontal, inset)
                }
            }
        }
    }

    private func pick(_ design: PurchasedDesign) {
        guard let code = model.accessCode else { return }
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        error = nil
        loading = design.id
        Task {
            defer { loading = nil }
            do { onPick(try await PendingDesign.purchased(design, code: code)) }
            catch { self.error = L("Couldn't load this design. Check your connection.") }
        }
    }
}

// MARK: - "Your own photo" tile

/// One clear place to bring your own picture: Photos or Files, no hidden tab.
struct OwnPhotoTile: View {
    var onPicked: (PendingDesign) -> Void

    @State private var photo: PhotosPickerItem?
    @State private var showFiles = false
    @State private var busy = false
    @State private var error: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 12) {
                ZStack {
                    RoundedRectangle(cornerRadius: 12, style: .continuous).fill(CardMuseBrand.accentSoft)
                    if busy { ProgressView() } else {
                        Image(systemName: "photo.badge.plus").font(.system(size: 20, weight: .semibold))
                            .foregroundStyle(CardMuseBrand.accent)
                    }
                }
                .frame(width: 46, height: 46)
                VStack(alignment: .leading, spacing: 2) {
                    Text(L("Your own design")).font(.headline).foregroundStyle(CardMuseBrand.ink)
                    Text(L("Any photo, or the PNG you made in the cardmuse.app editor."))
                        .font(.caption).foregroundStyle(CardMuseBrand.muted)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
            }
            HStack(spacing: 10) {
                PhotosPicker(selection: $photo, matching: .images) {
                    Label(L("Photos"), systemImage: "photo.on.rectangle")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .background(CardMuseBrand.accentHover, in: RoundedRectangle(cornerRadius: CardMuseBrand.radius, style: .continuous))
                }
                Button { showFiles = true } label: {
                    Label(L("Files"), systemImage: "folder")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(CardMuseBrand.ink)
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .background(CardMuseBrand.surfaceMuted, in: RoundedRectangle(cornerRadius: CardMuseBrand.radius, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: CardMuseBrand.radius, style: .continuous).strokeBorder(CardMuseBrand.line, lineWidth: 1))
                }
            }
            .disabled(busy)
            if let error { StatusMessage(text: error, isError: true) }
        }
        .padding(14)
        .background(CardMuseBrand.surface, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(CardMuseBrand.line.opacity(0.7), lineWidth: 1))
        .onChange(of: photo) { item in
            guard let item else { return }
            Task { await loadPhoto(item) }
        }
        .fileImporter(isPresented: $showFiles, allowedContentTypes: [.png, .jpeg, .heic, .webP]) { result in
            if case .success(let url) = result { loadFile(url) }
        }
    }

    private func loadPhoto(_ item: PhotosPickerItem) async {
        error = nil
        busy = true
        defer { busy = false; photo = nil }
        guard let data = try? await item.loadTransferable(type: Data.self), let image = UIImage(data: data) else {
            error = CardError.invalidImage.errorDescription
            return
        }
        onPicked(Self.pending(name: L("Your photo"), image: image, data: data))
    }

    private func loadFile(_ url: URL) {
        error = nil
        let ok = url.startAccessingSecurityScopedResource()
        defer { if ok { url.stopAccessingSecurityScopedResource() } }
        guard let data = try? Data(contentsOf: url), let image = UIImage(data: data) else {
            error = CardError.invalidImage.errorDescription
            return
        }
        onPicked(Self.pending(name: url.deletingPathExtension().lastPathComponent, image: image, data: data))
    }

    /// A 1536×969 picture (the size the site exports) is applied as-is, so a
    /// purchased PNG keeps its exact bytes; anything else can be positioned.
    private static func pending(name: String, image: UIImage, data: Data) -> PendingDesign {
        let exact = image.size.width * image.scale == 1536 && image.size.height * image.scale == 969
        return PendingDesign(name: name, image: exact ? image : Skins.fixedOrientation(image), source: data, exact: exact)
    }
}

// MARK: - Which card?

/// After a design is chosen somewhere that has no card yet (the Cards shelf,
/// Studio): pick the Wallet card, then position and apply. With a single card
/// in Wallet it goes straight to the apply screen.
struct CardChooserSheet: View {
    let design: PendingDesign
    @EnvironmentObject var store: CardStore
    @Environment(\.dismiss) private var dismiss
    @State private var target: WalletCard?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    CardArt(image: design.image)
                        .shine()
                        .padding(.horizontal, 30)
                        .padding(.top, 8)
                        .appearIn(distance: 30)
                    VStack(alignment: .leading, spacing: 4) {
                        SectionTitle(text: L("Put it on"))
                        Text(design.name).font(.title3.bold()).foregroundStyle(CardMuseBrand.ink)
                    }
                    if store.cards.isEmpty {
                        StatusMessage(text: L("No payment cards found in Apple Wallet."), isError: true)
                    }
                    ForEach(Array(store.cards.enumerated()), id: \.element.id) { index, card in
                        Button { target = card } label: {
                            HStack(spacing: 14) {
                                CardArt(image: card.thumbnailPNG.flatMap(UIImage.init(data:))).frame(width: 92)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(card.displayName).font(.headline).foregroundStyle(CardMuseBrand.ink)
                                    if !card.subtitle.isEmpty {
                                        Text(card.subtitle).font(.caption).foregroundStyle(CardMuseBrand.muted).lineLimit(1)
                                    }
                                }
                                Spacer(minLength: 0)
                                Image(systemName: "chevron.right").font(.caption.weight(.bold)).foregroundStyle(CardMuseBrand.accentHover)
                            }
                            .padding(12)
                            .background(CardMuseBrand.surface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                        }
                        .buttonStyle(PressScale())
                        .appearIn(delay: 0.08 + 0.06 * Double(index), distance: 20)
                    }
                }
                .padding(20)
            }
            .background(CardMuseBrand.paper.ignoresSafeArea())
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button(L("Close")) { dismiss() } } }
            .navigationDestination(isPresented: Binding(get: { target != nil }, set: { if !$0 { target = nil } })) {
                if let target { CardApplyView(card: target, design: design, embedded: true) }
            }
            .onAppear { if store.cards.count == 1, target == nil { target = store.cards[0] } }
        }
        .tint(CardMuseBrand.accentHover)
    }
}

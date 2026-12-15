// SPDX-License-Identifier: GPL-3.0-only
import Foundation
import UIKit
import SwiftUI

/// Manages Wallet card discovery, backup, and skin application via hotd0g.
/// Stripped down from Facet's CardStore — only Wallet card face, no status bar / icon theme / etc.
@MainActor
final class CardStore: ObservableObject {
    static let shared = CardStore()

    @Published var cards: [WalletCard] = []
    @Published var isScanning = false
    @Published var lastError: String?
    /// Platform / on-device-writer availability, shown by the UI.
    @Published var support: PlatformSupport.State = PlatformSupport.versionState

    private let cardsRoot = "/private/var/mobile/Library/Passes/Cards"

    // MARK: - Scan

    /// A single in-flight scan, so a pull-to-refresh can await the scan that a
    /// tap (or launch) already started instead of racing or being dropped.
    private var scanTask: Task<Void, Never>?

    /// Scans Wallet off the main thread so the UI never freezes.
    func scanCards() {
        Task { await scanCardsAsync() }
    }

    /// Awaitable scan: pull-to-refresh keeps its spinner until Wallet is read.
    func scanCardsAsync() async {
        #if DEBUG
        // `-cm.fakeCards YES`: stand-in Wallet cards for Simulator screenshots (nothing is written).
        if UserDefaults.standard.bool(forKey: "cm.fakeCards") {
            cards = [("ZEN.COM", "Mastercard", "4417", "ZEN CARD"), ("mKarta", "Visa", "0926", "MBANK CARD")].enumerated().map { index, item in
                WalletCard(id: "demo-\(index)", directory: "/dev/null/demo-\(index)", organization: item.0, title: item.0,
                           network: item.1, passType: "payment", suffix: item.2,
                           thumbnailPNG: Skins.thumbnail(fromImage: Skins.testImage(label: item.3)),
                           appliedAt: nil, artworkHash: "")
            }
            return
        }
        #endif
        if let scanTask { await scanTask.value; return }
        isScanning = true
        let root = cardsRoot
        let task = Task.detached(priority: .userInitiated) { Self.readCards(root: root) }
        scanTask = Task { [weak self] in
            let result = await task.value
            guard let self else { return }
            self.support = result.support
            withAnimation(.spring(response: 0.5, dampingFraction: 0.85)) { self.cards = result.cards }
            self.isScanning = false
            self.scanTask = nil
        }
        await scanTask?.value
    }

    nonisolated private static func readCards(root: String) -> (cards: [WalletCard], support: PlatformSupport.State) {
        if !Hotd0g.isUnsandboxed {
            _ = Hotd0g.connect()
            _ = Hotd0g.consumeSavedTokens()
        }
        let support = PlatformSupport.probe()
        var byKey: [String: WalletCard] = [:]
        var order: [String] = []
        for name in Hotd0g.listDirectory(root) {
            let dir = root + "/" + name
            guard let json = try? Hotd0g.readOptional(dir + "/pass.json") else { continue }
            let info = parsePassJSON(json)
            // Payment cards only. A card is shown when the pass is not a ticket /
            // coupon / loyalty card AND it either declares payment data or ships a
            // card-face artwork file (`cardBackgroundCombined*`) — so a new bank
            // card shows up even if its pass.json is sparse, while tickets stay out.
            let files = Hotd0g.listDirectory(dir)
            let hasCardFace = files.contains { $0.lowercased().hasPrefix("cardbackgroundcombined") }
            guard !info.nonPayment, info.isPayment || hasCardFace else { continue }
            let thumb = readPreviewArt(dir)
                .flatMap(Skins.image(fromArt:))
                .flatMap { Skins.thumbnail(fromImage: $0) }
            let customised = !Hotd0g.listDirectory(dir + "/.cardmuse-backup").isEmpty
            let card = WalletCard(id: name, directory: dir, organization: info.org, title: info.title,
                                  network: info.network, passType: info.passType, suffix: info.suffix, thumbnailPNG: thumb,
                                  appliedAt: customised ? (AppliedLog.date(name) ?? Date.distantPast) : nil,
                                  artworkHash: "")
            // Each Wallet pass is a real, separate card, so two cards of the same
            // bank must both appear. Collapse only a pass that Wallet genuinely
            // stored twice: same serial number AND same artwork. Without a serial
            // number, the pass directory name is unique, so nothing is collapsed.
            let key = info.serial.isEmpty ? "dir:" + name
                : "serial:" + info.serial.lowercased() + "|" + (thumb?.count ?? 0).description
            if byKey[key] == nil { byKey[key] = card; order.append(key) }
        }
        // Keep Wallet's own order; cards of the same bank stay next to each other.
        let cards = order.compactMap { byKey[$0] }
        return (cards, support)
    }

    // MARK: - Apply Skin

    /// Replaces only the artwork files the pass already ships (Facet parity).
    /// Wallet reads `cardBackgroundCombined@Nx.png` / `.pdf` (and `background*`,
    /// `strip*`, `diffuse*`) — not `thumbnail.png`. `Hotd0g.write` opens without
    /// O_CREAT, so writing a filename the pass doesn't contain fails with ENOENT
    /// (errno 2). We therefore render exactly the set present on disk.
    func applySkin(card: WalletCard, pngData: Data) throws {
        guard let image = UIImage(data: pngData) else {
            throw CardError.invalidImage
        }
        let normalized = Skins.fixedOrientation(image)
        let dir = card.directory

        let plan = Self.artPlan(in: dir, image: normalized)
        guard !plan.isEmpty else {
            throw CardError.noArtworkFiles
        }

        // Back up every original we are about to overwrite, and only continue
        // once the whole backup is in place. If any original can't be saved, we
        // stop before touching the card so Restore can always bring it back.
        try backupOriginals(card: card, names: plan.map { $0.0 })

        // Write in place — every target already exists. If any write or its
        // read-back fails, roll the card back to the files we already changed so
        // it is never left showing a half-applied design.
        var written: [String] = []
        do {
            for (name, data) in plan {
                let target = dir + "/" + name
                try Hotd0g.write(target, data)
                // Verify the bytes really landed (Facet does the same read-back).
                guard let back = try Hotd0g.readOptional(target), back == data else {
                    throw CardError.writeVerifyFailed(name)
                }
                written.append(name)
            }
        } catch {
            rollBack(dir: dir, names: written)
            throw error
        }

        // Facet parity: bust Wallet's rendered-face cache so it re-reads the art.
        invalidateCaches(card: card)
    }

    /// Restores the named files from this card's backup, used when an apply
    /// fails partway so the card returns to exactly how it looked before.
    private func rollBack(dir: String, names: [String]) {
        let backupDir = dir + "/.cardmuse-backup"
        for name in names {
            if let data = try? Hotd0g.readOptional(backupDir + "/" + name) {
                try? Hotd0g.write(dir + "/" + name, data)
            }
        }
    }

    /// Wallet caches the rendered front face in `<id>.cache` / `<id>.pkcache`
    /// (files FrontFace / Preview / PlaceHolder), siblings of the pass directory.
    /// Overwriting those with junk forces Wallet to re-render from the new
    /// artwork. Without this the card keeps showing the old face.
    private func invalidateCaches(card: WalletCard) {
        let parent = (card.directory as NSString).deletingLastPathComponent
        var baseID = card.id
        if baseID.hasSuffix(".pkpass") { baseID = String(baseID.dropLast(".pkpass".count)) }
        let junk = Data("corrupted".utf8)

        for ext in [".cache", ".pkcache"] {
            let cacheDir = parent + "/" + baseID + ext
            guard Hotd0g.fileExists(cacheDir) else { continue }
            for leaf in ["FrontFace", "Preview", "PlaceHolder"] {
                let target = cacheDir + "/" + leaf
                if Hotd0g.fileExists(target) {
                    try? Hotd0g.write(target, junk)
                }
            }
        }
    }

    // MARK: - Artwork plan (Facet parity)

    private enum ArtKind {
        case png(CGSize)
        case pdf
    }

    private static func artKind(for name: String) -> ArtKind? {
        let lower = name.lowercased()
        guard lower.hasSuffix(".png") || lower.hasSuffix(".pdf") else { return nil }
        let stems = ["cardbackgroundcombined", "background", "diffuse", "strip"]
        guard stems.contains(where: { lower.hasPrefix($0) }) else { return nil }
        if lower.hasSuffix(".pdf") { return .pdf }
        if lower.contains("@3x") { return .png(CGSize(width: 1536, height: 969)) }
        if lower.contains("@2x") { return .png(CGSize(width: 1024, height: 646)) }
        return .png(CGSize(width: 512, height: 323))
    }

    private static func artPlan(in dir: String, image: UIImage) -> [(String, Data)] {
        var out: [(String, Data)] = []
        for name in Hotd0g.listDirectory(dir).sorted() {
            guard let kind = artKind(for: name) else { continue }
            switch kind {
            case .png(let size):
                if let data = Skins.png(from: image, size: size) {
                    out.append((name, data))
                }
            case .pdf:
                out.append((name, Skins.pdf(from: image)))
            }
        }
        return out
    }

    /// Preview art preference: the 2x combined face first, then any other art
    /// the pass ships, so the list shows the real card image.
    nonisolated private static let previewArtNames = [
        "cardBackgroundCombined@2x.png",
        "cardBackgroundCombined@3x.png",
        "cardBackgroundCombined.png",
        "cardBackgroundCombined.pdf",
        "background@2x.png", "background@3x.png", "background.png", "background.pdf",
        "strip@2x.png", "strip@3x.png", "strip.png", "strip.pdf",
        "diffuse@2x.png", "diffuse@3x.png", "diffuse.png",
    ]

    nonisolated private static func readPreviewArt(_ dir: String) -> Data? {
        let present = Set(Hotd0g.listDirectory(dir))
        for name in previewArtNames where present.contains(name) {
            if let data = try? Hotd0g.readOptional(dir + "/" + name) { return data }
        }
        return nil
    }

    // MARK: - Backup

    /// Saves the bank's original artwork once, before the first apply overwrites
    /// it. Later applies keep the first backup, so Restore always returns the
    /// real original. Throws if an original that exists on disk cannot be saved,
    /// so an apply never proceeds when the card could not be made restorable.
    private func backupOriginals(card: WalletCard, names: [String]) throws {
        let dir = card.directory
        let backupDir = dir + "/.cardmuse-backup"
        try Hotd0g.ensureDirectory(backupDir)
        let existing = Set(Hotd0g.listDirectory(backupDir))
        for name in names where !existing.contains(name) {
            // The file is part of the plan because it exists on disk; read it and
            // require the backup to be written before the apply may continue.
            guard let data = try Hotd0g.readOptional(dir + "/" + name) else { continue }
            try Hotd0g.writeCreating(backupDir + "/" + name, data)
        }
    }

    func restoreOriginals(card: WalletCard) throws {
        let backupDir = card.directory + "/.cardmuse-backup"
        let names = Hotd0g.listDirectory(backupDir)
        guard !names.isEmpty else { throw CardError.nothingToRestore }
        for name in names {
            if let data = try? Hotd0g.readOptional(backupDir + "/" + name) {
                try Hotd0g.writeCreating(card.directory + "/" + name, data)
            }
        }
        Hotd0g.removeDirectoryRecursive(backupDir)
        AppliedLog.clear(card.id)
        invalidateCaches(card: card)
    }

    // MARK: - Helpers

    nonisolated private static func parsePassJSON(_ data: Data) -> (org: String, title: String, network: String, passType: String, serial: String, suffix: String, isPayment: Bool, nonPayment: Bool) {
        guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return ("", "", "", "", "", "", false, false)
        }
        let org = json["organizationName"] as? String ?? ""
        let title = json["description"] as? String ?? ""
        let payment = json["paymentInformation"] as? [String: Any]
        var network = payment?["network"] as? String ?? ""
        if network.isEmpty,
           let primaryFields = json["primaryFields"] as? [[String: Any]],
           let label = primaryFields.first?["label"] as? String {
            network = label
        }
        let passType = json["passTypeIdentifier"] as? String ?? ""
        let serial = json["serialNumber"] as? String ?? ""
        let suffix = cardSuffix(json: json, payment: payment)

        // A Wallet pass is a ticket / coupon / loyalty card when it carries one
        // of these style keys; a payment card never does. Used to exclude those.
        let nonPayment = ["boardingPass", "eventTicket", "coupon", "storeCard", "ticket"].contains { json[$0] != nil }

        // Payment passes carry `paymentInformation`; also catch a payment
        // pass-type identifier or a `type` field mentioning payment, or any of
        // the account-suffix fields a bank card carries.
        let type = (json["type"] as? String)?.lowercased() ?? ""
        let paymentSignal = payment != nil
            || passType.lowercased().contains("payment")
            || type.contains("payment")
            || json["devicePrimaryAccountNumberSuffix"] != nil
            || json["primaryAccountNumberSuffix"] != nil

        return (org, title, network, passType, serial, suffix, paymentSignal && !nonPayment, nonPayment)
    }

    /// The card's last digits, shown so two cards of the same bank are told apart.
    /// Apple stores them under varying keys and formats ("•••• 1234", "..1234"),
    /// so we take any field whose value ends in four digits after bullets/dots/spaces.
    nonisolated private static func cardSuffix(json: [String: Any], payment: [String: Any]?) -> String {
        // This field, when present, is already the plain suffix.
        if let direct = payment?["primaryAccountNumberSuffix"] as? String {
            let digits = direct.filter(\.isNumber)
            if digits.count >= 4 { return String(digits.suffix(4)) }
        }
        let fieldGroups = ["primaryFields", "secondaryFields", "auxiliaryFields", "backFields", "headerFields"]
        for group in fieldGroups {
            guard let fields = json[group] as? [[String: Any]] else { continue }
            for field in fields {
                if let value = field["value"] as? String, let found = fourDigits(value) { return found }
            }
        }
        return ""
    }

    /// Returns the trailing four digits only when the value looks like a masked
    /// card number (so a date like "2027" or a balance is not mistaken for one).
    nonisolated private static func fourDigits(_ value: String) -> String? {
        let trimmed = value.trimmingCharacters(in: .whitespaces)
        // A masked card number carries bullets/stars/ellipsis or a run of dots
        // before its last digits. A plain number (a date, a balance) does not,
        // so it is never mistaken for a suffix.
        let masked = trimmed.contains("•") || trimmed.contains("·") || trimmed.contains("*") ||
            trimmed.contains("…") || trimmed.range(of: "\\.\\.+", options: .regularExpression) != nil
        guard masked else { return nil }
        let digits = trimmed.filter(\.isNumber)
        guard digits.count >= 4 else { return nil }
        return String(digits.suffix(4))
    }
}

enum CardError: LocalizedError {
    case invalidImage
    case renderFailed
    case noArtworkFiles
    case nothingToRestore
    case writeVerifyFailed(String)

    var errorDescription: String? {
        switch self {
        case .invalidImage: return L("Could not read the image. Try a different PNG.")
        case .renderFailed: return L("Could not render the card artwork. Try again.")
        case .nothingToRestore: return L("This card already shows its original design.")
        case .noArtworkFiles: return L("This card has only an icon/logo — there is no card-face file to replace.")
        case .writeVerifyFailed(let name): return L("Verification failed for ") + name
        }
    }
}

/// Remembers which design was applied to which card (shown on the card tile).
enum AppliedLog {
    private static let key = "applied.v1"
    private static var all: [String: [String: Any]] {
        get { UserDefaults.standard.dictionary(forKey: key) as? [String: [String: Any]] ?? [:] }
        set { UserDefaults.standard.set(newValue, forKey: key) }
    }
    static func record(_ cardID: String, design: String) {
        var map = all
        map[cardID] = ["design": design, "date": Date().timeIntervalSince1970]
        all = map
    }
    static func design(_ cardID: String) -> String? { all[cardID]?["design"] as? String }
    static func date(_ cardID: String) -> Date? {
        (all[cardID]?["date"] as? Double).map(Date.init(timeIntervalSince1970:))
    }
    static func clear(_ cardID: String) {
        var map = all
        map[cardID] = nil
        all = map
    }
}

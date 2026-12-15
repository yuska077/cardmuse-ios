// SPDX-License-Identifier: GPL-3.0-only
import Foundation
import SwiftUI

/// App-wide state: onboarding, the saved access code and purchased designs.
@MainActor
final class AppModel: ObservableObject {
    static let shared = AppModel()

    @Published var onboardingDone = UserDefaults.standard.bool(forKey: "onboarding.done.v1") {
        didSet { UserDefaults.standard.set(onboardingDone, forKey: "onboarding.done.v1") }
    }
    @Published private(set) var accessCode: String? = Keychain.read("access-code-v1")
    @Published var scope: String?
    @Published var purchased: [PurchasedDesign] = []
    @Published var accessExpiresAt: Date?

    /// What the code unlocks is remembered between launches, so the app opens
    /// already knowing the plan and its designs (no wrong label, no layout jump)
    /// and only re-checks it quietly in the background.
    private struct SavedState: Codable {
        var scope: String?
        var purchased: [PurchasedDesign]
        var expires: Double?
    }
    private static let stateKey = "access.state.v1"

    private init() {
        guard accessCode != nil,
              let data = UserDefaults.standard.data(forKey: Self.stateKey),
              let saved = try? JSONDecoder().decode(SavedState.self, from: data) else { return }
        scope = saved.scope
        purchased = saved.purchased
        accessExpiresAt = saved.expires.map(Date.init(timeIntervalSince1970:))
    }

    private func persist() {
        guard accessCode != nil else { UserDefaults.standard.removeObject(forKey: Self.stateKey); return }
        let saved = SavedState(scope: scope, purchased: purchased, expires: accessExpiresAt?.timeIntervalSince1970)
        if let data = try? JSONEncoder().encode(saved) { UserDefaults.standard.set(data, forKey: Self.stateKey) }
    }
    @Published var accessMessage: String?
    @Published var isChecking = false
    /// Set once, right after a code is accepted, to play the activation reveal.
    @Published var reveal: ActivationReveal?

    var hasCode: Bool { accessCode != nil }

    /// Which kind of access the saved code unlocks, for the reveal and the summary.
    var plan: AccessPlan {
        if scope == "single-design" { return .pack(purchased) }
        if scope == "unlimited" { return accessExpiresAt.map(AccessPlan.timed) ?? .fullAccess }
        return .unknown
    }

    /// Full Access or a 30-day pass: any Studio design can be applied.
    var ownsEverything: Bool {
        switch plan {
        case .fullAccess, .timed: return true
        case .pack, .unknown: return false
        }
    }

    /// The designs bought with the saved code (empty for Full Access).
    var packDesigns: [PurchasedDesign] {
        if case .pack(let designs) = plan { return designs }
        return []
    }

    var maskedCode: String {
        guard let code = accessCode else { return "" }
        guard code.count > 10 else { return code }
        return String(code.prefix(5)) + "•••" + String(code.suffix(6))
    }

    var scopeLabel: String {
        switch plan {
        case .fullAccess: return L("Full Access - every design")
        case .timed: return L("30-day pass - every design")
        case .pack(let designs):
            return designs.count > 1 ? L("Design pack - \(designs.count) designs") : L("Your purchased design")
        case .unknown: return L("Code saved")
        }
    }

    /// Saves a code after the server confirms it (purchased-designs lookup).
    func activate(_ raw: String) async -> Bool {
        guard let code = AccessClient.normalize(raw) else {
            accessMessage = AccessError.invalidFormat.errorDescription
            return false
        }
        isChecking = true
        defer { isChecking = false }
        do {
            let result = try await AccessClient.purchasedDesigns(code: code)
            let firstTime = accessCode != code
            Keychain.write("access-code-v1", code)
            accessCode = code
            scope = result.scope
            purchased = result.designs
            accessExpiresAt = result.accessExpiresAt
            accessMessage = nil
            persist()
            // Celebrate only a real activation, not a silent re-check of a saved code.
            if firstTime { reveal = ActivationReveal(plan: plan) }
            return true
        } catch {
            accessMessage = (error as? AccessError)?.errorDescription ?? error.localizedDescription
            return false
        }
    }

    func refresh() async {
        guard let code = accessCode else { return }
        if let result = try? await AccessClient.purchasedDesigns(code: code) {
            // Reassign only what actually changed, so an identical re-check never
            // re-renders the design shelves (which would look like a flicker).
            if scope != result.scope { scope = result.scope }
            if purchased != result.designs { purchased = result.designs }
            if accessExpiresAt != result.accessExpiresAt { accessExpiresAt = result.accessExpiresAt }
            persist()
        }
    }

    func signOut() {
        Keychain.delete("access-code-v1")
        accessCode = nil
        scope = nil
        purchased = []
        accessExpiresAt = nil
        persist()
        Task { await PurchasedArtwork.shared.clear() }
    }

    #if DEBUG
    /// Screenshot helper: fakes an activated state (and optionally the reveal)
    /// so the three plan looks can be captured in the Simulator. `-cm.reveal`
    /// plays the reveal; `-cm.active` just sets the state.
    func debugActivate(_ kind: String, reveal showReveal: Bool) {
        accessCode = "CM-L-DEMO01-DEMO02-DEMO03-DEMO04"
        switch kind {
        case "pack":
            scope = "single-design"
            purchased = [
                PurchasedDesign(name: "Your design", artwork_sha256: String(repeating: "a", count: 64), role: "chosen"),
                PurchasedDesign(name: "Gift design", artwork_sha256: String(repeating: "b", count: 64), role: "gift"),
                PurchasedDesign(name: "Mystery design", artwork_sha256: String(repeating: "c", count: 64), role: "mystery"),
            ]
            accessExpiresAt = nil
        case "timed":
            scope = "unlimited"; purchased = []; accessExpiresAt = Date().addingTimeInterval(30 * 86400)
        default:
            scope = "unlimited"; purchased = []; accessExpiresAt = nil
        }
        if kind == "pack" {
            // Stand-in pictures from the public catalogue so the demo pack is not grey.
            let demo = purchased
            purchased = []
            Task {
                await CatalogStore.shared.load()
                let picks = CatalogStore.shared.designs.filter { $0.category == "Metal & Banks" }.prefix(3)
                for (design, pick) in zip(demo, picks) {
                    if let data = try? await CatalogStore.artwork(for: pick) {
                        await PurchasedArtwork.shared.seed(hash: design.artwork_sha256, data: data)
                    }
                }
                purchased = demo
                if showReveal { reveal = ActivationReveal(plan: plan) }
            }
            return
        }
        if showReveal { reveal = ActivationReveal(plan: plan) }
    }
    #endif
}

/// What a saved code unlocks — drives the activation reveal and the summary.
enum AccessPlan: Equatable {
    /// A code is saved but the server has not been asked yet (first launch after an update).
    case unknown
    case fullAccess
    case timed(Date)
    case pack([PurchasedDesign])
}

/// A one-shot token that makes the app play the activation reveal.
struct ActivationReveal: Identifiable, Equatable {
    let id = UUID()
    let plan: AccessPlan
}

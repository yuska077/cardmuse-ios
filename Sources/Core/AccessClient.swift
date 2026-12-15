// SPDX-License-Identifier: GPL-3.0-only
//
//  AccessClient.swift
//  Same online access check as the Mac and Windows apps:
//  POST /api/app-authorization before every Apply, /api/app-design-applied
//  after a successful one, /api/app-designs + /api/app-design-artwork to
//  restore purchased designs. The code lives only in the Keychain and in the
//  POST body; responses are short-lived decisions, never offline licences.

import Foundation

struct AccessGrant {
    let scope: String              // "unlimited" | "single-design"
    let validUntil: Date
    let accessExpiresAt: Date?     // 30-day Full Access
    let applicationsRemaining: Int?
}

struct PurchasedDesign: Identifiable, Hashable, Codable {
    let name: String
    let artwork_sha256: String
    let role: String
    var id: String { artwork_sha256 }
}

enum AccessError: LocalizedError {
    case noCode
    case invalidFormat
    case denied(code: String, message: String)
    case rateLimited
    case unavailable
    case offline
    case badResponse

    var errorDescription: String? {
        switch self {
        case .noCode: return L("Enter your CardMuse access code to apply designs.")
        case .invalidFormat: return L("That doesn't look like a CardMuse access code. It starts with CM-L-.")
        case .denied(_, let message): return message
        case .rateLimited: return L("Too many attempts. Try again in a minute.")
        case .unavailable: return L("Could not check access. Reconnect and try again.")
        case .offline: return L("You're offline. Connect to the internet to apply designs.")
        case .badResponse: return L("Unexpected response from CardMuse. Try again.")
        }
    }

    var deniedCode: String? {
        if case .denied(let code, _) = self { return code }
        return nil
    }
}

enum AccessClient {
    static let base = URL(string: "https://cardmuse.app")!
    private static let codePattern = try! NSRegularExpression(
        pattern: "^(?:CM-[TL]-(?:[0-9A-HJKMNP-TV-Z]{6}-){3}[0-9A-HJKMNP-TV-Z]{6}|cs_(?:test|live)_[A-Za-z0-9]{10,240})$")

    /// Finds a code inside pasted text, e.g. a whole line copied from the order email.
    private static let embeddedPattern = try! NSRegularExpression(
        pattern: "(CM[\\s-]*[TL](?:[\\s-]*[0-9A-Z]{6}){4})|(cs_(?:test|live)_[A-Za-z0-9]{10,240})",
        options: [.caseInsensitive])

    /// Accepts pasted codes with stray spaces, lowercase or missing dashes, or surrounded by other text.
    static func normalize(_ raw: String) -> String? {
        if let direct = normalizeExact(raw) { return direct }
        let range = NSRange(raw.startIndex..., in: raw)
        for match in embeddedPattern.matches(in: raw, range: range) {
            if let r = Range(match.range, in: raw), let code = normalizeExact(String(raw[r])) { return code }
        }
        return nil
    }

    private static func normalizeExact(_ raw: String) -> String? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.hasPrefix("cs_") { return matches(trimmed) ? trimmed : nil }
        var body = trimmed.uppercased().filter { $0.isLetter || $0.isNumber }
        guard body.hasPrefix("CM"), body.count == 27 else { return matches(trimmed.uppercased()) ? trimmed.uppercased() : nil }
        body.removeFirst(2)
        let mode = body.removeFirst()
        // Codes never contain I, L or O; a hand-typed code with them meant 1, 1 and 0.
        body = String(body.map { ["O": "0", "I": "1", "L": "1"][$0] ?? $0 })
        let groups = stride(from: 0, to: 24, by: 6).map { i -> String in
            let start = body.index(body.startIndex, offsetBy: i)
            return String(body[start..<body.index(start, offsetBy: 6)])
        }
        let code = "CM-\(mode)-" + groups.joined(separator: "-")
        return matches(code) ? code : nil
    }

    private static func matches(_ s: String) -> Bool {
        codePattern.firstMatch(in: s, range: NSRange(s.startIndex..., in: s)) != nil
    }

    // MARK: - Authorization

    static func authorize(code: String, artwork: Data) async throws -> AccessGrant {
        let hash = DeviceIdentity.sha256Hex(artwork)
        let nonce = randomHex(16)
        let body: [String: String] = [
            "access_code": code, "artwork_sha256": hash, "nonce": nonce,
            "device_id": DeviceIdentity.deviceID,
        ]
        let json = try await post("/api/app-authorization", body)
        guard json["authorized"] as? Bool == true,
              json["nonce"] as? String == nonce,
              json["artwork_sha256"] as? String == hash,
              let scope = json["scope"] as? String,
              let until = json["valid_until"] as? Double else { throw AccessError.badResponse }
        return AccessGrant(
            scope: scope,
            validUntil: Date(timeIntervalSince1970: until),
            accessExpiresAt: (json["access_expires_at"] as? Double).map { Date(timeIntervalSince1970: $0) },
            applicationsRemaining: json["applications_remaining"] as? Int)
    }

    /// Records a successful apply so a single design is bound to this iPhone.
    static func recordApplied(code: String, artwork: Data) async {
        let body: [String: String] = [
            "access_code": code, "artwork_sha256": DeviceIdentity.sha256Hex(artwork),
            "nonce": randomHex(16), "device_id": DeviceIdentity.deviceID,
        ]
        _ = try? await post("/api/app-design-applied", body)
    }

    // MARK: - Purchased designs

    static func purchasedDesigns(code: String) async throws -> (scope: String, designs: [PurchasedDesign], accessExpiresAt: Date?) {
        let nonce = randomHex(16)
        let json = try await post("/api/app-designs", ["access_code": code, "nonce": nonce])
        guard json["verified"] as? Bool == true, json["nonce"] as? String == nonce,
              let scope = json["scope"] as? String,
              let raw = json["designs"],
              let data = try? JSONSerialization.data(withJSONObject: raw),
              let designs = try? JSONDecoder().decode([PurchasedDesign].self, from: data) else { throw AccessError.badResponse }
        // Present on a 30-day pass once the server advertises it; absent for Full Access.
        let expires = (json["access_expires_at"] as? Double).map { Date(timeIntervalSince1970: $0) }
        return (scope, designs, expires)
    }

    static func purchasedArtwork(code: String, hash: String) async throws -> Data {
        let data = try await request("/api/app-design-artwork",
                                     ["access_code": code, "artwork_sha256": hash],
                                     expectJSON: false)
        guard DeviceIdentity.sha256Hex(data) == hash else { throw AccessError.badResponse }
        return data
    }

    // MARK: - Transport

    private static func post(_ path: String, _ body: [String: String]) async throws -> [String: Any] {
        let data = try await request(path, body, expectJSON: true)
        guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { throw AccessError.badResponse }
        return json
    }

    /// Every paid code covers the Mac and Windows apps; the iPhone app is covered by either.
    /// "ios" is tried first. A server that does not know it yet (400) or a code sold for one
    /// computer only (platform_mismatch) moves on to the next platform, so the same codes work
    /// exactly as they do in the desktop apps. The platform that answered is remembered.
    private static let platforms = ["ios", "mac", "windows"]
    private static let platformKey = "access.platform.v1"

    private static func request(_ path: String, _ body: [String: String], expectJSON: Bool) async throws -> Data {
        let remembered = UserDefaults.standard.string(forKey: platformKey)
        var order = platforms
        if let remembered, let index = order.firstIndex(of: remembered), remembered != "ios" {
            // Keep asking for "ios" first so the app moves to it once the server supports it.
            order.remove(at: index); order.insert(remembered, at: 1)
        }
        var lastError: Error = AccessError.unavailable
        for platform in order {
            var attempt = body
            attempt["platform"] = platform
            do {
                let data = try await send(path, attempt, expectJSON: expectJSON)
                UserDefaults.standard.set(platform, forKey: platformKey)
                return data
            } catch PlatformRetry.next(let error) {
                lastError = error
                continue
            }
        }
        throw lastError
    }

    private enum PlatformRetry: Error { case next(Error) }

    private static func send(_ path: String, _ body: [String: String], expectJSON: Bool) async throws -> Data {
        var req = URLRequest(url: base.appendingPathComponent(path), timeoutInterval: 20)
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.setValue(expectJSON ? "application/json" : "image/png", forHTTPHeaderField: "Accept")
        req.setValue("CardMuse/iOS", forHTTPHeaderField: "User-Agent")
        req.httpBody = try JSONSerialization.data(withJSONObject: body)
        let data: Data, response: URLResponse
        do {
            (data, response) = try await URLSession.shared.data(for: req)
        } catch let error as URLError where [.notConnectedToInternet, .networkConnectionLost, .timedOut].contains(error.code) {
            throw AccessError.offline
        } catch {
            throw AccessError.unavailable
        }
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        switch status {
        case 200: return data
        case 429: throw AccessError.rateLimited
        case 400:
            // "ios" is unknown to a server that predates the iPhone app; for the desktop platforms a 400
            // means the code itself was refused (for example a test-mode code on the live site).
            if body["platform"] == "ios" { throw PlatformRetry.next(AccessError.unavailable) }
            throw AccessError.denied(code: "invalid", message: L("This code isn't valid. Check it and try again."))
        case 403, 404:
            let json = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
            let code = json?["error_code"] as? String ?? "denied"
            let message = json?["error"] as? String ?? L("Access denied.")
            let denied = AccessError.denied(code: code, message: friendly(code: code, fallback: message))
            if code == "platform_mismatch" { throw PlatformRetry.next(denied) }
            throw denied
        default: throw AccessError.unavailable
        }
    }

    private static func friendly(code: String, fallback: String) -> String {
        switch code {
        case "paid_access_required": return L("This code isn't active. Check it, or get access at cardmuse.app.")
        case "artwork_mismatch": return L("Your code covers a different design. Pick it under Purchased, or upgrade to Full Access.")
        case "access_expired": return L("Your 30-day Full Access has expired. Renew at cardmuse.app.")
        case "access_revoked": return L("This code was refunded or revoked.")
        case "platform_mismatch": return L("This code doesn't include the CardMuse apps. Contact support@cardmuse.app.")
        case "device_mismatch", "device_limit", "install_limit":
            // The server's message names the exact device count; keep it when present.
            return fallback.isEmpty ? L("This code is already active on another iPhone. Contact support@cardmuse.app to move it.") : fallback
        case "invalid", "invalid_code", "unknown_access":
            return L("This code wasn't found. Check it and try again.")
        default: return fallback
        }
    }

    static func randomHex(_ bytes: Int) -> String {
        var b = [UInt8](repeating: 0, count: bytes)
        _ = SecRandomCopyBytes(kSecRandomDefault, bytes, &b)
        return b.map { String(format: "%02x", $0) }.joined()
    }
}

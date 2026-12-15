// SPDX-License-Identifier: GPL-3.0-only
//
//  DeviceIdentity.swift
//  Opaque per-iPhone id sent to /api/app-authorization as `device_id`.
//
//  The Mac and Windows apps derive it from the iPhone UDID as
//  sha256("cardmuse-iphone-v1:" + UDID-without-separators, uppercased).
//  Using the same rule here keeps a purchased design bound to the same iPhone
//  whether it was applied from a computer or from the phone itself.
//  The UDID is read from the MobileGestalt cache (readable through the same
//  on-device writer used for Wallet). If it is unavailable, a random id stored
//  in the Keychain is used under a separate namespace.

import CryptoKit
import Foundation
import Security

enum DeviceIdentity {
    private static let gestaltCache =
        "/private/var/containers/Shared/SystemGroup/systemgroup.com.apple.mobilegestaltcache/Library/Caches/com.apple.MobileGestalt.plist"
    private static let udidPattern = try! NSRegularExpression(
        pattern: "^(?:[0-9A-Fa-f]{8}-[0-9A-Fa-f]{16}|[0-9A-Fa-f]{40})$")

    enum Source: String { case udid, keychain }

    private static var cached: (String, Source)?

    static var deviceID: String { resolve().0 }
    static var source: Source { resolve().1 }

    private static func resolve() -> (String, Source) {
        if let cached { return cached }
        let result: (String, Source)
        if let udid = readUDID() {
            let normalized = udid.uppercased().filter { $0.isLetter || $0.isNumber }
            result = (sha256Hex("cardmuse-iphone-v1:" + normalized), .udid)
        } else {
            result = (sha256Hex("cardmuse-iphone-local-v1:" + keychainID()), .keychain)
        }
        cached = result
        CardMuseLog.shared.append("[device] id source=\(result.1.rawValue)")
        return result
    }

    static func readUDID() -> String? {
        guard let data = try? Hotd0g.readOptional(gestaltCache),
              let plist = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any],
              let extra = plist["CacheExtra"] as? [String: Any] else { return nil }
        // Known obfuscated key for UniqueDeviceID first, then any UDID-shaped value.
        if let value = extra["nFRqKto/RuQAV1P+0/qkBA"] as? String, looksLikeUDID(value) { return value }
        return extra.values.compactMap { $0 as? String }.first(where: looksLikeUDID)
    }

    private static func looksLikeUDID(_ s: String) -> Bool {
        udidPattern.firstMatch(in: s, range: NSRange(s.startIndex..., in: s)) != nil
    }

    static func sha256Hex(_ text: String) -> String {
        sha256Hex(Data(text.utf8))
    }

    static func sha256Hex(_ data: Data) -> String {
        SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }

    private static func keychainID() -> String {
        let account = "device-id-v1"
        if let existing = Keychain.read(account) { return existing }
        let fresh = UUID().uuidString
        Keychain.write(account, fresh)
        return fresh
    }
}

/// Small generic-password Keychain helper (service app.cardmuse.ios).
enum Keychain {
    private static let service = "app.cardmuse.ios"

    static func read(_ account: String) -> String? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne,
        ]
        var item: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &item) == errSecSuccess,
              let data = item as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }

    static func write(_ account: String, _ value: String) {
        delete(account)
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecValueData as String: Data(value.utf8),
            kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly,
        ]
        SecItemAdd(query as CFDictionary, nil)
    }

    static func delete(_ account: String) {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
        ]
        SecItemDelete(query as CFDictionary)
    }
}

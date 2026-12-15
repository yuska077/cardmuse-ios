// SPDX-License-Identifier: GPL-3.0-only
//
//  PlatformSupport.swift
//  Runtime gating for the on-device Wallet writer.
//
//  CardMuse writes card artwork through hotd0g — the same on-device sandbox
//  escape Facet uses (no USB, no computer). That path only makes sense inside
//  Facet's supported window (iOS 16.0 – 27.3 RC) and only when the installed
//  build actually carries a working grant. Outside that window we show a plain
//  message instead of letting the write fail with a raw errno.

import Foundation

enum PlatformSupport {

    /// Lowest iOS the hotd0g path is known to work on (matches Facet).
    static let minimumMajor = 16
    static let minimumMinor = 0
    /// Highest iOS release Facet declares support for.
    static let testedThrough = "27.3 RC"

    enum State: Equatable {
        /// OS in range and the writer is reachable.
        case supported
        /// OS older than the minimum CardMuse can write from.
        case unsupportedOS
        /// OS is fine, but the on-device sandbox escape is unavailable
        /// (build not signed for it, or Wallet access refused).
        case noAccess

        var isSupported: Bool { self == .supported }
    }

    /// "16.0", "26.4", "27.2.1" … for the running OS.
    static var osVersionString: String {
        let v = ProcessInfo.processInfo.operatingSystemVersion
        return v.patchVersion == 0
            ? "\(v.majorVersion).\(v.minorVersion)"
            : "\(v.majorVersion).\(v.minorVersion).\(v.patchVersion)"
    }

    static var meetsMinimumOS: Bool {
        ProcessInfo.processInfo.operatingSystemVersion.majorVersion >= minimumMajor
    }

    /// Cheap version-only check — safe to call from `body`.
    static var versionState: State {
        meetsMinimumOS ? .supported : .unsupportedOS
    }

    /// Full check: version, then one probe of the on-device writer.
    /// `Hotd0g.connect()` runs the grant handshake, so prefer calling this off
    /// the main thread when you need the real answer.
    static func probe() -> State {
        guard meetsMinimumOS else { return .unsupportedOS }
        if Hotd0g.isUnsandboxed { return .supported }
        return Hotd0g.connect() ? .supported : .noAccess
    }

    /// Human-readable message for a state. `nil` when everything is fine.
    static func message(for state: State) -> String? {
        switch state {
        case .supported:
            return nil
        case .unsupportedOS:
            return String(
                format: L("CardMuse needs iOS %@ or later. This device runs iOS %@, which is too old for on-device Wallet artwork."),
                "\(minimumMajor).\(minimumMinor)", osVersionString)
        case .noAccess:
            return L("CardMuse can't reach Wallet for writing right now. Reinstall it from AltStore, SideStore or LiveContainer, keep it signed, then try again.")
        }
    }
}

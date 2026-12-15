// SPDX-License-Identifier: GPL-3.0-only
//
//  WalletCard.swift
//  One Wallet payment pass read from /private/var/mobile/Library/Passes/Cards.

import Foundation

struct WalletCard: Identifiable, Hashable {
    let id: String            // pass id / directory name
    let directory: String     // absolute path
    var organization: String
    var title: String
    var network: String
    var passType: String
    var suffix: String        // last 4 digits, when Wallet exposes them
    var thumbnailPNG: Data?   // current card face, for the list preview
    var appliedAt: Date?      // when this app wrote artwork
    var artworkHash: String   // short hash of the current face

    var displayName: String {
        if !title.isEmpty { return title }
        if !organization.isEmpty { return organization }
        return id
    }

    /// Name plus last digits, so two cards of the same bank are distinct in a
    /// side-by-side chooser and in the apply button.
    var label: String {
        suffix.isEmpty ? displayName : displayName + " •• " + suffix
    }

    var subtitle: String {
        var parts: [String] = []
        if !organization.isEmpty && organization != displayName { parts.append(organization) }
        if !network.isEmpty { parts.append(network) }
        if !suffix.isEmpty { parts.append("•• " + suffix) }
        if appliedAt != nil {
            parts.append(AppliedLog.design(id).map { L("Wearing ") + $0 } ?? L("Custom design"))
        }
        return parts.joined(separator: " · ")
    }
}

// SPDX-License-Identifier: GPL-3.0-only
//
//  Catalog.swift
//  The same design catalogue as cardmuse.app (assets/templates/catalog.json).
//  Thumbnails and ready 1536×969 artwork are loaded from the site.

import Foundation
import UIKit

struct CatalogDesign: Identifiable, Hashable, Decodable {
    let id: String
    let name: String
    let category: String
    let readyFile: String?
    let readyThumb: String?
    let thumb: String?
    let hidden: Bool?

    var thumbURL: URL? { (readyThumb ?? thumb).map { CatalogStore.base.appendingPathComponent($0) } }
    var artworkURL: URL? { readyFile.map { CatalogStore.base.appendingPathComponent($0) } }
}

@MainActor
final class CatalogStore: ObservableObject {
    static let shared = CatalogStore()
    static let base = URL(string: "https://cardmuse.app")!

    @Published var designs: [CatalogDesign] = []
    @Published var isLoading = false
    @Published var error: String?

    var categories: [String] {
        var seen = Set<String>()
        return designs.map(\.category).filter { seen.insert($0).inserted }
    }

    private var cacheURL: URL {
        FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0].appendingPathComponent("catalog.json")
    }

    func load() async {
        if designs.isEmpty, let cached = try? Data(contentsOf: cacheURL) { designs = Self.decode(cached) }
        isLoading = designs.isEmpty
        defer { isLoading = false }
        do {
            let url = Self.base.appendingPathComponent("assets/templates/catalog.json")
            let (data, response) = try await URLSession.shared.data(from: url)
            guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw URLError(.badServerResponse) }
            let fresh = Self.decode(data)
            if !fresh.isEmpty {
                designs = fresh
                try? data.write(to: cacheURL)
            }
            error = nil
        } catch {
            if designs.isEmpty { self.error = L("Couldn't load designs. Check your connection.") }
        }
    }

    private static func decode(_ data: Data) -> [CatalogDesign] {
        ((try? JSONDecoder().decode([CatalogDesign].self, from: data)) ?? [])
            .filter { $0.hidden != true && $0.readyFile != nil }
    }

    /// Downloads the ready 1536×969 artwork for a design.
    static func artwork(for design: CatalogDesign) async throws -> Data {
        guard let url = design.artworkURL else { throw URLError(.badURL) }
        let (data, response) = try await URLSession.shared.data(from: url)
        guard (response as? HTTPURLResponse)?.statusCode == 200, UIImage(data: data) != nil else {
            throw URLError(.cannotDecodeContentData)
        }
        return data
    }
}

/// Tiny in-memory + URLCache image loader for thumbnails.
actor ImageCache {
    static let shared = ImageCache()
    private var memory: [URL: UIImage] = [:]

    /// Synchronous mirror so a thumbnail that is re-rendered (e.g. the Studio grid
    /// re-filtering) shows its picture on the first frame instead of blanking.
    private static let live = NSCache<NSURL, UIImage>()
    nonisolated static func cached(_ url: URL) -> UIImage? { live.object(forKey: url as NSURL) }

    func image(_ url: URL) async -> UIImage? {
        if let hit = memory[url] { return hit }
        if let live = Self.cached(url) { memory[url] = live; return live }
        var req = URLRequest(url: url)
        req.cachePolicy = .returnCacheDataElseLoad
        guard let (data, _) = try? await URLSession.shared.data(for: req),
              let image = UIImage(data: data) else { return nil }
        memory[url] = image
        Self.live.setObject(image, forKey: url as NSURL)
        return image
    }
}

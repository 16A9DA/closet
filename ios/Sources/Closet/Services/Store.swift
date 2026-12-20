import SwiftUI
import Observation

@Observable
@MainActor
final class Store {
    var items: [Item] = []
    var outfits: [Outfit] = []
    var profile = StyleProfile()
    var error: String?
    var loading = false
    var pendingLink: String?

    private let cacheDir: URL = {
        let d = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        return d
    }()

    init() {
        items = read("items.json") ?? []
        outfits = read("outfits.json") ?? []
    }

    var api: APIClient { APIClient() }

    func item(_ id: String) -> Item? { items.first { $0.id == id } }

    func counts(_ c: Category) -> Int { items.filter { $0.category == c }.count }

    private func read<T: Decodable>(_ name: String) -> T? {
        guard let d = try? Data(contentsOf: cacheDir.appendingPathComponent(name)) else { return nil }
        return try? APIClient.decoder.decode(T.self, from: d)
    }

    private func write<T: Encodable>(_ v: T, _ name: String) {
        if let d = try? APIClient.encoder.encode(v) { try? d.write(to: cacheDir.appendingPathComponent(name)) }
    }

    func refresh() async {
        loading = true
        defer { loading = false }
        do {
            let api = self.api
            async let i = api.items()
            async let o = api.outfits()
            async let p = api.profile()
            let (newItems, newOutfits, newProfile) = try await (i, o, p)
            items = newItems
            outfits = newOutfits
            profile = newProfile
            write(items, "items.json")
            write(outfits, "outfits.json")
            error = nil
            for it in newItems where ImageStore.shared.cached(it.imagePath) == nil {
                _ = await ImageStore.shared.load(it)
            }
        } catch {
            self.error = error.localizedDescription
        }
    }

    func add(_ draft: Draft, image: UIImage?) async throws -> Item {
        let data = image?.pngData()
        let created = try await api.createItem(draft, image: data)
        if let data { ImageStore.shared.put(data, path: created.imagePath) }
        items.append(created)
        write(items, "items.json")
        return created
    }

    func update(_ id: String, _ draft: Draft) async throws {
        let updated = try await api.updateItem(id, draft)
        if let idx = items.firstIndex(where: { $0.id == id }) { items[idx] = updated }
        write(items, "items.json")
    }

    func delete(_ item: Item) async throws {
        try await api.deleteItem(item.id)
        ImageStore.shared.remove(item.imagePath)
        items.removeAll { $0.id == item.id }
        outfits.removeAll { $0.itemIds.contains(item.id) }
        write(outfits, "outfits.json")
        outfits.removeAll { $0.itemIds.contains(item.id)  }
        write(items, "items.json")
    }

    func save(_ o: OutfitDraft) async throws {
        let saved = try await api.saveOutfit(o)
        outfits.insert(saved, at: 0)
        write(outfits, "outfits.json")
    }

    func toggleFavorite(_ o: Outfit) async {
        guard let updated = try? await api.toggleFavorite(o.id), let idx = outfits.firstIndex(where: { $0.id == o.id }) else { return }
        outfits[idx] = updated
        write(outfits, "outfits.json")
    }

    func delete(_ o: Outfit) async {
        guard (try? await api.deleteOutfit(o.id)) != nil else { return }
        outfits.removeAll { $0.id == o.id }
        write(outfits, "outfits.json")
    }

    func savedSignature(_ ids: [String]) -> Bool {
        outfits.contains { Set($0.itemIds) == Set(ids) }
    }

    func checkShared() {
        if let url = Config.group.string(forKey: "pendingLink"), !url.isEmpty {
            Config.group.removeObject(forKey: "pendingLink")
            pendingLink = url
        }
    }
}

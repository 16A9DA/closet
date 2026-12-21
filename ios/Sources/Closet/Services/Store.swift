import SwiftUI
import Observation

@Observable
@MainActor
final class Store {
    var items: [Item] = []
    var outfits: [Outfit] = []
    var profile = StyleProfile()
    var pendingLink: String?
    var adding = false
    var buying = false

    private let dir = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]

    init() {
        items = read("items.json") ?? []
        outfits = read("outfits.json") ?? []
        profile = read("profile.json") ?? StyleProfile()
    }

    var api: Brain { Brain(items: items, profile: profile) }

    func item(_ id: String) -> Item? { items.first { $0.id == id } }

    func counts(_ c: Category) -> Int { items.filter { $0.category == c }.count }

    private func read<T: Decodable>(_ name: String) -> T? {
        guard let d = try? Data(contentsOf: dir.appendingPathComponent(name)) else { return nil }
        return try? Coder.decoder.decode(T.self, from: d)
    }

    private func write<T: Encodable>(_ v: T, _ name: String) {
        if let d = try? Coder.encoder.encode(v) { try? d.write(to: dir.appendingPathComponent(name), options: .atomic) }
    }

    private func newId() -> String { UUID().uuidString.replacingOccurrences(of: "-", with: "").lowercased() }
    private func stamp() -> String { ISO8601DateFormatter().string(from: Date()) }

    func add(_ draft: Draft, image: UIImage?) async throws -> Item {
        let id = newId()
        let data = image?.pngData()
        let item = Item(id: id, draft: draft, imagePath: data == nil ? "" : "\(id).png")
        if let data { ImageStore.shared.put(data, path: item.imagePath) }
        items.append(item)
        write(items, "items.json")
        return item
    }

    func update(_ id: String, _ draft: Draft) async throws {
        guard let idx = items.firstIndex(where: { $0.id == id }) else { return }
        items[idx].apply(draft)
        items[idx].updatedAt = stamp()
        write(items, "items.json")
    }

    func readDesign(_ item: Item) async -> Suggested? {
        guard Claude.ready, let img = ImageStore.shared.cached(item.imagePath) else { return nil }
        let flat = UIGraphicsImageRenderer(size: img.size).image { c in
            UIColor.white.setFill(); c.fill(CGRect(origin: .zero, size: img.size)); img.draw(at: .zero)
        }
        guard let data = flat.jpegData(compressionQuality: 0.8),
              let s = try? await api.analyze(images: [data], ocr: ""), !(s.details ?? "").isEmpty else { return nil }
        return s
    }

    func rereadAll(progress: (Int, Int) -> Void) async -> Int {
        let todo = items
        var done = 0
        for (n, item) in todo.enumerated() {
            progress(n, todo.count)
            guard let r = await readDesign(item), let idx = items.firstIndex(where: { $0.id == item.id }) else { continue }
            var d = Draft(items[idx])
            d.details = r.details ?? ""
            if let v = r.subtype, !v.isEmpty { d.subtype = v }
            if let v = r.pattern, !v.isEmpty { d.pattern = v }
            if let v = r.fit { d.fit = v }
            if let v = r.formality { d.formality = v }
            if let v = r.warmth { d.warmth = v }
            items[idx].apply(d)
            items[idx].updatedAt = stamp()
            write(items, "items.json")
            done += 1
        }
        return done
    }

    func delete(_ item: Item) async throws {
        ImageStore.shared.remove(item.imagePath)
        items.removeAll { $0.id == item.id }
        outfits.removeAll { $0.itemIds.contains(item.id) }
        write(items, "items.json")
        write(outfits, "outfits.json")
    }

    func save(_ o: OutfitDraft) async throws {
        outfits.insert(Outfit(id: newId(), itemIds: o.itemIds, mode: o.mode, title: o.title, occasion: o.occasion, reason: o.reason, isFavorite: o.isFavorite, createdAt: stamp()), at: 0)
        write(outfits, "outfits.json")
    }

    func toggleFavorite(_ o: Outfit) async {
        guard let idx = outfits.firstIndex(where: { $0.id == o.id }) else { return }
        outfits[idx].isFavorite.toggle()
        write(outfits, "outfits.json")
    }

    func delete(_ o: Outfit) async {
        outfits.removeAll { $0.id == o.id }
        write(outfits, "outfits.json")
    }

    func saveProfile(_ p: StyleProfile) {
        profile = p
        write(p, "profile.json")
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

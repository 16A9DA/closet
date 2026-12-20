import UIKit

enum Seed {
    struct Entry { let file: String, name: String, category: Category, color: String, fit: Fit, formality: Int, warmth: Int, subtype: String, material: String }

    static let entries: [Entry] = [
        .init(file: "white_oxford_shirt", name: "White Oxford shirt", category: .top, color: "white", fit: .relaxed, formality: 3, warmth: 2, subtype: "oxford shirt", material: "Cotton Oxford"),
        .init(file: "light_blue_shirt", name: "Light blue shirt", category: .top, color: "light blue", fit: .regular, formality: 3, warmth: 2, subtype: "shirt", material: "Cotton"),
        .init(file: "black_tee", name: "Black tee", category: .top, color: "black", fit: .regular, formality: 2, warmth: 1, subtype: "t-shirt", material: "Cotton"),
        .init(file: "navy_quarter_zip", name: "Navy quarter-zip", category: .layer, color: "navy", fit: .regular, formality: 3, warmth: 3, subtype: "quarter-zip", material: "Knit"),
        .init(file: "grey_quarter_zip", name: "Grey quarter-zip", category: .layer, color: "grey", fit: .regular, formality: 3, warmth: 3, subtype: "quarter-zip", material: "Knit"),
        .init(file: "cream_quarter_zip", name: "Cream quarter-zip", category: .layer, color: "cream", fit: .regular, formality: 3, warmth: 3, subtype: "quarter-zip", material: "Knit"),
        .init(file: "black_puffer", name: "Black puffer", category: .outerwear, color: "black", fit: .baggy, formality: 2, warmth: 5, subtype: "puffer", material: "Nylon"),
        .init(file: "olive_puffer", name: "Olive puffer", category: .outerwear, color: "olive", fit: .baggy, formality: 2, warmth: 5, subtype: "puffer", material: "Nylon"),
        .init(file: "brown_leather_jacket", name: "Brown leather jacket", category: .outerwear, color: "brown", fit: .regular, formality: 3, warmth: 3, subtype: "leather jacket", material: "Leather"),
        .init(file: "camel_long_coat", name: "Camel long coat", category: .outerwear, color: "camel", fit: .regular, formality: 4, warmth: 4, subtype: "long coat", material: "Wool"),
        .init(file: "black_baggy_jeans", name: "Black baggy jeans", category: .bottom, color: "black", fit: .baggy, formality: 2, warmth: 2, subtype: "jeans", material: "Denim"),
        .init(file: "beige_chinos", name: "Beige chinos", category: .bottom, color: "beige", fit: .regular, formality: 3, warmth: 2, subtype: "chinos", material: "Cotton twill"),
        .init(file: "grey_pleated_balloon_pants", name: "Grey pleated balloon pants", category: .bottom, color: "grey", fit: .baggy, formality: 4, warmth: 2, subtype: "pleated balloon trousers", material: "Wool blend"),
        .init(file: "white_sneakers", name: "White sneakers", category: .shoes, color: "white", fit: .regular, formality: 2, warmth: 1, subtype: "sneakers", material: "Leather"),
        .init(file: "black_derby_shoes", name: "Black derby shoes", category: .shoes, color: "black", fit: .regular, formality: 4, warmth: 1, subtype: "derby", material: "Leather"),
    ]

    @MainActor
    static func load(into store: Store) async throws {
        let existing = Set(store.items.map(\.name))
        for e in entries where !existing.contains(e.name) {
            guard let url = Bundle.main.url(forResource: e.file, withExtension: "png"), let img = UIImage(contentsOfFile: url.path) else { continue }
            var d = Draft()
            d.name = e.name; d.category = e.category; d.primaryColor = e.color; d.fit = e.fit
            d.formality = e.formality; d.warmth = e.warmth; d.subtype = e.subtype; d.material = e.material
            d.seasons = ["all"]
            _ = try await store.add(d, image: img)
        }
    }
}

import Foundation

enum Category: String, Codable, CaseIterable, Identifiable, Hashable {
    case top, layer, outerwear, bottom, shoes, accessory
    var id: String { rawValue }
    var plural: String {
        switch self {
        case .top: "Tops"
        case .layer: "Layers"
        case .outerwear: "Outerwear"
        case .bottom: "Bottoms"
        case .shoes: "Shoes"
        case .accessory: "Accessories"
        }
    }
    var singular: String { rawValue.capitalized }
    var symbol: String {
        switch self {
        case .top: "tshirt"
        case .layer: "tshirt.fill"
        case .outerwear: "cloud.sleet"
        case .bottom: "figure.stand"
        case .shoes: "shoeprints.fill"
        case .accessory: "eyeglasses"
        }
    }
}

enum Fit: String, Codable, CaseIterable, Identifiable {
    case baggy, relaxed, regular, slim
    var id: String { rawValue }
}

enum Source: String, Codable { case photo, tag, screenshot, link }
enum Mode: String, Codable { case anchor, builder, surprise }

enum Dress: String, CaseIterable, Identifiable {
    case casual = "Casual", semi = "Semi formal", formal = "Formal"
    var id: String { rawValue }

    func allows(_ items: [Item]) -> Bool {
        let f = items.map(\.formality)
        let avg = Double(f.reduce(0, +)) / Double(max(f.count, 1))
        switch self {
        case .formal: return avg >= 4 && f.min()! >= 3
        case .semi: return avg >= 3 && avg < 4.5 && f.min()! >= 2
        case .casual: return avg < 3
        }
    }
}

struct Item: Codable, Identifiable, Hashable {
    var id: String
    var name: String
    var category: Category
    var subtype: String
    var brand: String
    var productName: String
    var material: String
    var size: String
    var care: String
    var primaryColor: String
    var secondaryColors: [String]
    var pattern: String
    var fit: Fit
    var formality: Int
    var warmth: Int
    var seasons: [String]
    var source: Source
    var sourceUrl: String
    var imagePath: String
    var timesWorn: Int
    var createdAt: String
    var updatedAt: String
    var details: String?
}

struct Draft: Codable {
    var name = ""
    var category: Category = .top
    var subtype = ""
    var brand = ""
    var productName = ""
    var material = ""
    var size = ""
    var care = ""
    var primaryColor = ""
    var secondaryColors: [String] = []
    var pattern = "solid"
    var fit: Fit = .regular
    var formality = 3
    var warmth = 2
    var seasons: [String] = []
    var source: Source = .photo
    var sourceUrl = ""
    var details = ""

    init() {}

    init(_ i: Item) {
        name = i.name; category = i.category; subtype = i.subtype; brand = i.brand
        productName = i.productName; material = i.material; size = i.size; care = i.care
        primaryColor = i.primaryColor; secondaryColors = i.secondaryColors; pattern = i.pattern
        fit = i.fit; formality = i.formality; warmth = i.warmth; seasons = i.seasons
        source = i.source; sourceUrl = i.sourceUrl; details = i.details ?? ""
    }

    mutating func apply(_ s: Suggested) {
        func set(_ keyPath: WritableKeyPath<Draft, String>, _ value: String?) {
            if let value, !value.isEmpty { self[keyPath: keyPath] = value }
        }
        set(\.name, s.name); set(\.subtype, s.subtype); set(\.brand, s.brand)
        set(\.productName, s.productName); set(\.material, s.material); set(\.size, s.size)
        set(\.care, s.care); set(\.primaryColor, s.primaryColor); set(\.pattern, s.pattern); set(\.details, s.details)
        if let c = s.category { category = c }
        if let f = s.fit { fit = f }
        if let v = s.formality { formality = v }
        if let v = s.warmth { warmth = v }
        if let v = s.secondaryColors, !v.isEmpty { secondaryColors = v }
        if let v = s.seasons, !v.isEmpty { seasons = v }
    }
}

struct BBox: Codable { var x, y, w, h: Double }

struct Suggested: Codable {
    var name, subtype, brand, productName, material, size, care, primaryColor, pattern, price, productCode, imageUrl, details: String?
    var category: Category?
    var fit: Fit?
    var formality, warmth: Int?
    var secondaryColors, seasons: [String]?
    var bbox: BBox?
}

struct Outfit: Codable, Identifiable, Hashable {
    var id: String
    var itemIds: [String]
    var mode: Mode
    var title: String
    var occasion: String
    var reason: String
    var isFavorite: Bool
    var createdAt: String
}

struct OutfitDraft: Codable {
    var itemIds: [String]
    var mode: Mode
    var title: String
    var occasion: String
    var reason: String
    var isFavorite = false
}

struct SuggestedOutfit: Codable, Identifiable, Hashable {
    var itemIds: [String]
    var mode: Mode
    var title: String
    var occasion: String
    var reason: String
    var score: Double
    var id: String { itemIds.joined(separator: "-") }
}

struct SuggestOut: Codable { var outfits: [SuggestedOutfit]; var aiRanked: Bool }
struct RankedItem: Codable { var itemId: String; var score: Double }

struct StyleProfile: Codable, Equatable {
    var preferredFits: [String] = []
    var favoriteColors: [String] = []
    var occasions: [String] = []
}

struct BuyResult: Codable {
    var unlocked: Int
    var typical: Double
    var duplicates: [String]
    var verdict: String
    var reason: String
    var examples: [[String]]
}

struct WeatherInfo: Codable {
    var tempC: Double
    var rainChance: Int
    var summary: String
    var targetWarmth: [Int]
}

struct WeatherSuggest: Codable { var outfits: [SuggestedOutfit]; var aiRanked: Bool; var weather: WeatherInfo }

extension Item {
    init(id: String, draft d: Draft, imagePath: String = "") {
        let now = ISO8601DateFormatter().string(from: Date())
        self.init(id: id, name: d.name, category: d.category, subtype: d.subtype, brand: d.brand, productName: d.productName,
                  material: d.material, size: d.size, care: d.care, primaryColor: d.primaryColor, secondaryColors: d.secondaryColors,
                  pattern: d.pattern, fit: d.fit, formality: d.formality, warmth: d.warmth, seasons: d.seasons, source: d.source,
                  sourceUrl: d.sourceUrl, imagePath: imagePath, timesWorn: 0, createdAt: now, updatedAt: now, details: d.details.isEmpty ? nil : d.details)
    }

    mutating func apply(_ d: Draft) {
        self = Item(id: id, draft: d, imagePath: imagePath).with(timesWorn: timesWorn, createdAt: createdAt)
    }

    private func with(timesWorn: Int, createdAt: String) -> Item {
        var i = self; i.timesWorn = timesWorn; i.createdAt = createdAt; return i
    }
}

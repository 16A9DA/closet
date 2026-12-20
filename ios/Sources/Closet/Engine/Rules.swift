import Foundation

enum Colors {
    static let neutrals: Set<String> = ["black", "white", "grey", "gray", "navy", "beige", "camel", "olive", "brown", "cream", "tan", "khaki", "charcoal", "ivory"]
    static let families: [(String, Set<String>)] = [
        ("blue", ["blue", "light blue", "sky blue", "denim", "teal"]),
        ("red", ["red", "burgundy", "maroon", "pink", "rust", "orange"]),
        ("green", ["green", "mint", "sage", "lime"]),
        ("yellow", ["yellow", "mustard", "gold"]),
        ("purple", ["purple", "lavender", "violet"]),
    ]

    static func norm(_ c: String) -> String { c.trimmingCharacters(in: .whitespaces).lowercased() }
    static func isNeutral(_ c: String) -> Bool { neutrals.contains(norm(c)) || norm(c).isEmpty }
    static func family(_ c: String) -> String {
        let n = norm(c)
        return families.first { $0.1.contains(n) }?.0 ?? n
    }
}

enum Rules {
    static let formalShoes = ["derby", "loafer", "oxford shoe", "brogue", "dress shoe", "monk"]
    static let boots = ["boot", "chelsea"]
    static let dressyBottoms = ["chino", "pleat", "balloon", "trouser", "slack", "tailored", "dress pant"]
    static let casualBottoms = ["jean", "denim", "jogger", "cargo", "short", "sweatpant"]
    static let longCoat = ["long coat", "overcoat", "trench", "topcoat"]
    static let casualOuter = ["puffer", "parka", "hoodie", "bomber", "windbreaker", "fleece"]
    static let quarterZip = ["quarter", "half-zip", "half zip"]
    static let warm: Set<Category> = [.top, .layer, .outerwear]

    static func has(_ i: Item, _ words: [String]) -> Bool {
        let t = "\(i.subtype) \(i.name)".lowercased()
        return words.contains { t.contains($0) }
    }

    static func shoeKind(_ i: Item) -> String { has(i, formalShoes) ? "formal" : has(i, boots) ? "boot" : "casual" }
    static func bottomKind(_ i: Item) -> String { has(i, casualBottoms) ? "casual" : has(i, dressyBottoms) ? "dressy" : "neutral" }

    static func colorPair(_ a: Item, _ b: Item) -> Double {
        let na = Colors.isNeutral(a.primaryColor), nb = Colors.isNeutral(b.primaryColor)
        if na && nb { return 1.0 }
        if na || nb { return 0.9 }
        return Colors.family(a.primaryColor) == Colors.family(b.primaryColor) ? 0.75 : 0.35
    }

    static func formalityPair(_ a: Item, _ b: Item) -> Double {
        let d = abs(a.formality - b.formality)
        if d <= 1 { return 1.0 }
        if d == 2 && (a.formality == 3 || b.formality == 3) { return 0.7 }
        return d == 2 ? 0.5 : 0.1
    }

    static func shoeBottomPair(_ s: Item, _ b: Item) -> Double {
        let base = abs(s.formality - b.formality) > 1 ? 0.4 : 1.0
        let t: [String: Double]
        switch shoeKind(s) {
        case "formal": t = ["dressy": 1.0, "neutral": 0.8, "casual": 0.35]
        case "casual": t = ["casual": 1.0, "neutral": 0.85, "dressy": 0.55]
        default: t = ["casual": 0.9, "neutral": 0.9, "dressy": 0.85]
        }
        return base * t[bottomKind(b)]!
    }

    static func shoeOuterPair(_ s: Item, _ o: Item) -> Double {
        let k = shoeKind(s)
        if has(o, longCoat) { return ["formal": 1.0, "boot": 0.9, "casual": 0.45][k]! }
        if has(o, casualOuter) { return ["casual": 1.0, "boot": 0.9, "formal": 0.4][k]! }
        return 0.85
    }

    static func shoeLayerPair(_ s: Item, _ l: Item) -> Double {
        has(l, quarterZip) ? ["casual": 1.0, "boot": 0.9, "formal": 0.6][shoeKind(s)]! : 0.85
    }

    static func silhouettePair(_ bottom: Item, _ top: Item) -> Double {
        let wide = bottom.fit == .baggy || has(bottom, ["balloon", "baggy", "wide"])
        if !wide { return 0.9 }
        return top.fit == .baggy ? 0.45 : 1.0
    }

    static func pairScore(_ a: Item, _ b: Item) -> Double {
        let cats: Set<Category> = [a.category, b.category]
        var parts: [(Double, Double)] = [(colorPair(a, b), 1.0), (formalityPair(a, b), 1.5)]
        func ordered(_ first: Category) -> (Item, Item) { a.category == first ? (a, b) : (b, a) }
        if cats == [.shoes, .bottom] { let (s, x) = ordered(.shoes); parts.append((shoeBottomPair(s, x), 2.5)) }
        if cats == [.shoes, .outerwear] { let (s, x) = ordered(.shoes); parts.append((shoeOuterPair(s, x), 1.5)) }
        if cats == [.shoes, .layer] { let (s, x) = ordered(.shoes); parts.append((shoeLayerPair(s, x), 1.0)) }
        if cats == [.bottom, .top] { let (bt, t) = ordered(.bottom); parts.append((silhouettePair(bt, t), 1.5)) }
        if cats == [.bottom, .layer] { let (bt, l) = ordered(.bottom); parts.append((silhouettePair(bt, l), 1.0)) }
        if warm.contains(a.category) && warm.contains(b.category) { parts.append((abs(a.warmth - b.warmth) <= 2 ? 1.0 : 0.5, 1.0)) }
        let total = parts.reduce(0) { $0 + $1.1 }
        return parts.reduce(0) { $0 + $1.0 * $1.1 } / total
    }

    static func accentFactor(_ items: [Item]) -> Double {
        let n = Set(items.filter { !Colors.isNeutral($0.primaryColor) }.map { Colors.family($0.primaryColor) }).count
        if n <= 1 { return 1.0 }
        if n == 2 { return 0.92 }
        return pow(0.6, Double(n - 2)) * 0.92
    }

    static func formalitySpreadFactor(_ items: [Item]) -> Double {
        let v = items.map(\.formality)
        let spread = (v.max() ?? 0) - (v.min() ?? 0)
        if spread <= 1 { return 1.0 }
        if spread == 2 { return v.contains(3) ? 0.88 : 0.75 }
        return 0.5
    }

    static func pufferOversizeFactor(_ items: [Item]) -> Double {
        guard items.contains(where: { has($0, ["puffer"]) }) else { return 1.0 }
        let big = items.filter { [.top, .bottom, .layer].contains($0.category) && $0.fit == .baggy }
        return big.count >= 2 ? 0.7 : 1.0
    }

    static func warmthChainFactor(_ items: [Item]) -> Double {
        let chain = [Category.top, .layer, .outerwear].flatMap { c in items.filter { $0.category == c }.map(\.warmth) }
        guard chain.count >= 2 else { return 1.0 }
        var p = 1.0
        for (e, l) in zip(chain, chain.dropFirst()) where l < e { p *= 0.85 }
        return p
    }

    static func outfitFactor(_ items: [Item]) -> Double {
        accentFactor(items) * formalitySpreadFactor(items) * pufferOversizeFactor(items) * warmthChainFactor(items)
    }

    static func varietyBonus(_ i: Item) -> Double { 0.06 / Double(1 + i.timesWorn) }
}

struct Weather {
    var tempC: Double
    var rainChance = 0
    var windKmh = 0.0

    static let bands: [(Double, (Int, Int))] = [(28, (1, 2)), (22, (2, 4)), (15, (3, 6)), (8, (5, 8)), (0, (8, 11))]

    var target: (Int, Int) { Weather.bands.first { tempC >= $0.0 }?.1 ?? (11, 15) }

    var summary: String {
        let feel = tempC >= 28 ? "hot" : tempC >= 22 ? "warm" : tempC >= 15 ? "mild" : tempC >= 8 ? "cool" : tempC >= 0 ? "cold" : "freezing"
        return String(format: "%.0fC, ", tempC) + feel + (rainChance >= 50 ? ", rain likely" : "")
    }

    func factor(_ items: [Item]) -> Double {
        let (lo, hi) = target
        let w = items.filter { Rules.warm.contains($0.category) }.reduce(0) { $0 + $1.warmth }
        let gap = w < lo ? lo - w : w > hi ? w - hi : 0
        var f = max(0.3, 1 - 0.12 * Double(gap))
        if rainChance >= 50 && tempC < 20 && !items.contains(where: { $0.category == .outerwear }) { f *= 0.9 }
        return f
    }
}

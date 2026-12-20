import Foundation

enum Buy {
    static let good = 0.8
    static let cap = 12

    static let archetypes: [(String, Category, String, Fit, Int, Int, String)] = [
        ("White tee", .top, "white", .regular, 2, 1, "t-shirt"),
        ("Black tee", .top, "black", .regular, 2, 1, "t-shirt"),
        ("Grey hoodie", .top, "grey", .relaxed, 2, 3, "hoodie"),
        ("White oxford shirt", .top, "white", .regular, 3, 2, "oxford shirt"),
        ("Navy polo", .top, "navy", .regular, 3, 2, "polo"),
        ("Navy quarter-zip", .layer, "navy", .regular, 3, 3, "quarter-zip"),
        ("Grey crewneck sweater", .layer, "grey", .regular, 3, 3, "sweater"),
        ("Cream knit sweater", .layer, "cream", .relaxed, 3, 3, "sweater"),
        ("Black denim jacket", .outerwear, "black", .regular, 2, 3, "denim jacket"),
        ("Navy overcoat", .outerwear, "navy", .regular, 4, 4, "long coat"),
        ("Olive bomber", .outerwear, "olive", .regular, 2, 3, "bomber"),
        ("Camel long coat", .outerwear, "camel", .regular, 4, 4, "long coat"),
        ("Navy chinos", .bottom, "navy", .regular, 3, 2, "chinos"),
        ("Beige chinos", .bottom, "beige", .regular, 3, 2, "chinos"),
        ("Blue straight jeans", .bottom, "blue", .regular, 2, 2, "jeans"),
        ("Black baggy jeans", .bottom, "black", .baggy, 2, 2, "jeans"),
        ("Grey pleated trousers", .bottom, "grey", .relaxed, 4, 2, "pleated trousers"),
        ("White sneakers", .shoes, "white", .regular, 2, 1, "sneakers"),
        ("Black sneakers", .shoes, "black", .regular, 2, 1, "sneakers"),
        ("Black derby shoes", .shoes, "black", .regular, 4, 1, "derby"),
        ("Brown loafers", .shoes, "brown", .regular, 4, 1, "loafers"),
        ("Brown leather boots", .shoes, "brown", .regular, 3, 2, "boots"),
    ]

    static func archetypeItems() -> [Item] {
        archetypes.enumerated().map { n, a in
            var d = Draft()
            d.name = a.0; d.category = a.1; d.primaryColor = a.2; d.fit = a.3; d.formality = a.4; d.warmth = a.5; d.subtype = a.6
            return Item(id: "idea-\(n)", draft: d)
        }
    }

    static func words(_ i: Item) -> Set<String> {
        Set(Colors.norm("\(i.subtype) \(i.name)").replacingOccurrences(of: "-", with: " ").split(separator: " ").map(String.init))
    }

    static func isDuplicate(_ a: Item, _ b: Item) -> Bool {
        guard a.category == b.category, abs(a.formality - b.formality) <= 1, Colors.norm(a.primaryColor) == Colors.norm(b.primaryColor) else { return false }
        let wa = words(a), wb = words(b)
        let shared = wa.intersection(wb).subtracting(["the", "a", "and", Colors.norm(a.primaryColor), Colors.norm(b.primaryColor)])
        return !shared.isEmpty || wa.isEmpty || wb.isEmpty
    }

    static func product(_ pools: [[Item]]) -> [[Item]] {
        pools.reduce([[]]) { acc, pool in acc.flatMap { prefix in pool.map { prefix + [$0] } } }
    }

    static func countUnlocked(_ items: [Item], _ cand: Item) -> (Int, [[String]]) {
        let scorer = Scorer(items + [cand])
        var pools: [[Item]] = []
        for slot in Scorer.required {
            if slot == cand.category { pools.append([cand]); continue }
            let pool = scorer.bySlot[slot]!.filter { $0.id != cand.id }
                .sorted { let a = scorer.pair(cand, $0), b = scorer.pair(cand, $1); return a != b ? a > b : $0.id < $1.id }
            pools.append(Array(pool.prefix(cap)))
        }
        if pools.contains(where: \.isEmpty) { return (0, []) }
        var found: [(Double, [String])] = []
        for combo in product(pools) {
            let outfit = Scorer.required.contains(cand.category) ? combo : combo + [cand]
            let s = scorer.score(outfit)
            if s >= good { found.append((s, outfit.map(\.id).filter { $0 != cand.id })) }
        }
        found.sort { $0.0 != $1.0 ? $0.0 > $1.0 : $0.1.lexicographicallyPrecedes($1.1) }
        return (found.count, found.prefix(3).map(\.1))
    }

    static func baseline(_ items: [Item], _ cand: Item) -> Double {
        let peers = items.filter { $0.category == cand.category }.sorted { $0.createdAt > $1.createdAt }.prefix(8)
        let counts = peers.map { p in Double(countUnlocked(items.filter { $0.id != p.id }, p).0) }.sorted()
        guard !counts.isEmpty else { return 0 }
        let m = counts.count / 2
        return counts.count % 2 == 1 ? counts[m] : (counts[m - 1] + counts[m]) / 2
    }

    static func evaluate(_ items: [Item], _ cand: Item, base: Double? = nil) -> BuyResult {
        let (unlocked, examples) = countUnlocked(items, cand)
        let base = base ?? baseline(items, cand)
        let dupes = items.filter { isDuplicate($0, cand) }.map(\.id)
        let cat = cand.category.rawValue
        var verdict: String, reason: String
        if unlocked == 0 {
            verdict = "skip"; reason = "It would not form a good outfit with what you own."
            if !items.contains(where: { Scorer.required.contains($0.category) }) { verdict = "maybe"; reason = "Add a few basics first so this can be judged." }
        } else if !dupes.isEmpty {
            verdict = "skip"; reason = "You already own something very similar, so it adds no new looks."
        } else if Double(unlocked) >= max(3, base) {
            verdict = "buy"; reason = "It unlocks \(unlocked) new outfits, at least as many as a typical \(cat) you own."
        } else {
            verdict = "maybe"; reason = "It unlocks \(unlocked) outfits, fewer than a typical \(cat) you own (\(String(format: "%.0f", base)))."
        }
        return BuyResult(unlocked: unlocked, typical: (base * 10).rounded() / 10, duplicates: dupes, verdict: verdict, reason: reason, examples: examples)
    }

    static func ideas(_ items: [Item], limit: Int = 6) -> BuyIdeas {
        var bases: [Category: Double] = [:]
        var all: [BuyIdea] = []
        for cand in archetypeItems() {
            if bases[cand.category] == nil { bases[cand.category] = baseline(items, cand) }
            let r = evaluate(items, cand, base: bases[cand.category])
            all.append(BuyIdea(name: cand.name, category: cand.category, primaryColor: cand.primaryColor, subtype: cand.subtype,
                               unlocked: r.unlocked, verdict: r.verdict, reason: r.reason, duplicates: r.duplicates))
        }
        let buy = all.filter { $0.verdict == "buy" }.sorted { $0.unlocked > $1.unlocked }.prefix(limit)
        let skip = all.filter { $0.verdict == "skip" && !$0.duplicates.isEmpty }.prefix(limit)
        return BuyIdeas(buy: Array(buy), skip: Array(skip))
    }
}

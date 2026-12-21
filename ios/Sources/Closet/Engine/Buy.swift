import Foundation

enum Buy {
    static let good = 0.8
    static let cap = 12

    static func words(_ i: Item) -> Set<String> {
        Set(Colors.norm("\(i.subtype) \(i.name)").replacingOccurrences(of: "-", with: " ").split(separator: " ").map(String.init))
    }

    static let markers = ["pocket", "cargo", "graphic", "logo", "print", "pleat", "distress", "ripped", "stripe", "check", "zip", "ribbed"]

    static func design(_ i: Item) -> Set<String> {
        let t = "\(i.subtype) \(i.name) \(i.details ?? "") \(i.pattern)".lowercased()
        var m = Set(markers.filter { t.contains($0) })
        if i.category == .bottom { m.subtract(["pocket", "zip"]) }
        if m.contains("cargo") { m.remove("pocket") }
        return m
    }

    static func style(_ i: Item) -> String {
        switch i.category {
        case .bottom: Rules.bottomKind(i)
        case .shoes: Rules.shoeKind(i)
        default: "neutral"
        }
    }

    static func sameColor(_ a: Item, _ b: Item) -> Bool { a.category == b.category && Colors.norm(a.primaryColor) == Colors.norm(b.primaryColor) }

    static func sameStyle(_ a: Item, _ b: Item) -> Bool {
        let ka = style(a), kb = style(b)
        let fits = Fit.allCases
        let close = abs(fits.firstIndex(of: a.fit)! - fits.firstIndex(of: b.fit)!) <= 1
        return (ka == kb || ka == "neutral" || kb == "neutral") && design(a) == design(b) && close
    }

    static func isDuplicate(_ a: Item, _ b: Item) -> Bool {
        guard sameColor(a, b), abs(a.formality - b.formality) <= 1, sameStyle(a, b) else { return false }
        if a.category == .bottom, style(a) == style(b), style(a) != "neutral" { return true }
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
        let lookalikes = items.filter { sameColor($0, cand) && !dupes.contains($0.id) }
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
        if dupes.isEmpty, let l = lookalikes.first {
            let how = style(l) != style(cand) && style(l) != "neutral" && style(cand) != "neutral" ? "a \(style(cand)) cut versus your \(style(l)) one" : "a different design"
            reason += " Same color as your \(l.name), but \(how)."
        }
        return BuyResult(unlocked: unlocked, typical: (base * 10).rounded() / 10, duplicates: dupes, verdict: verdict, reason: reason, examples: examples)
    }
}

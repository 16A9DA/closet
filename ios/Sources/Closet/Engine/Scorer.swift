import Foundation

struct Candidate {
    var items: [Item]
    var score: Double
    var ids: [String] { items.map(\.id) }
}

final class Scorer {
    static let required: [Category] = [.bottom, .top, .shoes]
    static let slotOrder: [Category] = [.bottom, .top, .shoes, .layer, .outerwear, .accessory]
    static let fillBonus: [Category: Double] = [.layer: 0.03, .outerwear: 0.03, .accessory: 0.01]

    let weather: Weather?
    let items: [Item]
    let byId: [String: Item]
    var bySlot: [Category: [Item]] = [:]
    private var pairs: [String: Double] = [:]

    init(_ items: [Item], weather: Weather? = nil) {
        self.weather = weather
        self.items = items
        byId = Dictionary(items.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        for c in Category.allCases { bySlot[c] = items.filter { $0.category == c }.sorted { $0.id < $1.id } }
    }

    func pair(_ a: Item, _ b: Item) -> Double {
        let key = a.id < b.id ? a.id + "|" + b.id : b.id + "|" + a.id
        if let c = pairs[key] { return c }
        let s = Rules.pairScore(a, b)
        pairs[key] = s
        return s
    }

    func score(_ items: [Item]) -> Double {
        if items.isEmpty { return 0 }
        var ps: [Double] = []
        for i in 0..<items.count { for j in (i + 1)..<items.count { ps.append(pair(items[i], items[j])) } }
        let base = ps.isEmpty ? 0.8 : ps.reduce(0, +) / Double(ps.count)
        let bonus = items.reduce(0) { $0 + Rules.varietyBonus($1) } / Double(items.count)
        let fill = items.reduce(0) { $0 + (Scorer.fillBonus[$1.category] ?? 0) }
        let factor = Rules.outfitFactor(items) * (weather?.factor(items) ?? 1.0)
        return base * factor + bonus + fill
    }

    func validateFixed(_ ids: [String]) throws -> [Item] {
        var seen = Set<Category>(), fixed: [Item] = []
        for id in ids {
            guard let item = byId[id] else { throw APIError(status: 404, message: "item not found: \(id)") }
            guard seen.insert(item.category).inserted else { throw APIError(status: 422, message: "two fixed items in slot \(item.category.rawValue)") }
            fixed.append(item)
        }
        return fixed
    }

    func rankSlot(_ slot: Category, fixed ids: [String]) throws -> [(Item, Double)] {
        let fixed = try validateFixed(ids).filter { $0.category != slot }
        let ranked = bySlot[slot]!.map { item -> (Item, Double) in
            fixed.isEmpty ? (item, 0.5 + Rules.varietyBonus(item) + (Colors.isNeutral(item.primaryColor) ? 0.1 : 0)) : (item, score(fixed + [item]))
        }
        return ranked.sorted { $0.1 != $1.1 ? $0.1 > $1.1 : $0.0.id < $1.0.id }
    }

    private static func before(_ a: (Double, [Item]), _ b: (Double, [Item])) -> Bool {
        a.0 != b.0 ? a.0 > b.0 : a.1.map(\.id).lexicographicallyPrecedes(b.1.map(\.id))
    }

    func generate(fixed ids: [String], count: Int = 15, beam: Int = 24) throws -> [Candidate] {
        let fixed = try validateFixed(ids)
        let fixedSlots = Set(fixed.map(\.category))
        var states: [(Double, [Item])] = [(fixed.isEmpty ? 0 : score(fixed), fixed)]
        for slot in Scorer.slotOrder where !fixedSlots.contains(slot) {
            let options = bySlot[slot]!
            let req = Scorer.required.contains(slot)
            if req && options.isEmpty { return [] }
            var next: [(Double, [Item])] = []
            for (_, chosen) in states {
                if !req { next.append((score(chosen), chosen)) }
                for item in options { next.append((score(chosen + [item]), chosen + [item])) }
            }
            next.sort(by: Scorer.before)
            states = Array(next.prefix(beam))
        }
        let done = states.filter { _, its in Scorer.required.allSatisfy { c in its.contains { $0.category == c } } }.map { Candidate(items: $0.1, score: $0.0) }
        return Scorer.diversify(done, count)
    }

    static func diversify(_ cands: [Candidate], _ count: Int) -> [Candidate] {
        var pool = cands.sorted { $0.score != $1.score ? $0.score > $1.score : $0.ids.lexicographicallyPrecedes($1.ids) }
        var chosen: [Candidate] = []
        while !pool.isEmpty && chosen.count < count {
            func adjusted(_ c: Candidate) -> Double {
                c.score - 0.05 * Double(chosen.reduce(0) { $0 + Set(c.ids).intersection($1.ids).count })
            }
            var best = 0
            for k in 1..<max(pool.count, 1) where adjusted(pool[k]) > adjusted(pool[best]) { best = k }
            chosen.append(pool.remove(at: best))
        }
        return chosen
    }
}

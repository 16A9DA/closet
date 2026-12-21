import UIKit

enum Config {
    static let group = UserDefaults(suiteName: "group.com.ryn.closet") ?? .standard
}

struct APIError: LocalizedError {
    var status: Int
    var message: String
    var errorDescription: String? { message }
}

enum Coder {
    static let decoder: JSONDecoder = {
        let d = JSONDecoder()
        d.keyDecodingStrategy = .convertFromSnakeCase
        return d
    }()
    static let encoder: JSONEncoder = {
        let e = JSONEncoder()
        e.keyEncodingStrategy = .convertToSnakeCase
        return e
    }()
}

struct Brain {
    var items: [Item]
    var profile = StyleProfile()

    func suggest(fixed: [String], occasion: String? = nil, dress: Dress? = nil, count: Int = 3) async throws -> SuggestOut {
        try await run(fixed: fixed, occasion: occasion, count: count, weather: nil, dress: dress)
    }

    func run(fixed: [String], occasion: String?, count: Int, weather: Weather?, dress: Dress? = nil) async throws -> SuggestOut {
        let items = items, profile = profile
        var cands = try await Task.detached { try Scorer(items, weather: weather).generate(fixed: fixed, count: dress == nil ? 15 : 60, beam: dress == nil ? 24 : 60) }.value
        let occasion = occasion ?? dress?.rawValue
        if let dress { cands = cands.filter { dress.allows($0.items) } }
        let base = try Brain.outfits(items, fixed: fixed, occasion: occasion, count: count, weather: weather, cands: cands)
        guard Claude.ready, !cands.isEmpty else { return SuggestOut(outfits: base, aiRanked: false) }
        for _ in 0..<2 {
            guard let picks = try? await Claude.rerank(items: items, candidates: cands, fixed: fixed, occasion: occasion, weather: weather, profile: profile, want: count),
                  let out = Brain.validated(picks, items: items, fixed: fixed, weather: weather, mode: fixed.isEmpty ? .surprise : .anchor) else { continue }
            return SuggestOut(outfits: out, aiRanked: true)
        }
        return SuggestOut(outfits: base, aiRanked: false)
    }

    static func validated(_ picks: [[String: String]], items: [Item], fixed: [String], weather: Weather?, mode: Mode) -> [SuggestedOutfit]? {
        let byId = Dictionary(items.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        let scorer = Scorer(items, weather: weather)
        var out: [SuggestedOutfit] = []
        for p in picks {
            let ids = (p["ids"] ?? "").split(separator: ",").map(String.init)
            let its = ids.compactMap { byId[$0] }
            let cats = its.map(\.category)
            guard its.count == ids.count, Set(ids).count == ids.count, Set(cats).count == cats.count,
                  Scorer.required.allSatisfy(cats.contains), Set(fixed).isSubset(of: Set(ids)) else { return nil }
            out.append(SuggestedOutfit(itemIds: ids, mode: mode, title: p["title"] ?? "", occasion: p["occasion"] ?? "", reason: p["reason"] ?? "", score: (scorer.score(its) * 10000).rounded() / 10000))
        }
        return out.isEmpty ? nil : out
    }

    func weatherSuggest(lat: Double?, lon: Double?, tempC: Double?, count: Int = 3) async throws -> WeatherSuggest {
        let weather: Weather
        if let tempC { weather = Weather(tempC: tempC) }
        else if let lat, let lon { weather = try await Brain.forecast(lat: lat, lon: lon) }
        else { throw APIError(status: 422, message: "need location or temperature") }
        let r = try await run(fixed: [], occasion: nil, count: count, weather: weather)
        let info = WeatherInfo(tempC: weather.tempC, rainChance: weather.rainChance, summary: weather.summary, targetWarmth: [weather.target.0, weather.target.1])
        return WeatherSuggest(outfits: r.outfits, aiRanked: r.aiRanked, weather: info)
    }

    func rankSlot(_ slot: Category, fixed: [String]) async throws -> [RankedItem] {
        try Scorer(items).rankSlot(slot, fixed: fixed).map { RankedItem(itemId: $0.0.id, score: ($0.1 * 10000).rounded() / 10000) }
    }

    func evaluate(_ draft: Draft) async throws -> BuyResult {
        let items = items
        let cand = Item(id: "candidate", draft: draft)
        var r = await Task.detached { Buy.evaluate(items, cand) }.value
        if Claude.ready, let a = try? await Claude.advise(candidate: cand, items: items, rules: r) {
            r.verdict = a.verdict; r.reason = a.reason; r.duplicates = a.similar
        }
        return r
    }

    static func outfits(_ items: [Item], fixed: [String], occasion: String?, count: Int, weather: Weather?, cands: [Candidate]) throws -> [SuggestedOutfit] {
        let mode: Mode = fixed.isEmpty ? .surprise : .anchor
        return cands.prefix(count).map { c in
            let avg = Double(c.items.reduce(0) { $0 + $1.formality }) / Double(c.items.count)
            return SuggestedOutfit(itemIds: c.ids, mode: mode, title: "\(fixed.isEmpty ? "Look" : c.items[0].name) look",
                                   occasion: occasion ?? (avg >= 4 ? "evening" : avg >= 3 ? "smart casual" : "casual"),
                                   reason: "Colors, formality and silhouette line up.", score: (c.score * 10000).rounded() / 10000)
        }
    }

    static func forecast(lat: Double, lon: Double) async throws -> Weather {
        var c = URLComponents(string: "https://api.open-meteo.com/v1/forecast")!
        c.queryItems = [("latitude", "\(lat)"), ("longitude", "\(lon)"), ("current", "apparent_temperature,wind_speed_10m"),
                        ("hourly", "precipitation_probability"), ("forecast_days", "1"), ("timezone", "auto")].map { URLQueryItem(name: $0.0, value: $0.1) }
        var req = URLRequest(url: c.url!)
        req.timeoutInterval = 8
        guard let (data, _) = try? await URLSession.shared.data(for: req),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let cur = json["current"] as? [String: Any], let t = cur["apparent_temperature"] as? Double
        else { throw APIError(status: 502, message: "Weather unavailable. Check your connection or type a temperature.") }
        let probs = ((json["hourly"] as? [String: Any])?["precipitation_probability"] as? [Double]) ?? [0]
        return Weather(tempC: t, rainChance: Int(probs.prefix(12).max() ?? 0), windKmh: cur["wind_speed_10m"] as? Double ?? 0)
    }

    func importLink(_ url: String) async throws -> Suggested {
        guard let u = URL(string: url), ["http", "https"].contains(u.scheme) else { throw APIError(status: 422, message: "bad link") }
        var req = URLRequest(url: u)
        req.timeoutInterval = 10
        req.setValue("Mozilla/5.0 (iPhone; CPU iPhone OS 17_0 like Mac OS X)", forHTTPHeaderField: "User-Agent")
        guard let (data, resp) = try? await URLSession.shared.data(for: req), (resp as? HTTPURLResponse)?.statusCode == 200,
              let html = String(data: data.prefix(500_000), encoding: .utf8) ?? String(data: data.prefix(500_000), encoding: .isoLatin1)
        else { throw APIError(status: 422, message: "page blocked") }
        func og(_ key: String) -> String {
            let pats = ["<meta[^>]+(?:property|name)=[\"']og:\(key)[\"'][^>]*>", "<meta[^>]+og:\(key)[^>]*>"]
            for p in pats {
                guard let r = html.range(of: p, options: [.regularExpression, .caseInsensitive]) else { continue }
                let tag = String(html[r])
                guard let c = tag.range(of: "content=[\"'][^\"']*[\"']", options: [.regularExpression, .caseInsensitive]) else { continue }
                return String(tag[c]).dropFirst(9).dropLast()
                    .replacingOccurrences(of: "&amp;", with: "&").replacingOccurrences(of: "&#39;", with: "'").replacingOccurrences(of: "&quot;", with: "\"")
            }
            return ""
        }
        let title = og("title"), image = og("image")
        if title.isEmpty && image.isEmpty { throw APIError(status: 422, message: "no tags") }
        let blurb = title + " " + og("description")
        var s = Claude.ready ? ((try? await Claude.extract(images: [], text: "Product title: \(title)\nDescription: \(og("description"))")) ?? Brain.guess(from: blurb)) : Brain.guess(from: blurb)
        s.name = title
        s.imageUrl = image
        s.brand = og("site_name")
        return s
    }

    func analyze(images: [Data], ocr: String) async throws -> Suggested {
        if Claude.ready { return try await Claude.extract(images: images, text: "Item photo and or clothing tag.\nOCR text from label:\n\(ocr)") }
        return Brain.guess(from: ocr)
    }

    func importScreenshot(_ image: Data) async throws -> Suggested {
        if Claude.ready { return try await Claude.extract(images: [image], text: "Screenshot of a product page, store app, or order confirmation. Include the garment bbox.") }
        guard let img = UIImage(data: image) else { return Suggested() }
        return Brain.guess(from: await VisionKit2.ocr(img))
    }

    static let materials = ["cotton", "wool", "cashmere", "polyester", "linen", "denim", "leather", "nylon", "viscose", "silk", "fleece", "suede"]
    static let kinds: [(Category, [String])] = [
        (.outerwear, ["coat", "jacket", "parka", "puffer", "bomber", "trench"]),
        (.layer, ["sweater", "cardigan", "quarter", "knit", "hoodie", "crewneck", "fleece"]),
        (.bottom, ["jeans", "pants", "trousers", "chino", "shorts", "jogger", "cargo"]),
        (.shoes, ["sneaker", "shoe", "boot", "loafer", "derby", "trainer"]),
        (.top, ["t-shirt", "tee", "shirt", "polo", "tank", "blouse"]),
    ]

    static func guess(from text: String) -> Suggested {
        let t = text.lowercased()
        var s = Suggested()
        s.material = materials.first { t.contains($0) }
        s.category = kinds.first { $0.1.contains { t.contains($0) } }?.0
        if let r = text.range(of: "\\bsize[:\\s]+(XXS|XS|S|M|L|XL|XXL|XXXL)\\b", options: [.regularExpression, .caseInsensitive]) {
            s.size = String(text[r]).split { !$0.isLetter }.last.map { String($0).uppercased() }
        }
        return s
    }
}

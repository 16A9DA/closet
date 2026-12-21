import UIKit

enum Claude {
    static let model = "claude-haiku-5-5"
    static var key: String {
        get { UserDefaults.standard.string(forKey: "anthropicKey") ?? "" }
        set { UserDefaults.standard.set(newValue.trimmingCharacters(in: .whitespacesAndNewlines), forKey: "anthropicKey") }
    }
    static var ready: Bool { !key.isEmpty }

    static func call(system: String, content: [[String: Any]], schema: [String: Any]) async throws -> [String: Any] {
        var req = URLRequest(url: URL(string: "https://api.anthropic.com/v1/messages")!, timeoutInterval: 45)
        req.httpMethod = "POST"
        req.setValue(key, forHTTPHeaderField: "x-api-key")
        req.setValue("2023-06-01", forHTTPHeaderField: "anthropic-version")
        req.setValue("application/json", forHTTPHeaderField: "content-type")
        let body: [String: Any] = [
            "model": model, "max_tokens": 1500, "system": system,
            "messages": [["role": "user", "content": content]],
            "tools": [["name": "answer", "description": "Return the result.", "input_schema": schema]],
            "tool_choice": ["type": "tool", "name": "answer"],
        ]
        req.httpBody = try JSONSerialization.data(withJSONObject: body)
        let (data, resp) = try await URLSession.shared.data(for: req)
        let status = (resp as? HTTPURLResponse)?.statusCode ?? 0
        guard status == 200, let json = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw APIError(status: status, message: status == 401 ? "Claude key rejected. Check it in Settings." : "Claude request failed (\(status)).")
        }
        let blocks = json["content"] as? [[String: Any]] ?? []
        guard let input = blocks.first(where: { $0["type"] as? String == "tool_use" })?["input"] as? [String: Any] else {
            throw APIError(status: 502, message: "Claude returned no answer.")
        }
        return input
    }

    static func image(_ data: Data) -> [String: Any] {
        ["type": "image", "source": ["type": "base64", "media_type": "image/jpeg", "data": data.base64EncodedString()]]
    }

    static func text(_ s: String) -> [String: Any] { ["type": "text", "text": s] }

    static let rerankSchema: [String: Any] = [
        "type": "object",
        "properties": ["picks": ["type": "array", "items": [
            "type": "object",
            "properties": ["item_ids": ["type": "array", "items": ["type": "string"]], "title": ["type": "string"],
                           "occasion": ["type": "string"], "reason": ["type": "string"]],
            "required": ["item_ids", "title", "occasion", "reason"]]]],
        "required": ["picks"],
    ]

    static let fieldsSchema: [String: Any] = [
        "type": "object",
        "properties": [
            "name": ["type": "string"], "category": ["type": "string", "enum": Category.allCases.map(\.rawValue)],
            "subtype": ["type": "string"], "brand": ["type": "string"], "material": ["type": "string"], "size": ["type": "string"],
            "care": ["type": "string"], "primary_color": ["type": "string"], "secondary_colors": ["type": "array", "items": ["type": "string"]],
            "pattern": ["type": "string"], "details": ["type": "string"], "fit": ["type": "string", "enum": Fit.allCases.map(\.rawValue)],
            "formality": ["type": "integer", "minimum": 1, "maximum": 5], "warmth": ["type": "integer", "minimum": 1, "maximum": 5],
            "seasons": ["type": "array", "items": ["type": "string"]],
            "bbox": ["type": "object", "properties": ["x": ["type": "number"], "y": ["type": "number"], "w": ["type": "number"], "h": ["type": "number"]]],
        ],
    ]

    static let extractSystem = "Extract clothing item attributes. Fill only what is visible or stated; leave unknown fields out. details lists visible design features that affect where it can be worn: pockets (chest, patch, cargo), graphics, logos, prints, collar or neckline, buttons or zip, cuffs, distressing, stitching, sheen, cut. Keep it one short line. Formality must reflect the design, not just the garment type: a plain tee is 2, a tee with chest pockets, a graphic, or a logo is 1 to 2, a sleek dress shirt is 4 to 5. formality and warmth are integers 1 to 5. bbox is the garment bounding box as fractions of image width and height."

    static func extract(images: [Data], text t: String) async throws -> Suggested {
        guard ready else { throw APIError(status: 0, message: "Add your Claude key in Settings to read photos.") }
        let out = try await call(system: extractSystem, content: [Claude.text(t.isEmpty ? "Clothing item." : t)] + images.map(image), schema: fieldsSchema)
        var d = out
        if let b = out["bbox"] as? [String: Any] { d["bbox"] = b }
        let data = try JSONSerialization.data(withJSONObject: d)
        var s = try Coder.decoder.decode(Suggested.self, from: data)
        if s.name?.isEmpty ?? true { s.name = [s.primaryColor, s.subtype ?? s.category?.rawValue].compactMap { $0 }.joined(separator: " ").capitalized }
        return s
    }

    static let adviseSchema: [String: Any] = [
        "type": "object",
        "properties": ["verdict": ["type": "string", "enum": ["buy", "skip", "maybe"]], "reason": ["type": "string"],
                       "similar_ids": ["type": "array", "items": ["type": "string"]]],
        "required": ["verdict", "reason", "similar_ids"],
    ]

    static func brief(_ i: Item) -> [String: String] {
        ["id": i.id, "name": i.name, "type": i.subtype, "cat": i.category.rawValue, "color": i.primaryColor, "pattern": i.pattern,
         "fit": i.fit.rawValue, "formality": "\(i.formality)", "warmth": "\(i.warmth)", "design": i.details ?? "", "material": i.material]
    }

    static func advise(candidate: Item, items: [Item], rules: BuyResult) async throws -> (verdict: String, reason: String, similar: [String]) {
        let payload: [String: Any] = [
            "considering": brief(candidate), "wardrobe": items.prefix(120).map(brief),
            "rule_check": ["new_outfits_unlocked": rules.unlocked, "typical_for_category": rules.typical, "rule_verdict": rules.verdict],
        ]
        let sys = "You are the user's personal stylist and shopper, responsible for what goes into their wardrobe so every outfit they build looks classy and put together. They are deciding whether to buy one item. Look at their whole wardrobe and judge honestly, like a friend with taste, not a salesperson. Judge by design, not only color and type: cut, fit, pockets, graphics, formality, material, and the job the item does. Ask whether it would make at least a few strong, rule-following outfits with what they own. Style rules you always follow. Color: build around one to three colors, with neutrals (black, white, grey, navy, beige, camel, olive, brown, cream) as the base and at most one accent. Never combine several loud or clashing colors. Tonal and monochrome looks are good. Match leather tones between shoes and belt or bag. Silhouette: balance volume, so wide or balloon pants go with a fitted or tucked top, and an oversized top goes with slimmer bottoms. A long coat needs a clean line underneath. Layering: lighter to heavier, with one hero piece and the rest quiet. Formality: every piece sits within one step of the others, so no graphic tee, cargo or sporty piece in a dressy look, and no dress shoes with athletic pieces. Details: pockets, logos, graphics and distressing push a piece casual. Weather and occasion come first. Aim for a clean, classy, editorial look, the kind saved on Pinterest, not a costume. Two items do the same job only when they share color, cut, fit and formality level, and the same design family. Minor details like pocket count, stitching or a fly zip do not make an item different, so skip a near copy. A graphic, logo, print or loud design against a plain version is a different item, because the plain one is cleaner and dresses up. A plain white shirt or tee is a classic base that works with tailored jeans, trousers, boots and a coat, so it is not a copy of a graphic one. Say skip if something they own really does the same job, or if it would clash with most of their wardrobe. Say buy if it fills a real gap, such as a formality level, a cut, a color family, a season, or a missing pairing, and works with their pieces. Say maybe if it is close. List the owned item ids it overlaps with in similar_ids, empty if none. Write reason as 1 to 3 short sentences spoken to the user, naming owned items you compare against or would pair it with, and what is the same or different. No hype."
        let out = try await call(system: sys, content: [text(String(data: try JSONSerialization.data(withJSONObject: payload), encoding: .utf8) ?? "{}")], schema: adviseSchema)
        guard let v = out["verdict"] as? String, ["buy", "skip", "maybe"].contains(v), let r = out["reason"] as? String, !r.isEmpty else {
            throw APIError(status: 502, message: "Claude returned no advice.")
        }
        let ids = Set(items.map(\.id))
        return (v, r, (out["similar_ids"] as? [String] ?? []).filter(ids.contains))
    }

    static func rerank(items: [Item], candidates: [Candidate], fixed: [String], occasion: String?, weather: Weather?, profile: StyleProfile, want: Int) async throws -> [[String: String]] {
        let used = Dictionary(candidates.flatMap(\.items).map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        let wardrobe = used.values.map { ["id": $0.id, "n": $0.name, "c": $0.category.rawValue, "col": $0.primaryColor, "fit": $0.fit.rawValue, "d": $0.details ?? "", "f": "\($0.formality)", "w": "\($0.warmth)"] }
        let payload: [String: Any] = [
            "pinned": fixed, "occasion": occasion ?? "", "weather": weather?.summary ?? "", "want": want,
            "style_profile": ["fits": profile.preferredFits, "colors": profile.favoriteColors, "occasions": profile.occasions],
            "wardrobe": wardrobe, "candidates": candidates.map(\.ids),
        ]
        let sys = "You are the user's personal stylist and shopper. Choose the best outfits from the candidate lists. Each pick must use only ids from the wardrobe, include every pinned id, and keep one item per slot. Judge each item by its design details (field d), not only color and type. Style rules you always follow. Color: build around one to three colors, with neutrals (black, white, grey, navy, beige, camel, olive, brown, cream) as the base and at most one accent. Never combine several loud or clashing colors. Tonal and monochrome looks are good. Match leather tones between shoes and belt or bag. Silhouette: balance volume, so wide or balloon pants go with a fitted or tucked top, and an oversized top goes with slimmer bottoms. A long coat needs a clean line underneath. Layering: lighter to heavier, with one hero piece and the rest quiet. Formality: every piece sits within one step of the others, so no graphic tee, cargo or sporty piece in a dressy look, and no dress shoes with athletic pieces. Details: pockets, logos, graphics and distressing push a piece casual. Weather and occasion come first. Aim for a clean, classy, editorial look, the kind saved on Pinterest, not a costume. Skip any candidate that breaks these rules, and return fewer picks rather than a weak one. Give a short title, an occasion label, and a reason of at most 15 words that names the styling idea. Respect the style profile. If weather is given, favor outfits that suit it."
        let out = try await call(system: sys, content: [text(String(data: try JSONSerialization.data(withJSONObject: payload), encoding: .utf8) ?? "{}")], schema: rerankSchema)
        return (out["picks"] as? [[String: Any]] ?? []).prefix(want).map { p in
            ["ids": (p["item_ids"] as? [String] ?? []).joined(separator: ","), "title": p["title"] as? String ?? "", "occasion": p["occasion"] as? String ?? "", "reason": p["reason"] as? String ?? ""]
        }
    }
}

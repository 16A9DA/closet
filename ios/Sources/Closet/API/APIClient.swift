import Foundation

enum Config {
    static let group = UserDefaults(suiteName: "group.com.ryn.closet") ?? .standard
    static var baseURL: String {
        get { UserDefaults.standard.string(forKey: "baseURL") ?? "http://localhost:8000" }
        set { UserDefaults.standard.set(newValue, forKey: "baseURL") }
    }
    static var token: String {
        get { UserDefaults.standard.string(forKey: "token") ?? "" }
        set { UserDefaults.standard.set(newValue, forKey: "token") }
    }
}

struct APIError: LocalizedError {
    var status: Int
    var message: String
    var errorDescription: String? { "\(status): \(message)" }
}

struct Multipart {
    let boundary = UUID().uuidString
    private var body = Data()

    mutating func field(_ name: String, _ value: String) {
        body.append("--\(boundary)\r\nContent-Disposition: form-data; name=\"\(name)\"\r\n\r\n\(value)\r\n".data(using: .utf8)!)
    }

    mutating func file(_ name: String, _ data: Data, filename: String = "image.png", mime: String = "image/png") {
        body.append("--\(boundary)\r\nContent-Disposition: form-data; name=\"\(name)\"; filename=\"\(filename)\"\r\nContent-Type: \(mime)\r\n\r\n".data(using: .utf8)!)
        body.append(data)
        body.append("\r\n".data(using: .utf8)!)
    }

    var data: Data { body + "--\(boundary)--\r\n".data(using: .utf8)! }
    var contentType: String { "multipart/form-data; boundary=\(boundary)" }
}

struct APIClient {
    var baseURL: String = Config.baseURL
    var token: String = Config.token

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

    @discardableResult
    func raw(_ method: String, _ path: String, query: [URLQueryItem] = [], json: Encodable? = nil, multipart: Multipart? = nil, timeout: TimeInterval = 30) async throws -> Data {
        guard var comps = URLComponents(string: baseURL + path) else { throw APIError(status: 0, message: "bad url") }
        if !query.isEmpty { comps.queryItems = query }
        guard let url = comps.url else { throw APIError(status: 0, message: "bad url") }
        var req = URLRequest(url: url, timeoutInterval: timeout)
        req.httpMethod = method
        if !token.isEmpty { req.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization") }
        if let json {
            req.setValue("application/json", forHTTPHeaderField: "Content-Type")
            req.httpBody = try APIClient.encoder.encode(AnyEncodable(json))
        } else if let multipart {
            req.setValue(multipart.contentType, forHTTPHeaderField: "Content-Type")
            req.httpBody = multipart.data
        }
        let (data, resp) = try await URLSession.shared.data(for: req)
        let status = (resp as? HTTPURLResponse)?.statusCode ?? 0
        guard (200..<300).contains(status) else {
            throw APIError(status: status, message: String(data: data, encoding: .utf8) ?? "")
        }
        return data
    }

    func send<T: Decodable>(_ type: T.Type, _ method: String, _ path: String, query: [URLQueryItem] = [], json: Encodable? = nil, multipart: Multipart? = nil, timeout: TimeInterval = 30) async throws -> T {
        let data = try await raw(method, path, query: query, json: json, multipart: multipart, timeout: timeout)
        return try APIClient.decoder.decode(T.self, from: data)
    }

    func health() async throws { try await raw("GET", "/health", timeout: 5) }
    func items() async throws -> [Item] { try await send([Item].self, "GET", "/items") }
    func outfits() async throws -> [Outfit] { try await send([Outfit].self, "GET", "/outfits") }
    func profile() async throws -> StyleProfile { try await send(StyleProfile.self, "GET", "/style-profile") }
    func saveProfile(_ p: StyleProfile) async throws { _ = try await send(StyleProfile.self, "PUT", "/style-profile", json: p) }
    func image(_ id: String) async throws -> Data { try await raw("GET", "/items/\(id)/image") }

    func createItem(_ draft: Draft, image: Data?) async throws -> Item {
        var m = Multipart()
        m.field("data", String(data: try APIClient.encoder.encode(draft), encoding: .utf8) ?? "{}")
        if let image { m.file("image", image) }
        return try await send(Item.self, "POST", "/items", multipart: m)
    }

    func updateItem(_ id: String, _ draft: Draft) async throws -> Item {
        try await send(Item.self, "PATCH", "/items/\(id)", json: draft)
    }

    func deleteItem(_ id: String) async throws { try await raw("DELETE", "/items/\(id)") }

    func analyze(images: [Data], ocr: String) async throws -> Suggested {
        var m = Multipart()
        for i in images { m.file("images", i) }
        m.field("ocr_text", ocr)
        return try await send(Suggested.self, "POST", "/items/analyze", multipart: m, timeout: 60)
    }

    func importScreenshot(_ image: Data) async throws -> Suggested {
        var m = Multipart()
        m.file("image", image)
        return try await send(Suggested.self, "POST", "/import/screenshot", multipart: m, timeout: 60)
    }

    func importLink(_ url: String) async throws -> Suggested {
        try await send(Suggested.self, "POST", "/import/link", json: ["url": url], timeout: 30)
    }

    func suggest(fixed: [String], occasion: String? = nil, count: Int = 3) async throws -> SuggestOut {
        struct Body: Encodable { var fixedItemIds: [String]; var occasion: String?; var count: Int }
        return try await send(SuggestOut.self, "POST", "/outfits/suggest", json: Body(fixedItemIds: fixed, occasion: occasion, count: count), timeout: 20)
    }

    func rankSlot(_ slot: Category, fixed: [String]) async throws -> [RankedItem] {
        struct Body: Encodable { var slot: Category; var fixedItemIds: [String] }
        return try await send([RankedItem].self, "POST", "/outfits/rank-slot", json: Body(slot: slot, fixedItemIds: fixed))
    }

    func evaluate(_ draft: Draft) async throws -> BuyResult { try await send(BuyResult.self, "POST", "/buy/evaluate", json: draft, timeout: 30) }
    func buyIdeas() async throws -> BuyIdeas { try await send(BuyIdeas.self, "GET", "/buy/ideas", timeout: 60) }

    func weatherSuggest(lat: Double?, lon: Double?, tempC: Double?, count: Int = 3) async throws -> WeatherSuggest {
        struct Body: Encodable { var lat: Double?; var lon: Double?; var tempC: Double?; var count: Int }
        return try await send(WeatherSuggest.self, "POST", "/outfits/weather", json: Body(lat: lat, lon: lon, tempC: tempC, count: count), timeout: 30)
    }

    func saveOutfit(_ o: OutfitDraft) async throws -> Outfit { try await send(Outfit.self, "POST", "/outfits", json: o) }
    func toggleFavorite(_ id: String) async throws -> Outfit { try await send(Outfit.self, "PATCH", "/outfits/\(id)/favorite") }
    func deleteOutfit(_ id: String) async throws { try await raw("DELETE", "/outfits/\(id)") }
}

struct AnyEncodable: Encodable {
    let value: Encodable
    init(_ value: Encodable) { self.value = value }
    func encode(to encoder: Encoder) throws { try value.encode(to: encoder) }
}

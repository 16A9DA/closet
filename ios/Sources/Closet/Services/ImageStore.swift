import UIKit

final class ImageStore {
    static let shared = ImageStore()
    private let memory = NSCache<NSString, UIImage>()
    private let dir: URL = {
        let d = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0].appendingPathComponent("item-images")
        try? FileManager.default.createDirectory(at: d, withIntermediateDirectories: true)
        return d
    }()

    func cached(_ path: String) -> UIImage? {
        guard !path.isEmpty else { return nil }
        if let m = memory.object(forKey: path as NSString) { return m }
        guard let data = try? Data(contentsOf: dir.appendingPathComponent(path)), let img = UIImage(data: data) else { return nil }
        memory.setObject(img, forKey: path as NSString)
        return img
    }

    func put(_ data: Data, path: String) {
        guard !path.isEmpty else { return }
        try? data.write(to: dir.appendingPathComponent(path))
        if let img = UIImage(data: data) { memory.setObject(img, forKey: path as NSString) }
    }

    func remove(_ path: String) {
        memory.removeObject(forKey: path as NSString)
        try? FileManager.default.removeItem(at: dir.appendingPathComponent(path))
    }

    func load(_ item: Item, api: APIClient = APIClient()) async -> UIImage? {
        if let c = cached(item.imagePath) { return c }
        guard !item.imagePath.isEmpty, let data = try? await api.image(item.id) else { return nil }
        put(data, path: item.imagePath)
        return UIImage(data: data)
    }
}

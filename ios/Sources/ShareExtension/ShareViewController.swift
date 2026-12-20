import UIKit
import UniformTypeIdentifiers

final class ShareViewController: UIViewController {
    override func viewDidLoad() {
        super.viewDidLoad()
        Task { await grab() }
    }

    private func grab() async {
        let providers = (extensionContext?.inputItems as? [NSExtensionItem])?.flatMap { $0.attachments ?? [] } ?? []
        var found: String?
        for p in providers {
            if p.hasItemConformingToTypeIdentifier(UTType.url.identifier), let u = try? await p.loadItem(forTypeIdentifier: UTType.url.identifier) as? URL {
                found = u.absoluteString
                break
            }
            if p.hasItemConformingToTypeIdentifier(UTType.plainText.identifier), let t = try? await p.loadItem(forTypeIdentifier: UTType.plainText.identifier) as? String, t.hasPrefix("http") {
                found = t
                break
            }
        }
        if let found {
            UserDefaults(suiteName: "group.com.ryn.closet")?.set(found, forKey: "pendingLink")
        }
        extensionContext?.completeRequest(returningItems: nil)
    }
}

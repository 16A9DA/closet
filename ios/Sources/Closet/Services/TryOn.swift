import UIKit
import Vision

struct BodyLandmarks {
    var centerX: CGFloat
    var shoulderY: CGFloat
    var hipY: CGFloat
    var ankleY: CGFloat
    var shoulderWidth: CGFloat

    static let fallback = BodyLandmarks(centerX: 0.5, shoulderY: 0.22, hipY: 0.52, ankleY: 0.92, shoulderWidth: 0.26)

    init(centerX: CGFloat, shoulderY: CGFloat, hipY: CGFloat, ankleY: CGFloat, shoulderWidth: CGFloat) {
        self.centerX = centerX; self.shoulderY = shoulderY; self.hipY = hipY; self.ankleY = ankleY; self.shoulderWidth = shoulderWidth
    }

    init?(_ pts: [VNHumanBodyPoseObservation.JointName: CGPoint]) {
        guard let ls = pts[.leftShoulder], let rs = pts[.rightShoulder], let lh = pts[.leftHip], let rh = pts[.rightHip] else { return nil }
        let ankles = [pts[.leftAnkle], pts[.rightAnkle]].compactMap { $0 }
        let shoulderY = (ls.y + rs.y) / 2, hipY = (lh.y + rh.y) / 2
        self.init(centerX: (ls.x + rs.x + lh.x + rh.x) / 4, shoulderY: shoulderY, hipY: hipY,
                  ankleY: ankles.isEmpty ? min(0.98, hipY + (hipY - shoulderY) * 1.7) : ankles.map(\.y).reduce(0, +) / CGFloat(ankles.count),
                  shoulderWidth: max(0.12, abs(ls.x - rs.x)))
    }

    func frame(for category: Category, in size: CGSize) -> CGRect {
        let w = size.width, h = size.height
        let torso = hipY - shoulderY
        switch category {
        case .top, .layer:
            return CGRect(x: (centerX - shoulderWidth * 0.95) * w, y: (shoulderY - 0.04) * h, width: shoulderWidth * 1.9 * w, height: (torso + 0.1) * h)
        case .outerwear:
            return CGRect(x: (centerX - shoulderWidth * 1.1) * w, y: (shoulderY - 0.05) * h, width: shoulderWidth * 2.2 * w, height: (torso + 0.2) * h)
        case .bottom:
            return CGRect(x: (centerX - shoulderWidth * 0.95) * w, y: (hipY - 0.02) * h, width: shoulderWidth * 1.9 * w, height: (ankleY - hipY + 0.01) * h)
        case .shoes:
            return CGRect(x: (centerX - shoulderWidth * 0.8) * w, y: (ankleY - 0.03) * h, width: shoulderWidth * 1.6 * w, height: 0.1 * h)
        case .accessory:
            return CGRect(x: (centerX - shoulderWidth * 0.3) * w, y: (shoulderY - 0.12) * h, width: shoulderWidth * 0.6 * w, height: 0.08 * h)
        }
    }
}

protocol VirtualTryOnService {
    func render(items: [Item], bodyPhoto: UIImage?) async -> TryOnResult
}

enum TryOnResult {
    case overlay(BodyLandmarks)
    case image(UIImage)
}

struct PoseOverlayTryOn: VirtualTryOnService {
    func render(items: [Item], bodyPhoto: UIImage?) async -> TryOnResult {
        guard let bodyPhoto else { return .overlay(.fallback) }
        let pts = await VisionKit2.pose(bodyPhoto)
        return .overlay(BodyLandmarks(pts) ?? .fallback)
    }
}

import UIKit
import Vision
import CoreImage

enum VisionKit2 {
    static func upright(_ image: UIImage, maxSide: CGFloat = 1600) -> UIImage {
        let scale = min(1, maxSide / max(image.size.width, image.size.height))
        let size = CGSize(width: image.size.width * scale, height: image.size.height * scale)
        let format = UIGraphicsImageRendererFormat.default()
        format.scale = 1
        return UIGraphicsImageRenderer(size: size, format: format).image { _ in image.draw(in: CGRect(origin: .zero, size: size)) }
    }

    // VNGenerateForegroundInstanceMaskRequest finds the salient subjects; generateMaskedImage returns them on a transparent background.
    static func cutout(_ image: UIImage) async -> UIImage {
        let src = upright(image)
        return await Task.detached(priority: .userInitiated) { () -> UIImage in
            guard let cg = src.cgImage else { return src }
            let request = VNGenerateForegroundInstanceMaskRequest()
            let handler = VNImageRequestHandler(cgImage: cg)
            do {
                try handler.perform([request])
                guard let obs = request.results?.first else { return src }
                let buffer = try obs.generateMaskedImage(ofInstances: obs.allInstances, from: handler, croppedToInstancesExtent: true)
                let ci = CIImage(cvPixelBuffer: buffer)
                guard let out = CIContext().createCGImage(ci, from: ci.extent) else { return src }
                return UIImage(cgImage: out)
            } catch {
                return src
            }
        }.value
    }

    // VNRecognizeTextRequest runs on-device OCR; .accurate trades speed for quality on small tag print.
    static func ocr(_ image: UIImage) async -> String {
        let src = upright(image, maxSide: 2400)
        return await Task.detached(priority: .userInitiated) { () -> String in
            guard let cg = src.cgImage else { return "" }
            let request = VNRecognizeTextRequest()
            request.recognitionLevel = .accurate
            request.usesLanguageCorrection = true
            try? VNImageRequestHandler(cgImage: cg).perform([request])
            return (request.results ?? []).compactMap { $0.topCandidates(1).first?.string }.joined(separator: "\n")
        }.value
    }

    // VNDetectHumanBodyPoseRequest returns joints in normalized coordinates with the origin at the bottom left.
    static func pose(_ image: UIImage) async -> [VNHumanBodyPoseObservation.JointName: CGPoint] {
        let src = upright(image, maxSide: 1200)
        return await Task.detached(priority: .userInitiated) { () -> [VNHumanBodyPoseObservation.JointName: CGPoint] in
            guard let cg = src.cgImage else { return [:] }
            let request = VNDetectHumanBodyPoseRequest()
            try? VNImageRequestHandler(cgImage: cg).perform([request])
            guard let obs = request.results?.first, let pts = try? obs.recognizedPoints(.all) else { return [:] }
            return pts.filter { $0.value.confidence > 0.2 }.mapValues { CGPoint(x: $0.location.x, y: 1 - $0.location.y) }
        }.value
    }

    static func crop(_ image: UIImage, _ box: BBox) -> UIImage {
        let img = upright(image, maxSide: 3000)
        guard let cg = img.cgImage else { return img }
        let w = CGFloat(cg.width), h = CGFloat(cg.height)
        let rect = CGRect(x: box.x * w, y: box.y * h, width: box.w * w, height: box.h * h).intersection(CGRect(x: 0, y: 0, width: w, height: h))
        guard rect.width > 8, rect.height > 8, let out = cg.cropping(to: rect) else { return img }
        return UIImage(cgImage: out)
    }
}

import AppKit
import ImageIO
import UniformTypeIdentifiers

/// A 128×128 animation ready for the keyboard's screen.
struct ScreenAnimation {
    var frames: [[UInt16]]   // RGB565 pixels, row-major
    var previews: [CGImage]  // for display
    var delays: [Int]        // ms per frame

    static let side = AK820.screenSize

    enum Fit: String, CaseIterable { case fill = "Fill", fit = "Fit" }

    /// Loads a GIF (all frames) or a still image (one frame).
    static func load(url: URL, fit: Fit) -> ScreenAnimation? {
        guard let src = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
        let count = min(CGImageSourceGetCount(src), AK820.maxFrames)
        var anim = ScreenAnimation(frames: [], previews: [], delays: [])
        for i in 0..<count {
            guard let img = CGImageSourceCreateImageAtIndex(src, i, nil),
                  let (pixels, preview) = render(img, fit: fit) else { continue }
            anim.frames.append(pixels)
            anim.previews.append(preview)
            anim.delays.append(delay(src, i))
        }
        return anim.frames.isEmpty ? nil : anim
    }

    private static func delay(_ src: CGImageSource, _ i: Int) -> Int {
        guard let props = CGImageSourceCopyPropertiesAtIndex(src, i, nil) as? [CFString: Any],
              let gif = props[kCGImagePropertyGIFDictionary] as? [CFString: Any] else { return 100 }
        let d = (gif[kCGImagePropertyGIFUnclampedDelayTime] as? Double) ?? (gif[kCGImagePropertyGIFDelayTime] as? Double) ?? 0.1
        return max(30, min(500, Int((d * 1000).rounded())))
    }

    private static func render(_ img: CGImage, fit: Fit) -> ([UInt16], CGImage)? {
        let s = side
        guard let ctx = CGContext(data: nil, width: s, height: s, bitsPerComponent: 8, bytesPerRow: s * 4,
                                  space: CGColorSpaceCreateDeviceRGB(),
                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        ctx.setFillColor(CGColor(gray: 0, alpha: 1))
        ctx.fill(CGRect(x: 0, y: 0, width: s, height: s))
        ctx.interpolationQuality = .high
        let w = Double(img.width), h = Double(img.height)
        let scale = fit == .fill ? max(Double(s) / w, Double(s) / h) : min(Double(s) / w, Double(s) / h)
        let dw = w * scale, dh = h * scale
        ctx.draw(img, in: CGRect(x: (Double(s) - dw) / 2, y: (Double(s) - dh) / 2, width: dw, height: dh))
        guard let data = ctx.data, let preview = ctx.makeImage() else { return nil }
        let p = data.bindMemory(to: UInt8.self, capacity: s * s * 4)
        var out = [UInt16](repeating: 0, count: s * s)
        for i in 0..<(s * s) {
            let r = UInt16(p[i * 4]), g = UInt16(p[i * 4 + 1]), b = UInt16(p[i * 4 + 2])
            out[i] = (r >> 3) << 11 | (g >> 2) << 5 | (b >> 3)
        }
        return (out, preview)
    }
}

import CoreGraphics
import CoreImage
import Foundation

/// 256-bin histograms of an image's sRGB values: red, green, blue and luminance (Rec. 709 weights).
public struct Histogram: Equatable, Sendable {
    public let red: [Int]
    public let green: [Int]
    public let blue: [Int]
    public let luminance: [Int]
    public let pixelCount: Int

    /// Counts the pixels of `image` drawn into an sRGB bitmap whose long side is at most `maxSide`.
    public static func compute(_ image: CGImage, maxSide: Int = 400) -> Histogram {
        let scale = min(1, Double(maxSide) / Double(max(image.width, image.height)))
        let width = max(1, Int((Double(image.width) * scale).rounded()))
        let height = max(1, Int((Double(image.height) * scale).rounded()))
        var pixels = [UInt8](repeating: 0, count: width * height * 4)
        let drawn = pixels.withUnsafeMutableBytes { buffer -> Bool in
            guard let context = CGContext(
                data: buffer.baseAddress, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
                space: CGColorSpace(name: CGColorSpace.sRGB)!,
                bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
            ) else { return false }
            context.interpolationQuality = .medium
            context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
            return true
        }
        var red = [Int](repeating: 0, count: 256)
        var green = [Int](repeating: 0, count: 256)
        var blue = [Int](repeating: 0, count: 256)
        var luminance = [Int](repeating: 0, count: 256)
        guard drawn else { return Histogram(red: red, green: green, blue: blue, luminance: luminance, pixelCount: 0) }
        for offset in stride(from: 0, to: pixels.count, by: 4) {
            let r = Int(pixels[offset]), g = Int(pixels[offset + 1]), b = Int(pixels[offset + 2])
            red[r] += 1
            green[g] += 1
            blue[b] += 1
            luminance[min(255, (2126 * r + 7152 * g + 722 * b + 5000) / 10000)] += 1
        }
        return Histogram(red: red, green: green, blue: blue, luminance: luminance, pixelCount: width * height)
    }

    /// Renders `params` onto `base` at a reduced size and computes the histogram of the result.
    public static func compute(base: CGImage, params: EditParams?, maxSide: Int = 400) -> Histogram? {
        guard let params else { return compute(base, maxSide: maxSide) }
        var source = CIImage(cgImage: base)
        let scale = min(1, Double(maxSide * 2) / Double(max(base.width, base.height)))
        if scale < 1 { source = source.transformed(by: CGAffineTransform(scaleX: scale, y: scale)) }
        guard let rendered = try? EditRenderer.render(EditRenderer.apply(params, to: source)) else { return nil }
        return compute(rendered, maxSide: maxSide)
    }
}

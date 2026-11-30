import CoreGraphics
import CoreImage
import Foundation

/// Mask values (0 = no effect, 1 = full effect) of masks and the vignette, as pure functions of a point, and
/// their rasterization to a grayscale `CIImage` of the cropped image's size. Masks are smooth, so they are
/// computed on a grid of at most `maxResolution` on the long side and scaled up.
public enum MaskRaster {
    public static let maxResolution = 512

    /// Geometry of the cropped result on the rotated canvas, in canvas pixels (top-left origin, y down).
    public struct Frame: Sendable {
        public var canvasSize: CGSize
        /// Top-left corner of the crop on the canvas.
        public var cropOrigin: CGPoint
        public var cropSize: CGSize

        public init(canvasSize: CGSize, cropOrigin: CGPoint, cropSize: CGSize) {
            self.canvasSize = canvasSize
            self.cropOrigin = cropOrigin
            self.cropSize = cropSize
        }

        /// Canvas pixel of a normalized canvas point, relative to the crop's top-left corner.
        func local(_ point: CGPoint) -> CGPoint {
            CGPoint(x: point.x * canvasSize.width - cropOrigin.x, y: point.y * canvasSize.height - cropOrigin.y)
        }

        var longSide: Double { Double(max(canvasSize.width, canvasSize.height)) }
    }

    static func smoothstep(_ t: Double) -> Double {
        let c = min(max(t, 0), 1)
        return c * c * (3 - 2 * c)
    }

    // MARK: Values at a point (crop pixels, top-left origin)

    public static func value(of mask: EditMask, at p: CGPoint, frame: Frame) -> Double {
        let v: Double
        switch mask.shape {
        case .linear(let linear): v = value(of: linear, at: p, frame: frame)
        case .radial(let radial): v = value(of: radial, at: p, frame: frame)
        }
        return mask.inverted ? 1 - v : v
    }

    static func value(of linear: LinearMask, at p: CGPoint, frame: Frame) -> Double {
        let a = frame.local(linear.start), b = frame.local(linear.end)
        let dx = Double(b.x - a.x), dy = Double(b.y - a.y)
        let lengthSquared = dx * dx + dy * dy
        let px = Double(p.x - a.x), py = Double(p.y - a.y)
        guard lengthSquared > 1e-6 else { return 0 }
        let t = (px * dx + py * dy) / lengthSquared
        return 1 - smoothstep(t)
    }

    static func value(of radial: RadialMask, at p: CGPoint, frame: Frame) -> Double {
        let c = frame.local(radial.center)
        let rx = radial.radiusX * frame.longSide, ry = radial.radiusY * frame.longSide
        guard rx > 1e-6, ry > 1e-6 else { return 0 }
        // Undo the clockwise (y-down) rotation of the ellipse.
        let theta = -radial.angle * .pi / 180
        let x = Double(p.x - c.x), y = Double(p.y - c.y)
        let lx = x * cos(theta) - y * sin(theta)
        let ly = x * sin(theta) + y * cos(theta)
        let r = ((lx / rx) * (lx / rx) + (ly / ry) * (ly / ry)).squareRoot()
        let inner = 1 - min(max(radial.feather, 0), 100) / 100
        if r <= inner { return 1 }
        if r >= 1 { return 0 }
        return 1 - smoothstep((r - inner) / (1 - inner))
    }

    /// Strength of the vignette shape (0 in the centre, 1 at the edges), independent of `amount`.
    public static func vignetteShape(_ vignette: Vignette, at p: CGPoint, size: CGSize) -> Double {
        let halfW = Double(size.width) / 2, halfH = Double(size.height) / 2
        guard halfW > 0, halfH > 0 else { return 0 }
        let roundness = min(max(vignette.roundness, -100), 100) / 100
        var a = halfW, b = halfH, exponent = 2.0
        if roundness >= 0 {
            let m = min(halfW, halfH)
            a = halfW + (m - halfW) * roundness
            b = halfH + (m - halfH) * roundness
        } else {
            exponent = 2 + -roundness * 6
        }
        let x = abs(Double(p.x) - halfW) / a, y = abs(Double(p.y) - halfH) / b
        let d = pow(pow(x, exponent) + pow(y, exponent), 1 / exponent)
        let mid = min(max(vignette.midpoint, 0), 100) / 100
        let feather = min(max(vignette.feather, 0), 100) / 100
        let inner = 0.25 + mid * 0.9
        let width = 0.05 + feather * 0.9
        return smoothstep((d - inner) / width)
    }

    // MARK: Rasterization

    /// A grayscale mask covering (0, 0, size) in Core Image coordinates, from `value` evaluated at crop pixels
    /// (top-left origin). Values are clamped to 0...1.
    static func image(size: CGSize, _ value: (CGPoint) -> Double) -> CIImage {
        let long = max(size.width, size.height)
        guard long > 0 else { return CIImage.empty() }
        let scale = min(1, Double(maxResolution) / Double(long))
        let width = max(1, Int((Double(size.width) * scale).rounded()))
        let height = max(1, Int((Double(size.height) * scale).rounded()))
        let sx = Double(size.width) / Double(width), sy = Double(size.height) / Double(height)
        var values = [Float32](repeating: 0, count: width * height)
        for row in 0..<height {
            let y = (Double(row) + 0.5) * sy
            for column in 0..<width {
                let x = (Double(column) + 0.5) * sx
                values[row * width + column] = Float32(min(max(value(CGPoint(x: x, y: y)), 0), 1))
            }
        }
        let data = values.withUnsafeBufferPointer { Data(buffer: $0) }
        // Bitmap rows run top to bottom, as in a CGImage.
        let raster = CIImage(
            bitmapData: data, bytesPerRow: width * MemoryLayout<Float32>.size,
            size: CGSize(width: width, height: height), format: .Lf, colorSpace: nil
        )
        return raster.clampedToExtent()
            .transformed(by: CGAffineTransform(scaleX: sx, y: sy))
            .cropped(to: CGRect(origin: .zero, size: size))
    }
}

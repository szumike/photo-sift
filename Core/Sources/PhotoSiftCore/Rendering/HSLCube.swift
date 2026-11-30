import CoreImage
import Foundation

/// HSL adjustments as a colour lookup cube on gamma-encoded sRGB values.
/// - Bands overlap: each band's weight is a raised cosine reaching `bandReach` times the distance to its
///   neighbour on each side, so a slider also catches colours halfway to the next band (yellow-green foliage
///   for "Zielony"). Weights are not normalized; the summed shift is clamped to ±100.
/// - Only near-greys are protected: the effect ramps up to full by a chroma of `greyProtection`.
/// - Luminance and positive saturation use a curve that is steep at 0 and flat at 1 (`lift`), so dark and
///   muted colours move noticeably and nothing clips; saturation -100 gives grey.
public enum HSLCube {
    static let dimension = 32
    /// Hue shift in degrees at ±100.
    public static let maxHueShift = 30.0
    /// A band reaches this many times the distance to its neighbouring band centre.
    public static let bandReach = 1.5
    /// Chroma (max - min of RGB, 0...1) from which colours get the full effect.
    public static let greyProtection = 0.08
    /// Slope of the luminance curve at black for ±100, in stops (the curve's gain is 2^(±stops)).
    public static let luminanceStops = 1.0
    /// Same for saturation +100.
    public static let saturationStops = 1.5

    /// Weight of each band (0...1) for a hue in degrees.
    static func weights(hue: Double) -> [Double] {
        let bands = HSLAdjustments.Band.allCases
        let h = (hue.truncatingRemainder(dividingBy: 360) + 360).truncatingRemainder(dividingBy: 360)
        return bands.indices.map { index in
            let centre = bands[index].hue
            let next = bands[(index + 1) % bands.count].hue
            let previous = bands[(index + bands.count - 1) % bands.count].hue
            // Signed distance from the centre, wrapped to -180...180.
            var d = h - centre
            if d > 180 { d -= 360 }
            if d < -180 { d += 360 }
            let gap = d >= 0
                ? (next - centre + 360).truncatingRemainder(dividingBy: 360)
                : (centre - previous + 360).truncatingRemainder(dividingBy: 360)
            let reach = gap * bandReach
            guard abs(d) < reach else { return 0 }
            let c = cos(.pi / 2 * abs(d) / reach)
            return c * c
        }
    }

    /// x·a / (1 + x·(a − 1)): 0 and 1 stay, slope a at 0. Brightens (a > 1) or darkens (a < 1) without clipping.
    static func lift(_ x: Double, gain a: Double) -> Double {
        let denominator = 1 + x * (a - 1)
        return denominator > 0 ? x * a / denominator : x
    }

    /// The adjusted colour (gamma-encoded sRGB, 0...1).
    public static func adjust(r: Double, g: Double, b: Double, _ hsl: HSLAdjustments) -> (Double, Double, Double) {
        let maxC = max(r, g, b), minC = min(r, g, b)
        let chroma = maxC - minC
        guard chroma > 1e-6 else { return (r, g, b) }
        var l = (maxC + minC) / 2
        var s = chroma / (1 - abs(2 * l - 1))
        var h: Double
        if maxC == r {
            h = ((g - b) / chroma).truncatingRemainder(dividingBy: 6)
        } else if maxC == g {
            h = (b - r) / chroma + 2
        } else {
            h = (r - g) / chroma + 4
        }
        h *= 60
        if h < 0 { h += 360 }

        let w = weights(hue: h)
        let protection = MaskRaster.smoothstep(chroma / greyProtection)
        func sum(_ values: [Double]) -> Double {
            let total = zip(w, values).reduce(0) { $0 + $1.0 * $1.1 } / 100
            return min(max(total, -1), 1) * protection
        }
        let hueShift = sum(hsl.hue), satShift = sum(hsl.saturation), lumShift = sum(hsl.luminance)

        h += hueShift * maxHueShift
        s = satShift >= 0 ? lift(s, gain: pow(2, satShift * saturationStops)) : s * (1 + satShift)
        s = min(max(s, 0), 1)
        l = min(max(lift(l, gain: pow(2, lumShift * luminanceStops)), 0), 1)
        return hslToRGB(h: h, s: s, l: l)
    }

    static func hslToRGB(h: Double, s: Double, l: Double) -> (Double, Double, Double) {
        let c = (1 - abs(2 * l - 1)) * s
        let hp = ((h.truncatingRemainder(dividingBy: 360) + 360).truncatingRemainder(dividingBy: 360)) / 60
        let x = c * (1 - abs(hp.truncatingRemainder(dividingBy: 2) - 1))
        let (r1, g1, b1): (Double, Double, Double)
        switch hp {
        case ..<1: (r1, g1, b1) = (c, x, 0)
        case ..<2: (r1, g1, b1) = (x, c, 0)
        case ..<3: (r1, g1, b1) = (0, c, x)
        case ..<4: (r1, g1, b1) = (0, x, c)
        case ..<5: (r1, g1, b1) = (x, 0, c)
        default: (r1, g1, b1) = (c, 0, x)
        }
        let m = l - c / 2
        return (r1 + m, g1 + m, b1 + m)
    }

    private static let lock = NSLock()
    nonisolated(unsafe) private static var cached: (hsl: HSLAdjustments, data: Data)?

    /// RGBA float cube data for `CIColorCubeWithColorSpace`; the last one is cached (a slider drag repeats it).
    static func cubeData(_ hsl: HSLAdjustments) -> Data {
        lock.lock()
        defer { lock.unlock() }
        if let cached, cached.hsl == hsl { return cached.data }
        let n = dimension
        var values = [Float32]()
        values.reserveCapacity(n * n * n * 4)
        for bi in 0..<n {
            for gi in 0..<n {
                for ri in 0..<n {
                    let (r, g, b) = adjust(
                        r: Double(ri) / Double(n - 1), g: Double(gi) / Double(n - 1), b: Double(bi) / Double(n - 1), hsl
                    )
                    values += [Float32(r), Float32(g), Float32(b), 1]
                }
            }
        }
        let data = values.withUnsafeBufferPointer { Data(buffer: $0) }
        cached = (hsl, data)
        return data
    }

    static func apply(_ hsl: HSLAdjustments, to image: CIImage) -> CIImage {
        guard !hsl.isIdentity else { return image }
        let filter = CIFilter(name: "CIColorCubeWithColorSpace")!
        filter.setValue(image, forKey: kCIInputImageKey)
        filter.setValue(dimension, forKey: "inputCubeDimension")
        filter.setValue(cubeData(hsl), forKey: "inputCubeData")
        filter.setValue(CGColorSpace(name: CGColorSpace.sRGB)!, forKey: kCIInputColorSpaceKey)
        return filter.outputImage ?? image
    }
}

import CoreGraphics
import CoreImage
import Foundation

/// Core Image edit pipeline shared by preview and export:
/// EXIF orientation, rotation by `angle` about the centre, crop, temperature, tint, exposure, clarity, contrast,
/// highlights and shadows, tone curves, vibrance.
public enum EditRenderer {
    /// Slider (-100...100) to colour mapping constants. Kept here so the whole app shares one mapping.
    public enum WhiteBalance {
        public static let neutralKelvin = 6500.0
        /// Kelvin shift of the target white point at a slider value of 100 (positive = warmer).
        public static let kelvinSpan = 2000.0
        /// Tint shift of the target white point at a slider value of 100 (positive = more magenta).
        public static let tintSpan = 50.0
        /// Temperature slider limit. Within ±100 the mapping is linear in Kelvin (unchanged since 0.1, so saved
        /// edits render the same); beyond it the target moves linearly in mireds up to these extremes.
        public static let temperatureLimit = 200.0
        public static let warmestKelvin = 3000.0
        public static let coolestKelvin = 15000.0

        public static func targetKelvin(temperature: Double) -> Double {
            let t = min(max(temperature, -temperatureLimit), temperatureLimit)
            guard abs(t) > 100 else { return neutralKelvin - t / 100 * kelvinSpan }
            let edgeKelvin = neutralKelvin - (t > 0 ? 1 : -1) * kelvinSpan
            let extremeKelvin = t > 0 ? warmestKelvin : coolestKelvin
            let fraction = (abs(t) - 100) / (temperatureLimit - 100)
            let mired = 1e6 / edgeKelvin + (1e6 / extremeKelvin - 1e6 / edgeKelvin) * fraction
            return 1e6 / mired
        }

        public static func targetNeutral(temperature: Double, tint: Double) -> CIVector {
            // Core Image treats the target as the white point the scene is lit by, so a lower
            // Kelvin target renders the image warmer.
            CIVector(x: targetKelvin(temperature: temperature), y: -tint / 100 * tintSpan)
        }
    }

    /// Contrast slider (-100...100) as an S-curve on gamma-encoded sRGB values: a blend of the identity and
    /// smoothstep, pivoting on mid-grey. Black and white stay in place, so nothing clips, and the curve stays
    /// monotonic over the whole range (positive steepens the midtones, negative flattens them).
    public enum Contrast {
        static let samples = 256

        public static func curve(_ x: Double, contrast: Double) -> Double {
            let weight = min(max(contrast / 100, -1), 1)
            let c = min(max(x, 0), 1)
            let smooth = c * c * (3 - 2 * c)
            return c + weight * (smooth - c)
        }

        static func curvesData(contrast: Double) -> Data {
            var values: [Float32] = []
            values.reserveCapacity(samples * 3)
            for index in 0..<samples {
                let y = Float32(curve(Double(index) / Double(samples - 1), contrast: contrast))
                values += [y, y, y]
            }
            return values.withUnsafeBufferPointer { Data(buffer: $0) }
        }
    }

    /// Clarity slider (-100...100): positive is an unsharp mask with a large radius on gamma-encoded values
    /// (local contrast), negative mixes in the blurred image (softening).
    public enum Clarity {
        /// Blur radius as a fraction of the (cropped) image's long side, so preview and export match.
        public static let radiusFraction = 0.012
        /// Unsharp-mask intensity at +100.
        public static let maxIntensity = 0.7
        /// Share of the blurred image at -100.
        public static let maxSoftening = 0.5
    }

    /// Tone curves sampled for `CIColorCurves` (on gamma-encoded sRGB values).
    public enum Curves {
        static let samples = 1024

        static func curvesData(_ curves: ToneCurves) -> Data {
            var values: [Float32] = []
            values.reserveCapacity(samples * 3)
            for index in 0..<samples {
                let x = Double(index) / Double(samples - 1)
                values += [
                    Float32(curves.value(x, channel: .red)),
                    Float32(curves.value(x, channel: .green)),
                    Float32(curves.value(x, channel: .blue)),
                ]
            }
            return values.withUnsafeBufferPointer { Data(buffer: $0) }
        }
    }

    /// Vibrance slider (-100...100) to the `CIVibrance` amount (-1...1).
    public enum Vibrance {
        public static func amount(_ vibrance: Double) -> Double { min(max(vibrance / 100, -1), 1) }
    }

    /// Slider (-100...100) to highlights/shadows mapping constants.
    public enum HighlightsShadows {
        /// `CIHighlightShadowAdjust` radius as a fraction of the (cropped) image's long side. Radii are in
        /// pixels, so scaling with the image keeps the screen-sized preview and the export the same.
        public static let radiusFraction = 0.01
        /// `CIToneCurve` midtone-ish points of the highlights +100 curve: the y offset at x = 0.5 and 0.75.
        public static let brightenOffsetAtHalf = 0.03
        public static let brightenOffsetAtThreeQuarters = 0.08

        public static func shadowAmount(_ shadows: Double) -> Double { shadows / 100 }
        /// Input of `CIHighlightShadowAdjust` for highlights in -100...0 (1 = untouched, 0 = full recovery).
        public static func highlightAmount(_ highlights: Double) -> Double { 1 + highlights / 100 }
    }

    public enum RenderError: Error {
        case unreadableImage
        case renderFailed
    }

    // CIContext is documented as thread safe.
    private static let context = CIContext()

    /// Loads a JPEG with its EXIF orientation applied.
    public static func loadOriented(from url: URL) throws -> CIImage {
        guard let image = CIImage(contentsOf: url, options: [.applyOrientationProperty: true]) else {
            throw RenderError.unreadableImage
        }
        return image
    }

    /// Applies `params` to an already oriented image. The result's extent starts at the origin.
    public static func apply(_ params: EditParams, to oriented: CIImage) -> CIImage {
        let size = oriented.extent.size
        var image = oriented.transformed(by: CGAffineTransform(
            translationX: -oriented.extent.origin.x, y: -oriented.extent.origin.y
        ))

        if params.angle != 0 {
            // Core Image is y-up, so a clockwise-on-screen rotation is a negative angle.
            let theta = -params.angle * .pi / 180
            image = image.transformed(by: CGAffineTransform(translationX: -size.width / 2, y: -size.height / 2)
                .concatenating(CGAffineTransform(rotationAngle: theta))
                .concatenating(CGAffineTransform(translationX: size.width / 2, y: size.height / 2)))
        }

        let crop = pixelCrop(params.crop, in: size)
        image = image.cropped(to: crop)
            .transformed(by: CGAffineTransform(translationX: -crop.minX, y: -crop.minY))

        if params.temperature != 0 || params.tint != 0 {
            let filter = CIFilter(name: "CITemperatureAndTint")!
            filter.setValue(image, forKey: kCIInputImageKey)
            filter.setValue(CIVector(x: WhiteBalance.neutralKelvin, y: 0), forKey: "inputNeutral")
            filter.setValue(
                WhiteBalance.targetNeutral(temperature: params.temperature, tint: params.tint),
                forKey: "inputTargetNeutral"
            )
            image = filter.outputImage ?? image
        }
        if params.exposure != 0 {
            let filter = CIFilter(name: "CIExposureAdjust")!
            filter.setValue(image, forKey: kCIInputImageKey)
            filter.setValue(params.exposure, forKey: kCIInputEVKey)
            image = filter.outputImage ?? image
        }
        image = adjustClarity(image, clarity: params.clarity)
        if params.contrast != 0 {
            let filter = CIFilter(name: "CIColorCurves")!
            filter.setValue(image, forKey: kCIInputImageKey)
            filter.setValue(Contrast.curvesData(contrast: params.contrast), forKey: "inputCurvesData")
            filter.setValue(CIVector(x: 0, y: 1), forKey: "inputCurvesDomain")
            filter.setValue(CGColorSpace(name: CGColorSpace.sRGB)!, forKey: kCIInputColorSpaceKey)
            image = filter.outputImage ?? image
        }
        image = adjustHighlightsShadows(image, highlights: params.highlights, shadows: params.shadows)
        if !params.curves.isIdentity {
            let filter = CIFilter(name: "CIColorCurves")!
            filter.setValue(image, forKey: kCIInputImageKey)
            filter.setValue(Curves.curvesData(params.curves), forKey: "inputCurvesData")
            filter.setValue(CIVector(x: 0, y: 1), forKey: "inputCurvesDomain")
            filter.setValue(CGColorSpace(name: CGColorSpace.sRGB)!, forKey: kCIInputColorSpaceKey)
            image = filter.outputImage ?? image
        }
        if params.vibrance != 0 {
            let filter = CIFilter(name: "CIVibrance")!
            filter.setValue(image, forKey: kCIInputImageKey)
            filter.setValue(Vibrance.amount(params.vibrance), forKey: kCIInputAmountKey)
            image = filter.outputImage ?? image
        }
        return image
    }

    private static func adjustClarity(_ input: CIImage, clarity: Double) -> CIImage {
        guard clarity != 0 else { return input }
        let extent = input.extent
        let radius = Clarity.radiusFraction * max(extent.width, extent.height)
        let amount = min(max(clarity / 100, -1), 1)
        let encoded = input.applyingFilter("CILinearToSRGBToneCurve").clampedToExtent()
        let adjusted: CIImage
        if amount > 0 {
            adjusted = encoded.applyingFilter("CIUnsharpMask", parameters: [
                kCIInputRadiusKey: radius,
                kCIInputIntensityKey: amount * Clarity.maxIntensity,
            ])
        } else {
            let blurred = encoded.applyingGaussianBlur(sigma: radius)
            adjusted = encoded.applyingFilter("CIMix", parameters: [
                kCIInputBackgroundImageKey: blurred,
                kCIInputAmountKey: 1 + amount * Clarity.maxSoftening,
            ])
        }
        return adjusted.applyingFilter("CISRGBToneCurveToLinear").cropped(to: extent)
    }

    private static func adjustHighlightsShadows(_ input: CIImage, highlights: Double, shadows: Double) -> CIImage {
        guard highlights != 0 || shadows != 0 else { return input }
        var image = input
        if shadows != 0 || highlights < 0 {
            let filter = CIFilter(name: "CIHighlightShadowAdjust")!
            filter.setValue(image, forKey: kCIInputImageKey)
            filter.setValue(HighlightsShadows.shadowAmount(shadows), forKey: "inputShadowAmount")
            filter.setValue(HighlightsShadows.highlightAmount(min(highlights, 0)), forKey: "inputHighlightAmount")
            filter.setValue(HighlightsShadows.radiusFraction * max(image.extent.width, image.extent.height), forKey: kCIInputRadiusKey)
            image = filter.outputImage ?? image
        }
        if highlights > 0 {
            let h = highlights / 100
            let filter = CIFilter(name: "CIToneCurve")!
            filter.setValue(image, forKey: kCIInputImageKey)
            filter.setValue(CIVector(x: 0, y: 0), forKey: "inputPoint0")
            filter.setValue(CIVector(x: 0.25, y: 0.25), forKey: "inputPoint1")
            filter.setValue(CIVector(x: 0.5, y: 0.5 + HighlightsShadows.brightenOffsetAtHalf * h), forKey: "inputPoint2")
            filter.setValue(CIVector(x: 0.75, y: 0.75 + HighlightsShadows.brightenOffsetAtThreeQuarters * h), forKey: "inputPoint3")
            filter.setValue(CIVector(x: 1, y: 1), forKey: "inputPoint4")
            image = filter.outputImage ?? image
        }
        return image
    }

    /// Renders the edited JPEG at `url` to a bitmap.
    public static func render(url: URL, params: EditParams) throws -> CGImage {
        try render(apply(params, to: loadOriented(from: url)))
    }

    public static func render(_ image: CIImage) throws -> CGImage {
        guard let cgImage = context.createCGImage(image, from: image.extent) else {
            throw RenderError.renderFailed
        }
        return cgImage
    }

    /// Crop in canvas pixels, converted from the normalized top-left rect to Core Image's bottom-left origin.
    private static func pixelCrop(_ crop: CGRect, in size: CGSize) -> CGRect {
        let x = (crop.minX * size.width).rounded()
        let width = (crop.width * size.width).rounded()
        let height = (crop.height * size.height).rounded()
        let top = (crop.minY * size.height).rounded()
        return CGRect(x: x, y: size.height - top - height, width: width, height: height)
    }
}

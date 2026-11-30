import CoreGraphics
import CoreImage
import Foundation
import Testing

@testable import PhotoSiftCore

@Suite struct LocalAdjustmentsTests {
    private let size = CGSize(width: 600, height: 400)
    private var frame: MaskRaster.Frame {
        MaskRaster.Frame(canvasSize: size, cropOrigin: .zero, cropSize: size)
    }

    // MARK: Mask values

    @Test func linearMaskIsFullAtStartAndNoneAtEnd() {
        let mask = EditMask(shape: .linear(LinearMask(start: CGPoint(x: 0.5, y: 0), end: CGPoint(x: 0.5, y: 0.5))))
        #expect(MaskRaster.value(of: mask, at: CGPoint(x: 300, y: 0), frame: frame) == 1)
        #expect(MaskRaster.value(of: mask, at: CGPoint(x: 10, y: 300), frame: frame) == 0)
        let middle = MaskRaster.value(of: mask, at: CGPoint(x: 300, y: 100), frame: frame)
        #expect(abs(middle - 0.5) < 1e-9)
    }

    @Test func invertedMaskIsTheComplement() {
        var mask = EditMask(shape: .linear(LinearMask(start: CGPoint(x: 0, y: 0.5), end: CGPoint(x: 0.5, y: 0.5))))
        mask.inverted = true
        #expect(MaskRaster.value(of: mask, at: CGPoint(x: 0, y: 200), frame: frame) == 0)
        #expect(MaskRaster.value(of: mask, at: CGPoint(x: 500, y: 200), frame: frame) == 1)
    }

    @Test func radialMaskFadesFromInnerToOuterEllipse() {
        // Radius 0.25 of the 600 px long side = 150 px; feather 50 → full inside 75 px.
        let mask = EditMask(shape: .radial(RadialMask(center: CGPoint(x: 0.5, y: 0.5), radiusX: 0.25, radiusY: 0.25, feather: 50)))
        #expect(MaskRaster.value(of: mask, at: CGPoint(x: 300, y: 200), frame: frame) == 1)
        #expect(MaskRaster.value(of: mask, at: CGPoint(x: 370, y: 200), frame: frame) == 1)
        let fading = MaskRaster.value(of: mask, at: CGPoint(x: 410, y: 200), frame: frame)
        #expect(fading > 0 && fading < 1)
        #expect(MaskRaster.value(of: mask, at: CGPoint(x: 451, y: 200), frame: frame) == 0)
    }

    @Test func radialMaskRotationTurnsTheEllipse() {
        let wide = RadialMask(center: CGPoint(x: 0.5, y: 0.5), radiusX: 0.25, radiusY: 0.05, feather: 0)
        var turned = wide
        turned.angle = 90
        let below = CGPoint(x: 300, y: 300)
        #expect(MaskRaster.value(of: EditMask(shape: .radial(wide)), at: below, frame: frame) == 0)
        #expect(MaskRaster.value(of: EditMask(shape: .radial(turned)), at: below, frame: frame) == 1)
    }

    @Test func maskFollowsTheCropOrigin() {
        // Canvas point (0.5, 0.5) is crop pixel (100, 100) when the crop starts at (200, 100).
        let cropped = MaskRaster.Frame(canvasSize: size, cropOrigin: CGPoint(x: 200, y: 100), cropSize: CGSize(width: 300, height: 200))
        let mask = EditMask(shape: .radial(RadialMask(center: CGPoint(x: 0.5, y: 0.5), radiusX: 0.02, radiusY: 0.02, feather: 0)))
        #expect(MaskRaster.value(of: mask, at: CGPoint(x: 100, y: 100), frame: cropped) == 1)
        #expect(MaskRaster.value(of: mask, at: CGPoint(x: 150, y: 100), frame: cropped) == 0)
    }

    @Test func vignetteShapeIsZeroInTheCentreAndStrongInTheCorners() {
        for roundness in [-100.0, 0, 100] {
            let vignette = Vignette(amount: -50, roundness: roundness)
            #expect(MaskRaster.vignetteShape(vignette, at: CGPoint(x: 300, y: 200), size: size) == 0)
            #expect(MaskRaster.vignetteShape(vignette, at: CGPoint(x: 0, y: 0), size: size) > 0.8)
        }
    }

    // MARK: Rendering

    private func gray(_ value: CGFloat = 0.5) -> CIImage {
        CIImage(color: CIColor(red: value, green: value, blue: value)).cropped(to: CGRect(origin: .zero, size: size))
    }

    /// Mean of R, G, B (0...255) at a pixel, top-left origin.
    private func brightness(_ image: CGImage, x: Int, y: Int) throws -> Double {
        let pixels = try rgba(image)
        let index = (y * image.width + x) * 4
        return (Double(pixels[index]) + Double(pixels[index + 1]) + Double(pixels[index + 2])) / 3
    }

    @Test func linearMaskBrightensOnlyItsStartSide() throws {
        var mask = EditMask(shape: .linear(LinearMask(start: CGPoint(x: 0.5, y: 0.1), end: CGPoint(x: 0.5, y: 0.4))))
        mask.adjustments.exposure = 1
        var params = EditParams.identity(for: size)
        params.masks = [mask]
        let plain = try EditRenderer.render(gray())
        let edited = try EditRenderer.render(EditRenderer.apply(params, to: gray()))
        #expect(try brightness(edited, x: 300, y: 10) > brightness(plain, x: 300, y: 10) + 20)
        #expect(abs(try brightness(edited, x: 300, y: 390) - brightness(plain, x: 300, y: 390)) < 2)
    }

    @Test func switchedOffMaskChangesNothing() throws {
        var mask = EditMask(shape: .linear(LinearMask(start: CGPoint(x: 0.5, y: 0.1), end: CGPoint(x: 0.5, y: 0.4))))
        mask.adjustments.exposure = 1
        mask.enabled = false
        var params = EditParams.identity(for: size)
        params.masks = [mask]
        let plain = try rgba(EditRenderer.render(gray()))
        let edited = try rgba(EditRenderer.render(EditRenderer.apply(params, to: gray())))
        #expect(plain == edited)
    }

    @Test func maskSavedWithoutEnabledFieldIsOn() throws {
        let json = #"[{"adjustments":{"clarity":0,"contrast":0,"exposure":1,"highlights":0,"saturation":0,"shadows":0,"temperature":0,"tint":0,"vibrance":0},"id":"6F9619FF-8B86-D011-B42D-00C04FC964FF","inverted":false,"shape":{"linear":{"_0":{"end":[0.5,0.5],"start":[0.5,0]}}}}]"#
        let masks = try #require([EditMask].parse(json))
        #expect(masks.first?.enabled == true)
    }

    @Test func maskWithoutSettingsChangesNothing() throws {
        var params = EditParams.identity(for: size)
        params.masks = [EditMask.defaultLinear(in: params.crop)]
        let plain = try rgba(EditRenderer.render(gray()))
        let edited = try rgba(EditRenderer.render(EditRenderer.apply(params, to: gray())))
        #expect(plain == edited)
    }

    @Test func darkVignetteDarkensCornersNotCentre() throws {
        var params = EditParams.identity(for: size)
        params.vignette.amount = -100
        let plain = try EditRenderer.render(gray())
        let edited = try EditRenderer.render(EditRenderer.apply(params, to: gray()))
        #expect(try brightness(edited, x: 1, y: 1) < 10)
        #expect(abs(try brightness(edited, x: 300, y: 200) - brightness(plain, x: 300, y: 200)) < 2)
    }

    @Test func maskOverlayTintsTheMaskRed() throws {
        let mask = EditMask(shape: .linear(LinearMask(start: CGPoint(x: 0.5, y: 0), end: CGPoint(x: 0.5, y: 0.2))))
        var params = EditParams.identity(for: size)
        params.masks = [mask]
        let image = try EditRenderer.render(EditRenderer.apply(params, to: gray(), maskOverlay: mask.id))
        let pixels = try rgba(image)
        let top = 5 * image.width * 4 + 300 * 4
        #expect(Int(pixels[top]) > Int(pixels[top + 2]) + 40)
        let bottom = 390 * image.width * 4 + 300 * 4
        #expect(abs(Int(pixels[bottom]) - Int(pixels[bottom + 2])) < 3)
    }

    // MARK: HSL

    @Test func eachBandIsFullAtItsCentreAndOverlapsItsNeighbours() {
        for band in HSLAdjustments.Band.allCases {
            let w = HSLCube.weights(hue: band.hue)
            #expect(abs(w[band.rawValue] - 1) < 1e-9)
            #expect(w.allSatisfy { $0 >= 0 && $0 <= 1 })
        }
        // Yellow-green foliage (about 82°) is mostly caught by "Zielony" as well as "Żółty".
        let foliage = HSLCube.weights(hue: 82)
        #expect(foliage[HSLAdjustments.Band.green.rawValue] > 0.5)
        #expect(foliage[HSLAdjustments.Band.yellow.rawValue] > 0.5)
        // Red is far from blue.
        #expect(HSLCube.weights(hue: 0)[HSLAdjustments.Band.blue.rawValue] == 0)
    }

    @Test func greenLuminanceDarkensDarkFoliage() {
        var hsl = HSLAdjustments()
        hsl[.luminance, .green] = -100
        let (r, g, b) = HSLCube.adjust(r: 0.22, g: 0.28, b: 0.12, hsl)
        let before = (0.28 + 0.12) / 2, after = (max(r, g, b) + min(r, g, b)) / 2
        #expect(after < before * 0.8)
    }

    @Test func liftKeepsEndsAndIsMonotonic() {
        for gain in [0.5, 1, 2.8] {
            #expect(HSLCube.lift(0, gain: gain) == 0)
            #expect(abs(HSLCube.lift(1, gain: gain) - 1) < 1e-12)
            var last = -1.0
            for i in 0...20 {
                let y = HSLCube.lift(Double(i) / 20, gain: gain)
                #expect(y >= last)
                last = y
            }
        }
    }

    @Test func hslLeavesGreysAlone() {
        var hsl = HSLAdjustments()
        for band in HSLAdjustments.Band.allCases {
            hsl[.saturation, band] = 100
            hsl[.luminance, band] = -100
            hsl[.hue, band] = 100
        }
        let (r, g, b) = HSLCube.adjust(r: 0.4, g: 0.4, b: 0.4, hsl)
        #expect(r == 0.4 && g == 0.4 && b == 0.4)
    }

    @Test func blueLuminanceDarkensBlueButNotRed() {
        var hsl = HSLAdjustments()
        hsl[.luminance, .blue] = -100
        let blue = HSLCube.adjust(r: 0.2, g: 0.3, b: 0.9, hsl)
        #expect(blue.2 < 0.8)
        let red = HSLCube.adjust(r: 0.9, g: 0.2, b: 0.2, hsl)
        #expect(abs(red.0 - 0.9) < 1e-9 && abs(red.1 - 0.2) < 1e-9)
    }

    @Test func redSaturationMinus100GivesGrey() {
        var hsl = HSLAdjustments()
        hsl[.saturation, .red] = -100
        let (r, g, b) = HSLCube.adjust(r: 0.8, g: 0.1, b: 0.1, hsl)
        #expect(abs(r - g) < 1e-9 && abs(g - b) < 1e-9)
    }

    @Test func saturationMinus100GivesBlackAndWhite() throws {
        var params = EditParams.identity(for: size)
        params.saturation = -100
        let red = CIImage(color: CIColor(red: 0.8, green: 0.2, blue: 0.2)).cropped(to: CGRect(origin: .zero, size: size))
        let pixels = try rgba(EditRenderer.render(EditRenderer.apply(params, to: red)))
        #expect(abs(Int(pixels[0]) - Int(pixels[1])) <= 2 && abs(Int(pixels[1]) - Int(pixels[2])) <= 2)
        #expect(!params.isIdentity)
    }

    @Test func hslCubeRendersAndKeepsGrey() throws {
        var params = EditParams.identity(for: size)
        params.hsl[.saturation, .blue] = 50
        let plain = try EditRenderer.render(gray())
        let edited = try EditRenderer.render(EditRenderer.apply(params, to: gray()))
        #expect(abs(try brightness(edited, x: 10, y: 10) - brightness(plain, x: 10, y: 10)) < 2)
    }

    // MARK: Model and XMP

    @Test func shapeValuesWithoutAmountStillCountAsAnEdit() {
        var params = EditParams.identity(for: size)
        params.vignette.midpoint = 70
        #expect(!params.isIdentity)
    }

    @Test func fingerprintOfOldEditsIsUnchanged() {
        let params = EditParams(crop: CGRect(x: 0, y: 0, width: 1, height: 1), orientation: .landscape, exposure: 0.5)
        var withNewDefaults = params
        withNewDefaults.vignette = .none
        withNewDefaults.hsl = .identity
        withNewDefaults.masks = []
        #expect(params.fingerprint == withNewDefaults.fingerprint)
        var withMask = params
        withMask.masks = [EditMask.defaultLinear(in: params.crop)]
        #expect(withMask.fingerprint != params.fingerprint)
    }

    @Test func sidecarRoundTripsHiddenTools() throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("LocalAdjustmentsTests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let url = directory.appendingPathComponent("DSC00001.xmp")

        var params = EditParams.identity(for: size)
        params.vignette = Vignette(amount: -35, midpoint: 40, feather: 70, roundness: -20)
        params.saturation = -25
        params.hsl[.hue, .orange] = 12
        params.hsl[.luminance, .blue] = -40
        var radial = EditMask.defaultRadial(in: params.crop, canvasSize: size)
        radial.inverted = true
        radial.adjustments.exposure = 0.75
        radial.adjustments.saturation = -20
        var linear = EditMask.defaultLinear(in: params.crop)
        linear.adjustments.temperature = 15
        params.masks = [radial, linear]

        let store = SidecarStore()
        try store.write(SidecarState(edit: params), to: url)
        let text = try String(contentsOf: url, encoding: .utf8)
        #expect(text.contains("photosift:vignette"))
        #expect(text.contains("photosift:hslHue"))
        #expect(!text.contains("photosift:hslSaturation"))
        #expect(try store.read(at: url).edit == params)
    }

    @Test func unusedHiddenToolsAreNotWritten() throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("LocalAdjustmentsTests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let url = directory.appendingPathComponent("DSC00001.xmp")
        var params = EditParams.identity(for: size)
        params.exposure = 0.5
        try SidecarStore().write(SidecarState(edit: params), to: url)
        let text = try String(contentsOf: url, encoding: .utf8)
        #expect(!text.contains("vignette") && !text.contains("hsl") && !text.contains("masks") && !text.contains("saturation"))
    }

    private func rgba(_ image: CGImage) throws -> [UInt8] {
        var data = [UInt8](repeating: 0, count: image.width * image.height * 4)
        let drawn = data.withUnsafeMutableBytes { buffer -> Bool in
            guard let context = CGContext(
                data: buffer.baseAddress, width: image.width, height: image.height,
                bitsPerComponent: 8, bytesPerRow: image.width * 4,
                space: CGColorSpace(name: CGColorSpace.sRGB)!,
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            ) else { return false }
            context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
            return true
        }
        try #require(drawn)
        return data
    }
}

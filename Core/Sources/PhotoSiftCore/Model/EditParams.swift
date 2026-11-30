import CoreGraphics
import CryptoKit
import Foundation

public enum CropOrientation: String, Codable, Sendable {
    case landscape
    case portrait
}

public struct EditParams: Codable, Equatable, Sendable {
    public var crop: CGRect
    public var orientation: CropOrientation
    public var angle: Double
    public var temperature: Double
    public var tint: Double
    /// Exposure in EV; 0 = no change.
    public var exposure: Double
    /// Highlights, -100...100; 0 = no change (negative recovers, positive brightens).
    public var highlights: Double
    /// Shadows, -100...100; 0 = no change (positive lifts).
    public var shadows: Double
    /// Contrast, -100...100; 0 = no change. An S-curve that keeps black and white in place.
    public var contrast: Double
    /// Vibrance, -100...100; 0 = no change. Saturates muted colours more than saturated ones.
    public var vibrance: Double
    /// Saturation, -100...100; 0 = no change, -100 = black and white. Hidden tool.
    public var saturation: Double
    /// Clarity (local midtone contrast), -100...100; 0 = no change. Hidden tool.
    public var clarity: Double
    /// RGB and per-channel tone curves. Hidden tool.
    public var curves: ToneCurves
    /// Post-crop vignette. Hidden tool.
    public var vignette: Vignette
    /// Hue, saturation and luminance of eight colour bands. Hidden tool.
    public var hsl: HSLAdjustments
    /// Linear and radial local adjustments, applied in order. Hidden tool.
    public var masks: [EditMask]

    public init(
        crop: CGRect,
        orientation: CropOrientation,
        angle: Double = 0,
        temperature: Double = 0,
        tint: Double = 0,
        exposure: Double = 0,
        highlights: Double = 0,
        shadows: Double = 0,
        contrast: Double = 0,
        vibrance: Double = 0,
        saturation: Double = 0,
        clarity: Double = 0,
        curves: ToneCurves = .identity,
        vignette: Vignette = .none,
        hsl: HSLAdjustments = .identity,
        masks: [EditMask] = []
    ) {
        self.crop = crop
        self.orientation = orientation
        self.angle = angle
        self.temperature = temperature
        self.tint = tint
        self.exposure = exposure
        self.highlights = highlights
        self.shadows = shadows
        self.contrast = contrast
        self.vibrance = vibrance
        self.saturation = saturation
        self.clarity = clarity
        self.curves = curves
        self.vignette = vignette
        self.hsl = hsl
        self.masks = masks
    }

    private static let fullCrop = CGRect(x: 0, y: 0, width: 1, height: 1)

    /// No-op edit: full-frame crop, orientation following the image's longer side.
    public static func identity(for imageSize: CGSize) -> EditParams {
        EditParams(
            crop: fullCrop,
            orientation: imageSize.height > imageSize.width ? .portrait : .landscape
        )
    }

    public var isIdentity: Bool {
        crop == Self.fullCrop && angle == 0 && temperature == 0 && tint == 0 && exposure == 0
            && highlights == 0 && shadows == 0 && contrast == 0 && vibrance == 0 && saturation == 0
            && clarity == 0 && curves.isIdentity
            && vignette.isIdentity && hsl.isIdentity && masks.isEmpty
    }

    /// SHA-256 (first 16 bytes, hex) of a canonical fixed-precision representation.
    public var fingerprint: String {
        var fields = [
            Self.canonical(crop.origin.x), Self.canonical(crop.origin.y),
            Self.canonical(crop.size.width), Self.canonical(crop.size.height),
            orientation.rawValue,
            Self.canonical(angle), Self.canonical(temperature), Self.canonical(tint),
            Self.canonical(exposure),
        ]
        // Appended only when used, so edits without them keep the fingerprint they had before these fields existed.
        if highlights != 0 || shadows != 0 {
            fields += [Self.canonical(highlights), Self.canonical(shadows)]
        }
        if contrast != 0 || vibrance != 0 {
            fields += ["cv", Self.canonical(contrast), Self.canonical(vibrance)]
        }
        if saturation != 0 {
            fields += ["saturation", Self.canonical(saturation)]
        }
        if clarity != 0 {
            fields += ["clarity", Self.canonical(clarity)]
        }
        if !curves.isIdentity {
            fields += ["curves"] + ToneCurves.Channel.allCases.map { curves[$0].serialized }
        }
        if !vignette.isIdentity {
            fields += ["vignette", vignette.serialized]
        }
        if !hsl.isIdentity {
            fields += ["hsl"] + HSLAdjustments.Component.allCases.map { hsl.serialized($0) }
        }
        if !masks.isEmpty {
            fields += ["masks", masks.serialized]
        }
        let canonical = fields.joined(separator: "|")
        return SHA256.hash(data: Data(canonical.utf8))
            .prefix(16)
            .map { String(format: "%02x", $0) }
            .joined()
    }

    private static func canonical(_ value: Double) -> String {
        // `+ 0` folds -0.0 into 0.0 so equal values share one representation.
        String(format: "%.6f", value + 0)
    }
}

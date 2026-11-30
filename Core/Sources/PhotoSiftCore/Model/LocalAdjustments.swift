import CoreGraphics
import Foundation

/// Post-crop vignette (hidden tool). Only `amount` turns it on; the shape values are kept even at amount 0,
/// so moving them before the amount does not lose them.
public struct Vignette: Codable, Equatable, Sendable {
    /// -100...100: negative darkens the edges, positive brightens them.
    public var amount: Double
    /// 0...100: how far from the centre the vignette begins (higher = smaller vignette).
    public var midpoint: Double
    /// 0...100: width of the transition.
    public var feather: Double
    /// -100...100: negative is closer to a rounded rectangle, positive to a circle; 0 follows the crop's ratio.
    public var roundness: Double

    public static let defaultMidpoint = 50.0
    public static let defaultFeather = 50.0
    public static let none = Vignette()

    public init(amount: Double = 0, midpoint: Double = defaultMidpoint, feather: Double = defaultFeather, roundness: Double = 0) {
        self.amount = amount
        self.midpoint = midpoint
        self.feather = feather
        self.roundness = roundness
    }

    public var isIdentity: Bool { self == .none }

    /// "amount,midpoint,feather,roundness".
    public var serialized: String {
        [amount, midpoint, feather, roundness].map { String(format: "%.6f", $0 + 0) }.joined(separator: ",")
    }

    public init?(serialized: String) {
        let values = serialized.split(separator: ",").compactMap { Double($0.trimmingCharacters(in: .whitespaces)) }
        guard values.count == 4 else { return nil }
        self.init(amount: values[0], midpoint: values[1], feather: values[2], roundness: values[3])
    }
}

/// HSL adjustments of eight colour bands (hidden tool), each -100...100.
public struct HSLAdjustments: Codable, Equatable, Sendable {
    public enum Band: Int, CaseIterable, Sendable {
        case red, orange, yellow, green, aqua, blue, purple, magenta

        /// Centre hue of the band in degrees.
        public var hue: Double {
            switch self {
            case .red: 0
            case .orange: 30
            case .yellow: 60
            case .green: 120
            case .aqua: 180
            case .blue: 240
            case .purple: 270
            case .magenta: 300
            }
        }
    }

    public enum Component: String, CaseIterable, Sendable {
        case hue, saturation, luminance
    }

    public private(set) var hue: [Double]
    public private(set) var saturation: [Double]
    public private(set) var luminance: [Double]

    public static let identity = HSLAdjustments()

    public init(hue: [Double] = [], saturation: [Double] = [], luminance: [Double] = []) {
        self.hue = Self.normalized(hue)
        self.saturation = Self.normalized(saturation)
        self.luminance = Self.normalized(luminance)
    }

    public var isIdentity: Bool { self == .identity }

    public subscript(component: Component, band: Band) -> Double {
        get {
            switch component {
            case .hue: hue[band.rawValue]
            case .saturation: saturation[band.rawValue]
            case .luminance: luminance[band.rawValue]
            }
        }
        set {
            let value = min(max(newValue, -100), 100)
            switch component {
            case .hue: hue[band.rawValue] = value
            case .saturation: saturation[band.rawValue] = value
            case .luminance: luminance[band.rawValue] = value
            }
        }
    }

    public func values(_ component: Component) -> [Double] {
        switch component {
        case .hue: hue
        case .saturation: saturation
        case .luminance: luminance
        }
    }

    public func isIdentity(_ component: Component) -> Bool { values(component).allSatisfy { $0 == 0 } }

    /// Eight comma-separated values of one component.
    public func serialized(_ component: Component) -> String {
        values(component).map { String(format: "%.6f", $0 + 0) }.joined(separator: ",")
    }

    /// Parses eight comma-separated values; nil when the text is not that.
    public static func parse(_ text: String) -> [Double]? {
        let values = text.split(separator: ",").compactMap { Double($0.trimmingCharacters(in: .whitespaces)) }
        return values.count == Band.allCases.count ? values : nil
    }

    private static func normalized(_ values: [Double]) -> [Double] {
        let count = Band.allCases.count
        let clamped = values.prefix(count).map { min(max($0, -100), 100) }
        return clamped + Array(repeating: 0, count: count - clamped.count)
    }

    // Decoding goes through `init` so a short or long array cannot break the subscript.
    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            hue: try container.decode([Double].self, forKey: .hue),
            saturation: try container.decode([Double].self, forKey: .saturation),
            luminance: try container.decode([Double].self, forKey: .luminance)
        )
    }
}

/// Settings a mask applies to its area, each -100...100 (exposure in EV, -4...4); 0 = no change.
public struct MaskAdjustments: Codable, Equatable, Sendable {
    public var exposure: Double = 0
    public var contrast: Double = 0
    public var highlights: Double = 0
    public var shadows: Double = 0
    public var clarity: Double = 0
    public var temperature: Double = 0
    public var tint: Double = 0
    public var vibrance: Double = 0
    public var saturation: Double = 0

    public init() {}

    public var isIdentity: Bool { self == MaskAdjustments() }
}

/// A linear gradient: full effect on the `start` side, fading to none at the `end` line. Both lines are
/// perpendicular to the segment from `start` to `end`.
public struct LinearMask: Codable, Equatable, Sendable {
    /// Normalized top-left coordinates on the rotated canvas (the same space as the crop rect).
    public var start: CGPoint
    public var end: CGPoint

    public init(start: CGPoint, end: CGPoint) {
        self.start = start
        self.end = end
    }
}

/// An elliptical gradient: full effect inside the inner ellipse, fading to none at the outer one.
public struct RadialMask: Codable, Equatable, Sendable {
    /// Normalized top-left coordinates on the rotated canvas.
    public var center: CGPoint
    /// Semi-axes as fractions of the canvas's longer side (so a circle stays a circle on any canvas).
    public var radiusX: Double
    public var radiusY: Double
    /// Rotation in degrees, clockwise on screen.
    public var angle: Double
    /// 0...100: share of the radius used for the fade.
    public var feather: Double

    public init(center: CGPoint, radiusX: Double, radiusY: Double, angle: Double = 0, feather: Double = 50) {
        self.center = center
        self.radiusX = radiusX
        self.radiusY = radiusY
        self.angle = angle
        self.feather = feather
    }
}

public enum MaskShape: Codable, Equatable, Sendable {
    case linear(LinearMask)
    case radial(RadialMask)
}

/// A local adjustment (hidden tool): a shape, optionally inverted, and the settings applied through it.
public struct EditMask: Codable, Equatable, Sendable, Identifiable {
    public var id: UUID
    public var shape: MaskShape
    public var inverted: Bool
    /// A switched-off mask is kept with its settings but has no effect.
    public var enabled: Bool
    public var adjustments: MaskAdjustments

    public init(
        id: UUID = UUID(), shape: MaskShape, inverted: Bool = false, enabled: Bool = true,
        adjustments: MaskAdjustments = MaskAdjustments()
    ) {
        self.id = id
        self.shape = shape
        self.inverted = inverted
        self.enabled = enabled
        self.adjustments = adjustments
    }

    private enum CodingKeys: String, CodingKey { case id, shape, inverted, enabled, adjustments }

    // Masks saved before `enabled` existed are on.
    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            id: try container.decode(UUID.self, forKey: .id),
            shape: try container.decode(MaskShape.self, forKey: .shape),
            inverted: try container.decode(Bool.self, forKey: .inverted),
            enabled: try container.decodeIfPresent(Bool.self, forKey: .enabled) ?? true,
            adjustments: try container.decode(MaskAdjustments.self, forKey: .adjustments)
        )
    }

    /// A gradient from the top of `crop` (full effect) to its middle.
    public static func defaultLinear(in crop: CGRect) -> EditMask {
        EditMask(shape: .linear(LinearMask(
            start: CGPoint(x: crop.midX, y: crop.minY + crop.height * 0.15),
            end: CGPoint(x: crop.midX, y: crop.midY)
        )))
    }

    /// An ellipse in the middle of `crop`, a quarter of its size, on a canvas of `canvasSize` pixels.
    public static func defaultRadial(in crop: CGRect, canvasSize: CGSize) -> EditMask {
        let long = max(canvasSize.width, canvasSize.height)
        guard long > 0 else { return EditMask(shape: .radial(RadialMask(center: CGPoint(x: 0.5, y: 0.5), radiusX: 0.2, radiusY: 0.15))) }
        return EditMask(shape: .radial(RadialMask(
            center: CGPoint(x: crop.midX, y: crop.midY),
            radiusX: crop.width * canvasSize.width * 0.25 / long,
            radiusY: crop.height * canvasSize.height * 0.25 / long
        )))
    }
}

public extension Array where Element == EditMask {
    /// JSON with sorted keys: stable for the fingerprint and the XMP field.
    var serialized: String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        guard let data = try? encoder.encode(self) else { return "[]" }
        return String(decoding: data, as: UTF8.self)
    }

    static func parse(_ text: String) -> [EditMask]? {
        try? JSONDecoder().decode([EditMask].self, from: Data(text.utf8))
    }
}

import CoreGraphics
import Foundation

/// A tone curve through control points normalized to 0...1 (x = input, y = output), interpolated with a
/// monotone cubic (Fritsch–Carlson), so it never overshoots between points. No points means the identity.
public struct ToneCurve: Codable, Equatable, Sendable {
    /// Sorted by x. The first point has x = 0 and the last x = 1 when present.
    public private(set) var points: [CGPoint]

    public static let identity = ToneCurve(points: [])
    static let diagonal = [CGPoint(x: 0, y: 0), CGPoint(x: 1, y: 1)]

    /// Sorts the points, keeps them inside 0...1 and stores the plain diagonal as no points.
    public init(points: [CGPoint]) {
        let clamped = points
            .map { CGPoint(x: min(max($0.x, 0), 1), y: min(max($0.y, 0), 1)) }
            .sorted { $0.x < $1.x }
        // Points that all lie on the diagonal from (0,0) to (1,1) draw the identity: store none.
        let onDiagonal = clamped.first == Self.diagonal[0] && clamped.last == Self.diagonal[1]
            && clamped.allSatisfy { abs($0.x - $0.y) < 1e-9 }
        self.points = onDiagonal ? [] : clamped
    }

    public var isIdentity: Bool { points.isEmpty }

    /// The points to draw and edit: the diagonal's two ends when the curve is the identity.
    public var controlPoints: [CGPoint] { points.isEmpty ? Self.diagonal : points }

    public func value(at x: Double) -> Double {
        guard !points.isEmpty else { return x }
        let xs = points.map { Double($0.x) }
        let ys = points.map { Double($0.y) }
        if x <= xs[0] { return ys[0] }
        if x >= xs[xs.count - 1] { return ys[ys.count - 1] }
        let tangents = Self.tangents(xs, ys)
        var index = 0
        while index < xs.count - 2 && x > xs[index + 1] { index += 1 }
        let h = xs[index + 1] - xs[index]
        guard h > 0 else { return ys[index + 1] }
        let t = (x - xs[index]) / h
        let t2 = t * t, t3 = t2 * t
        let y = (2 * t3 - 3 * t2 + 1) * ys[index] + (t3 - 2 * t2 + t) * h * tangents[index]
            + (-2 * t3 + 3 * t2) * ys[index + 1] + (t3 - t2) * h * tangents[index + 1]
        return min(max(y, 0), 1)
    }

    private static func tangents(_ xs: [Double], _ ys: [Double]) -> [Double] {
        let n = xs.count
        guard n > 1 else { return [0] }
        var slopes: [Double] = []
        for i in 0..<(n - 1) {
            let h = xs[i + 1] - xs[i]
            slopes.append(h > 0 ? (ys[i + 1] - ys[i]) / h : 0)
        }
        var m = [Double](repeating: 0, count: n)
        m[0] = slopes[0]
        m[n - 1] = slopes[n - 2]
        if n > 2 {
            for i in 1..<(n - 1) {
                m[i] = slopes[i - 1] * slopes[i] <= 0 ? 0 : (slopes[i - 1] + slopes[i]) / 2
            }
        }
        for i in 0..<(n - 1) where slopes[i] == 0 {
            m[i] = 0
            m[i + 1] = 0
        }
        for i in 0..<(n - 1) where slopes[i] != 0 {
            let a = m[i] / slopes[i], b = m[i + 1] / slopes[i]
            let s = a * a + b * b
            if s > 9 {
                let tau = 3 / s.squareRoot()
                m[i] = tau * a * slopes[i]
                m[i + 1] = tau * b * slopes[i]
            }
        }
        return m
    }

    /// "0.000000,0.000000;0.250000,0.300000;1.000000,1.000000"; empty for the identity.
    public var serialized: String {
        points.map { String(format: "%.6f,%.6f", Double($0.x) + 0, Double($0.y) + 0) }.joined(separator: ";")
    }

    /// Parses `serialized`; nil when the text is not a valid point list.
    public init?(serialized: String) {
        let trimmed = serialized.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty else {
            self = .identity
            return
        }
        var parsed: [CGPoint] = []
        for pair in trimmed.split(separator: ";") {
            let parts = pair.split(separator: ",")
            guard parts.count == 2, let x = Double(parts[0]), let y = Double(parts[1]) else { return nil }
            parsed.append(CGPoint(x: x, y: y))
        }
        self.init(points: parsed)
    }
}

/// The master RGB curve and one curve per channel. Each channel curve is applied first, then the RGB curve.
public struct ToneCurves: Codable, Equatable, Sendable {
    public enum Channel: String, CaseIterable, Sendable {
        case rgb, red, green, blue
    }

    public var rgb: ToneCurve
    public var red: ToneCurve
    public var green: ToneCurve
    public var blue: ToneCurve

    public static let identity = ToneCurves(rgb: .identity, red: .identity, green: .identity, blue: .identity)

    public init(rgb: ToneCurve, red: ToneCurve, green: ToneCurve, blue: ToneCurve) {
        self.rgb = rgb
        self.red = red
        self.green = green
        self.blue = blue
    }

    public var isIdentity: Bool { rgb.isIdentity && red.isIdentity && green.isIdentity && blue.isIdentity }

    public subscript(channel: Channel) -> ToneCurve {
        get {
            switch channel {
            case .rgb: rgb
            case .red: red
            case .green: green
            case .blue: blue
            }
        }
        set {
            switch channel {
            case .rgb: rgb = newValue
            case .red: red = newValue
            case .green: green = newValue
            case .blue: blue = newValue
            }
        }
    }

    /// Output of `channel` (red, green or blue) for an input value, RGB curve included.
    public func value(_ x: Double, channel: Channel) -> Double {
        rgb.value(at: self[channel].value(at: x))
    }
}

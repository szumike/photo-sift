import Foundation

public enum ViewMode: Sendable, Equatable { case single, grid }
public enum InteractionMode: Sendable, Equatable { case browse, edit }
public enum EditTool: Sendable, Equatable { case color, crop }
public enum PhotoFilter: Sendable, Equatable { case all, darkroom, edited, deletion }

public struct SelectionModifiers: OptionSet, Sendable {
    public let rawValue: Int
    public init(rawValue: Int) { self.rawValue = rawValue }
    public static let command = SelectionModifiers(rawValue: 1 << 0)
    public static let shift = SelectionModifiers(rawValue: 1 << 1)
}

/// Copied light and colour settings (everything in "Światło i kolor"); crop, straightening and orientation
/// stay per photo and are not copied.
public struct EditClipboard: Sendable, Equatable {
    public var temperature: Double
    public var tint: Double
    public var exposure: Double
    public var contrast: Double
    public var highlights: Double
    public var shadows: Double
    public var vibrance: Double
    public var clarity: Double
    public var curves: ToneCurves

    public init(_ params: EditParams) {
        temperature = params.temperature
        tint = params.tint
        exposure = params.exposure
        contrast = params.contrast
        highlights = params.highlights
        shadows = params.shadows
        vibrance = params.vibrance
        clarity = params.clarity
        curves = params.curves
    }

    public func apply(to params: inout EditParams) {
        params.temperature = temperature
        params.tint = tint
        params.exposure = exposure
        params.contrast = contrast
        params.highlights = highlights
        params.shadows = shadows
        params.vibrance = vibrance
        params.clarity = clarity
        params.curves = curves
    }
}

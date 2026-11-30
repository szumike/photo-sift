import Foundation

public enum ViewMode: Sendable, Equatable { case single, grid }
public enum InteractionMode: Sendable, Equatable { case browse, edit }
/// `masks` is a hidden tool (⇧⌘D): the stage shows the result as in `color`, with the open mask's handles.
public enum EditTool: Sendable, Equatable { case color, crop, masks }
public enum PhotoFilter: Sendable, Equatable { case all, darkroom, edited, deletion }

public struct SelectionModifiers: OptionSet, Sendable {
    public let rawValue: Int
    public init(rawValue: Int) { self.rawValue = rawValue }
    public static let command = SelectionModifiers(rawValue: 1 << 0)
    public static let shift = SelectionModifiers(rawValue: 1 << 1)
}

/// Copied light and colour settings (everything in "Światło i kolor" except masks); crop, straightening,
/// orientation and masks stay per photo and are not copied.
public struct EditClipboard: Sendable, Equatable {
    public var temperature: Double
    public var tint: Double
    public var exposure: Double
    public var contrast: Double
    public var highlights: Double
    public var shadows: Double
    public var vibrance: Double
    public var saturation: Double
    public var clarity: Double
    public var curves: ToneCurves
    public var vignette: Vignette
    public var hsl: HSLAdjustments

    public init(_ params: EditParams) {
        temperature = params.temperature
        tint = params.tint
        exposure = params.exposure
        contrast = params.contrast
        highlights = params.highlights
        shadows = params.shadows
        vibrance = params.vibrance
        saturation = params.saturation
        clarity = params.clarity
        curves = params.curves
        vignette = params.vignette
        hsl = params.hsl
    }

    public func apply(to params: inout EditParams) {
        params.temperature = temperature
        params.tint = tint
        params.exposure = exposure
        params.contrast = contrast
        params.highlights = highlights
        params.shadows = shadows
        params.vibrance = vibrance
        params.saturation = saturation
        params.clarity = clarity
        params.curves = curves
        params.vignette = vignette
        params.hsl = hsl
    }
}

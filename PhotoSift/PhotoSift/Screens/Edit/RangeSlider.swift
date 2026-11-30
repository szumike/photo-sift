import PhotoSiftCore
import SwiftUI

/// The look of a slider track, as in the prototype (`.rng`, `.r-temp`, `.r-tint`, `.r-exp`).
enum SliderTrack {
    case plain, temperature, tint, exposure, vibrance
    /// HSL band slider: neighbouring hues, grey to colour, or dark to light colour.
    case hsl(HSLAdjustments.Component, HSLAdjustments.Band)

    fileprivate var fill: AnyShapeStyle {
        switch self {
        case .plain: AnyShapeStyle(.white.opacity(0.2))
        case .temperature: Self.gradient(0x3d7dff, 0xffae2e)
        case .tint: Self.gradient(0x2fcf68, 0xe046c8)
        case .exposure: Self.gradient(0x111111, 0xffffff)
        case .vibrance: Self.gradient(0x8a8a8a, 0xff4f7b)
        case .hsl(let component, let band): Self.hslGradient(component, band)
        }
    }

    private static func hslGradient(_ component: HSLAdjustments.Component, _ band: HSLAdjustments.Band) -> AnyShapeStyle {
        let hue = band.hue / 360
        let colors: [Color] = switch component {
        case .hue: [
            Color(hue: (band.hue - 30 + 360).truncatingRemainder(dividingBy: 360) / 360, saturation: 0.8, brightness: 0.9),
            Color(hue: hue, saturation: 0.8, brightness: 0.9),
            Color(hue: (band.hue + 30).truncatingRemainder(dividingBy: 360) / 360, saturation: 0.8, brightness: 0.9),
        ]
        case .saturation: [Color(white: 0.55), Color(hue: hue, saturation: 0.9, brightness: 0.95)]
        case .luminance: [Color(hue: hue, saturation: 0.8, brightness: 0.25), Color(hue: hue, saturation: 0.35, brightness: 1)]
        }
        return AnyShapeStyle(LinearGradient(colors: colors, startPoint: .leading, endPoint: .trailing))
    }

    private static func gradient(_ low: UInt32, _ high: UInt32) -> AnyShapeStyle {
        AnyShapeStyle(LinearGradient(
            stops: [
                .init(color: Color(hex: low), location: 0),
                .init(color: Color(hex: 0xcfcfcf), location: 0.5),
                .init(color: Color(hex: high), location: 1),
            ],
            startPoint: .leading, endPoint: .trailing
        ))
    }
}

private extension Color {
    init(hex: UInt32) {
        self.init(
            red: Double((hex >> 16) & 0xff) / 255,
            green: Double((hex >> 8) & 0xff) / 255,
            blue: Double(hex & 0xff) / 255
        )
    }
}

/// A slider with a 4 pt track and an 18 pt round thumb. Dragging anywhere on the track sets the value
/// (snapped to `step`); `onEditingChanged(true)` fires when a drag starts and `(false)` when it ends.
/// For accessibility it is a real slider, so it is adjustable by keyboard, VoiceOver and XCUITest.
struct RangeSlider: View {
    @Binding var value: Double
    let range: ClosedRange<Double>
    let step: Double
    /// Change per arrow-key press and per accessibility increment/decrement.
    let keyStep: Double
    let track: SliderTrack
    let onEditingChanged: (Bool) -> Void

    @State private var isDragging = false
    @FocusState private var isFocused: Bool

    private static let thumb: CGFloat = 18

    var body: some View {
        GeometryReader { proxy in
            let travel = max(proxy.size.width - Self.thumb, 1)
            ZStack(alignment: .leading) {
                RoundedRectangle(cornerRadius: 2)
                    .fill(track.fill)
                    .frame(height: 4)
                Circle()
                    .fill(Color(red: 0xec / 255, green: 0xec / 255, blue: 0xee / 255))
                    .frame(width: Self.thumb, height: Self.thumb)
                    .shadow(color: .black.opacity(0.6), radius: 1.5, y: 1)
                    .overlay {
                        if isFocused {
                            Circle().stroke(Palette.accent.opacity(0.7), lineWidth: 3)
                        }
                    }
                    .offset(x: fraction * travel)
            }
            .frame(maxHeight: .infinity)
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 1)
                    .onChanged { drag in
                        if !isDragging {
                            isDragging = true
                            onEditingChanged(true)
                        }
                        let position = (drag.location.x - Self.thumb / 2) / travel
                        value = snapped(range.lowerBound + position * (range.upperBound - range.lowerBound))
                    }
                    .onEnded { _ in finishDrag() }
            )
            .onDisappear { finishDrag() }
        }
        .frame(height: Self.thumb)
        .focusable()
        .focused($isFocused)
        .focusEffectDisabled()
        .onKeyPress(.leftArrow) { nudge(-step) }
        .onKeyPress(.downArrow) { nudge(-keyStep) }
        .onKeyPress(.rightArrow) { nudge(step) }
        .onKeyPress(.upArrow) { nudge(keyStep) }
        .accessibilityRepresentation {
            Slider(value: Binding(get: { value }, set: { value = snapped($0) }), in: range, step: keyStep)
        }
    }

    private var fraction: Double {
        let span = range.upperBound - range.lowerBound
        return span > 0 ? min(max((value - range.lowerBound) / span, 0), 1) : 0
    }

    private func snapped(_ raw: Double) -> Double {
        min(max((raw / step).rounded() * step, range.lowerBound), range.upperBound)
    }

    private func nudge(_ delta: Double) -> KeyPress.Result {
        value = snapped(value + delta)
        return .handled
    }

    private func finishDrag() {
        guard isDragging else { return }
        isDragging = false
        onEditingChanged(false)
    }
}

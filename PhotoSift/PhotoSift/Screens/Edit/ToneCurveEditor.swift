import PhotoSiftCore
import SwiftUI

/// Tone curve editor (hidden tools mode): RGB / R / G / B switch, a square plot with the active curve and the
/// other edited curves faintly behind it. Click on the plot adds a point on the curve and drags it; dragging an
/// existing point moves it (the end points only vertically); dragging an inner point out of the plot removes it.
/// One drag is one undo step. Identifiers: `edit.curve`, `edit.curve.channel.rgb|red|green|blue`, `edit.curve.reset`.
struct ToneCurveEditor: View {
    let session: Session
    let curves: ToneCurves

    @State private var channel: ToneCurves.Channel = .rgb
    /// The drag in progress: the points at its start and the index of the point being moved.
    @State private var drag: (start: [CGPoint], index: Int)?

    private static let hitRadius: CGFloat = 12
    private static let maxPoints = 16
    /// Minimum x distance between neighbouring points.
    private static let minGap = 0.01
    /// How far outside the plot (normalized) an inner point has to go to be removed.
    private static let removeDistance = 0.08

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 2) {
                ForEach(ToneCurves.Channel.allCases, id: \.self) { channelButton($0) }
                Spacer(minLength: 6)
                Button {
                    session.updateEdit { $0.curves[channel] = .identity }
                } label: {
                    Image(systemName: "arrow.counterclockwise")
                        .font(.system(size: 11))
                        .frame(width: 26, height: 22)
                        .background(.white.opacity(0.1), in: RoundedRectangle(cornerRadius: 6))
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .disabled(curves[channel].isIdentity)
                .opacity(curves[channel].isIdentity ? 0.4 : 1)
                .help(tr("Reset channel curve", "Resetuj krzywą kanału"))
                .accessibilityIdentifier("edit.curve.reset")
            }
            GeometryReader { proxy in
                let side = proxy.size.width
                plot(side: side)
                    .contentShape(Rectangle())
                    .gesture(dragGesture(side: side))
            }
            .aspectRatio(1, contentMode: .fit)
            .accessibilityElement(children: .ignore)
            .accessibilityIdentifier("edit.curve")
        }
        .onDisappear { finishDrag() }
    }

    private func channelButton(_ value: ToneCurves.Channel) -> some View {
        let isSelected = channel == value
        return Button {
            finishDrag()
            channel = value
        } label: {
            Text(Self.label(value))
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(value == .rgb ? Color.white : Self.color(value))
                .frame(minWidth: 30, minHeight: 22)
                .background(isSelected ? .white.opacity(0.18) : .white.opacity(0.06), in: RoundedRectangle(cornerRadius: 6))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .accessibilityIdentifier("edit.curve.channel.\(value.rawValue)")
    }

    // MARK: Drawing

    private func plot(side: CGFloat) -> some View {
        Canvas { context, size in
            let rect = CGRect(origin: .zero, size: size)
            context.fill(Path(roundedRect: rect, cornerRadius: 6), with: .color(.black.opacity(0.35)))
            var grid = Path()
            for fraction in [0.25, 0.5, 0.75] {
                grid.move(to: CGPoint(x: size.width * fraction, y: 0))
                grid.addLine(to: CGPoint(x: size.width * fraction, y: size.height))
                grid.move(to: CGPoint(x: 0, y: size.height * fraction))
                grid.addLine(to: CGPoint(x: size.width, y: size.height * fraction))
            }
            context.stroke(grid, with: .color(.white.opacity(0.08)), lineWidth: 0.5)
            var diagonal = Path()
            diagonal.move(to: CGPoint(x: 0, y: size.height))
            diagonal.addLine(to: CGPoint(x: size.width, y: 0))
            context.stroke(diagonal, with: .color(.white.opacity(0.15)), style: StrokeStyle(lineWidth: 0.5, dash: [3, 3]))

            for other in ToneCurves.Channel.allCases where other != channel && !curves[other].isIdentity {
                context.stroke(curvePath(curves[other], size: size), with: .color(Self.color(other).opacity(0.35)), lineWidth: 1)
            }
            let active = curves[channel]
            context.stroke(curvePath(active, size: size), with: .color(Self.color(channel)), lineWidth: 1.5)
            for point in active.controlPoints {
                let center = Self.toView(point, size: size)
                let dot = Path(ellipseIn: CGRect(x: center.x - 4, y: center.y - 4, width: 8, height: 8))
                context.fill(dot, with: .color(.white))
                context.stroke(dot, with: .color(.black.opacity(0.5)), lineWidth: 0.5)
            }
        }
        .frame(width: side, height: side)
    }

    private func curvePath(_ curve: ToneCurve, size: CGSize) -> Path {
        Path { path in
            let steps = 128
            for step in 0...steps {
                let x = Double(step) / Double(steps)
                let point = Self.toView(CGPoint(x: x, y: curve.value(at: x)), size: size)
                if step == 0 { path.move(to: point) } else { path.addLine(to: point) }
            }
        }
    }

    // MARK: Dragging

    private func dragGesture(side: CGFloat) -> some Gesture {
        DragGesture(minimumDistance: 0)
            .onChanged { value in
                let size = CGSize(width: side, height: side)
                if drag == nil { beginDrag(at: value.startLocation, size: size) }
                guard let drag else { return }
                move(drag, to: Self.toCurve(value.location, size: size))
            }
            .onEnded { _ in finishDrag() }
    }

    private func beginDrag(at location: CGPoint, size: CGSize) {
        var points = curves[channel].controlPoints
        let hit = points.indices
            .map { (index: $0, distance: hypot(Self.toView(points[$0], size: size).x - location.x,
                                               Self.toView(points[$0], size: size).y - location.y)) }
            .filter { $0.distance <= Self.hitRadius }
            .min { $0.distance < $1.distance }
        let index: Int
        if let hit {
            index = hit.index
        } else {
            guard points.count < Self.maxPoints else { return }
            let x = min(max(Self.toCurve(location, size: size).x, Self.minGap), 1 - Self.minGap)
            guard points.allSatisfy({ abs($0.x - x) >= Self.minGap }) else { return }
            let point = CGPoint(x: x, y: curves[channel].value(at: x))
            index = points.firstIndex { $0.x > x } ?? points.count
            points.insert(point, at: index)
        }
        session.beginEditGesture()
        drag = (points, index)
    }

    private func move(_ drag: (start: [CGPoint], index: Int), to target: CGPoint) {
        var points = drag.start
        let index = drag.index
        let isEnd = index == 0 || index == points.count - 1
        let outside = target.x < -Self.removeDistance || target.x > 1 + Self.removeDistance
            || target.y < -Self.removeDistance || target.y > 1 + Self.removeDistance
        if outside && !isEnd {
            points.remove(at: index)
        } else {
            let x: Double = if index == 0 {
                0
            } else if index == points.count - 1 {
                1
            } else {
                min(max(target.x, points[index - 1].x + Self.minGap), points[index + 1].x - Self.minGap)
            }
            points[index] = CGPoint(x: x, y: min(max(target.y, 0), 1))
        }
        let channel = channel
        session.updateEdit { $0.curves[channel] = ToneCurve(points: points) }
    }

    private func finishDrag() {
        guard drag != nil else { return }
        drag = nil
        session.endEditGesture()
    }

    // MARK: Helpers

    private static func toView(_ point: CGPoint, size: CGSize) -> CGPoint {
        CGPoint(x: point.x * size.width, y: (1 - point.y) * size.height)
    }

    private static func toCurve(_ point: CGPoint, size: CGSize) -> CGPoint {
        CGPoint(x: point.x / size.width, y: 1 - point.y / size.height)
    }

    private static func label(_ channel: ToneCurves.Channel) -> String {
        switch channel {
        case .rgb: "RGB"
        case .red: "R"
        case .green: "G"
        case .blue: "B"
        }
    }

    private static func color(_ channel: ToneCurves.Channel) -> Color {
        switch channel {
        case .rgb: .white
        case .red: Color(red: 1, green: 0.36, blue: 0.36)
        case .green: Color(red: 0.36, green: 0.86, blue: 0.45)
        case .blue: Color(red: 0.4, green: 0.6, blue: 1)
        }
    }
}

import PhotoSiftCore
import SwiftUI

/// Handles of the selected mask over the cropped result ("Maski" tab, hidden tools).
/// Linear: three lines (full effect, middle, none) perpendicular to the gradient, a handle on the first and last
/// line and one in the middle that moves the whole gradient. Radial: the outer ellipse and the dashed inner
/// (feather) one, a centre handle that moves it, a handle per semi-axis and a rotation handle.
/// One drag is one undo step. Identifiers: `mask.handles`, `mask.handle.start|end|move|center|rx|ry|rotate`.
struct MaskHandles: View {
    let session: Session
    let mask: EditMask
    let crop: CGRect
    /// Where the cropped result is drawn in the stage.
    let imageRect: CGRect
    /// The rotated canvas in pixels.
    let canvasSize: CGSize

    @State private var dragStart: MaskShape?

    private static let space = "mask.space"
    private static let handle: CGFloat = 12
    private static let lineColor = Color.white

    var body: some View {
        ZStack(alignment: .topLeading) {
            switch mask.shape {
            case .linear(let linear): linearView(linear)
            case .radial(let radial): radialView(radial)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .coordinateSpace(.named(Self.space))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("mask.handles")
    }

    // MARK: Coordinates

    /// Normalized canvas point → stage point.
    private func view(_ p: CGPoint) -> CGPoint {
        CGPoint(
            x: imageRect.minX + (p.x - crop.minX) / crop.width * imageRect.width,
            y: imageRect.minY + (p.y - crop.minY) / crop.height * imageRect.height
        )
    }

    /// Stage point → normalized canvas point.
    private func canvas(_ p: CGPoint) -> CGPoint {
        CGPoint(
            x: crop.minX + (p.x - imageRect.minX) / imageRect.width * crop.width,
            y: crop.minY + (p.y - imageRect.minY) / imageRect.height * crop.height
        )
    }

    /// Stage points per fraction of the canvas's long side.
    private var longSideInView: CGFloat {
        guard crop.width > 0, canvasSize.width > 0 else { return 1 }
        let pixelsPerPoint = crop.width * canvasSize.width / imageRect.width
        return max(canvasSize.width, canvasSize.height) / pixelsPerPoint
    }

    // MARK: Linear

    private func linearView(_ linear: LinearMask) -> some View {
        let a = view(linear.start), b = view(linear.end)
        let middle = CGPoint(x: (a.x + b.x) / 2, y: (a.y + b.y) / 2)
        let direction = CGVector(dx: b.x - a.x, dy: b.y - a.y)
        return ZStack(alignment: .topLeading) {
            Group {
                perpendicular(through: a, direction: direction)
                    .stroke(Self.lineColor, lineWidth: 1.5)
                perpendicular(through: middle, direction: direction)
                    .stroke(Self.lineColor.opacity(0.8), style: StrokeStyle(lineWidth: 1, dash: [5, 4]))
                perpendicular(through: b, direction: direction)
                    .stroke(Self.lineColor.opacity(0.8), lineWidth: 1)
            }
            .shadow(color: .black.opacity(0.6), radius: 1)
            .clipShape(Rectangle().path(in: imageRect))
            .allowsHitTesting(false)
            dot(at: a, id: "mask.handle.start", help: tr("Full effect", "Pełny efekt")) { start, value in
                guard case .linear(var shape) = start else { return start }
                shape.start = canvas(value.location)
                return .linear(shape)
            }
            dot(at: middle, id: "mask.handle.move", help: tr("Move", "Przesuń"), filled: true) { start, value in
                guard case .linear(var shape) = start else { return start }
                let d = delta(value.translation)
                shape.start = shape.start.offset(by: d)
                shape.end = shape.end.offset(by: d)
                return .linear(shape)
            }
            dot(at: b, id: "mask.handle.end", help: tr("No effect", "Brak efektu")) { start, value in
                guard case .linear(var shape) = start else { return start }
                shape.end = canvas(value.location)
                return .linear(shape)
            }
        }
    }

    /// A long line through `point`, perpendicular to `direction` (clipped to the image by the caller).
    private func perpendicular(through point: CGPoint, direction: CGVector) -> Path {
        let length = max(hypot(direction.dx, direction.dy), 0.001)
        let reach = (imageRect.width + imageRect.height) * 2
        let nx = -direction.dy / length * reach, ny = direction.dx / length * reach
        return Path { path in
            path.move(to: CGPoint(x: point.x - nx, y: point.y - ny))
            path.addLine(to: CGPoint(x: point.x + nx, y: point.y + ny))
        }
    }

    // MARK: Radial

    private func radialView(_ radial: RadialMask) -> some View {
        let c = view(radial.center)
        let rx = radial.radiusX * longSideInView, ry = radial.radiusY * longSideInView
        let theta = radial.angle * .pi / 180
        let inner = 1 - radial.feather / 100
        func point(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
            CGPoint(x: c.x + x * cos(theta) - y * sin(theta), y: c.y + x * sin(theta) + y * cos(theta))
        }
        let rotate = point(rx + 22, 0)
        return ZStack(alignment: .topLeading) {
            Group {
                ellipse(center: c, rx: rx, ry: ry, angle: radial.angle)
                    .stroke(Self.lineColor, lineWidth: 1.5)
                if inner > 0.01 {
                    ellipse(center: c, rx: rx * inner, ry: ry * inner, angle: radial.angle)
                        .stroke(Self.lineColor.opacity(0.8), style: StrokeStyle(lineWidth: 1, dash: [5, 4]))
                }
                Path { path in
                    path.move(to: point(rx, 0))
                    path.addLine(to: rotate)
                }
                .stroke(Self.lineColor.opacity(0.6), lineWidth: 1)
            }
            .shadow(color: .black.opacity(0.6), radius: 1)
            .allowsHitTesting(false)
            dot(at: c, id: "mask.handle.center", help: tr("Move", "Przesuń"), filled: true) { start, value in
                guard case .radial(var shape) = start else { return start }
                shape.center = shape.center.offset(by: delta(value.translation))
                return .radial(shape)
            }
            dot(at: point(rx, 0), id: "mask.handle.rx", help: tr("Width", "Szerokość")) { start, value in
                guard case .radial(var shape) = start else { return start }
                shape.radiusX = axisLength(from: shape, to: value.location, along: 0)
                return .radial(shape)
            }
            dot(at: point(0, -ry), id: "mask.handle.ry", help: tr("Height", "Wysokość")) { start, value in
                guard case .radial(var shape) = start else { return start }
                shape.radiusY = axisLength(from: shape, to: value.location, along: .pi / 2)
                return .radial(shape)
            }
            dot(at: rotate, id: "mask.handle.rotate", help: tr("Rotate", "Obróć"), symbol: "arrow.triangle.2.circlepath") { start, value in
                guard case .radial(var shape) = start else { return start }
                let center = view(shape.center)
                shape.angle = atan2(value.location.y - center.y, value.location.x - center.x) * 180 / .pi
                return .radial(shape)
            }
        }
    }

    /// Distance from the ellipse's centre to `location` along its rotated axis, as a fraction of the long side.
    private func axisLength(from shape: RadialMask, to location: CGPoint, along axis: Double) -> Double {
        let center = view(shape.center)
        let theta = shape.angle * .pi / 180 + axis
        let projected = (location.x - center.x) * cos(theta) + (location.y - center.y) * sin(theta)
        return max(abs(projected), 4) / longSideInView
    }

    private func ellipse(center: CGPoint, rx: CGFloat, ry: CGFloat, angle: Double) -> Path {
        Path(ellipseIn: CGRect(x: -rx, y: -ry, width: 2 * rx, height: 2 * ry))
            .applying(CGAffineTransform(rotationAngle: angle * .pi / 180))
            .applying(CGAffineTransform(translationX: center.x, y: center.y))
    }

    // MARK: Handles

    /// Normalized canvas offset of a stage translation.
    private func delta(_ translation: CGSize) -> CGVector {
        CGVector(dx: translation.width / imageRect.width * crop.width, dy: translation.height / imageRect.height * crop.height)
    }

    private func dot(
        at point: CGPoint, id: String, help: String, filled: Bool = false, symbol: String? = nil,
        change: @escaping (MaskShape, DragGesture.Value) -> MaskShape
    ) -> some View {
        ZStack {
            Circle()
                .fill(filled ? Palette.primary : Color.white)
                .overlay(Circle().stroke(.black.opacity(0.5), lineWidth: 1))
            if let symbol {
                Image(systemName: symbol)
                    .font(.system(size: 8, weight: .bold))
                    .foregroundStyle(.black)
            }
        }
        .frame(width: symbol == nil ? Self.handle : Self.handle + 4, height: symbol == nil ? Self.handle : Self.handle + 4)
        .frame(width: 26, height: 26)
        .contentShape(Rectangle())
        .position(point)
        .help(help)
        .gesture(
            DragGesture(minimumDistance: 0, coordinateSpace: .named(Self.space))
                .onChanged { value in
                    if dragStart == nil {
                        dragStart = mask.shape
                        session.beginEditGesture()
                    }
                    guard let start = dragStart else { return }
                    let shape = change(start, value)
                    let maskID = mask.id
                    session.updateEdit { params in
                        MaskPanel.update(&params, maskID) { $0.shape = shape }
                    }
                }
                .onEnded { _ in
                    dragStart = nil
                    session.endEditGesture()
                }
        )
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(help)
        .accessibilityIdentifier(id)
    }
}

private extension CGPoint {
    func offset(by d: CGVector) -> CGPoint { CGPoint(x: x + d.dx, y: y + d.dy) }
}

import CoreGraphics
import Foundation

/// Crop geometry in the straightened-image space: the canvas has the size of the (EXIF-oriented) image,
/// the image is rotated about the canvas centre, and `crop` is a rect normalized to that canvas
/// with a top-left origin. Positive angles rotate the image clockwise as displayed.
public enum CropGeometry {
    /// Width / height of a crop in pixels.
    public static func aspectRatio(for orientation: CropOrientation) -> Double {
        switch orientation {
        case .landscape: 3.0 / 2.0
        case .portrait: 2.0 / 3.0
        }
    }

    /// Fits `crop` to the 3:2 (or 2:3) ratio and moves/shrinks it until it lies inside the rotated image,
    /// so no empty corners remain. Keeps the crop's centre and size where possible.
    public static func constrainCrop(
        _ crop: CGRect,
        orientation: CropOrientation,
        angle: Double,
        imageSize: CGSize
    ) -> CGRect {
        guard imageSize.width > 0, imageSize.height > 0 else { return crop }
        let width = Double(imageSize.width)
        let height = Double(imageSize.height)
        let ratio = aspectRatio(for: orientation)
        let theta = angle * .pi / 180
        let cosine = abs(cos(theta))
        let sine = abs(sin(theta))

        // Half-width limit for a crop centred in the image; half-height is half-width / ratio.
        let limit = min(
            (width / 2) / (cosine + sine / ratio),
            (height / 2) / (sine + cosine / ratio)
        )
        let halfWidth = min(Double(crop.width) * width / 2, limit)
        let halfHeight = halfWidth / ratio

        // The centre must keep the crop inside the canvas and, in the image's own (unrotated) frame
        // where the image is the axis-aligned rect [0,W]x[0,H], inside the image. Both sets are rectangles
        // (one rotated) containing the canvas middle; take the point of their intersection nearest to the
        // wanted centre, so a crop pressed against an edge slides along it instead of jumping back.
        let middle = CGPoint(x: width / 2, y: height / 2)
        let extentX = halfWidth * cosine + halfHeight * sine
        let extentY = halfWidth * sine + halfHeight * cosine
        let canvasBounds = (
            minX: halfWidth, maxX: max(halfWidth, width - halfWidth),
            minY: halfHeight, maxY: max(halfHeight, height - halfHeight)
        )
        let imageBounds = (
            minX: extentX, maxX: max(extentX, width - extentX),
            minY: extentY, maxY: max(extentY, height - extentY)
        )
        func clampToCanvas(_ point: CGPoint) -> CGPoint {
            CGPoint(
                x: min(max(Double(point.x), canvasBounds.minX), canvasBounds.maxX),
                y: min(max(Double(point.y), canvasBounds.minY), canvasBounds.maxY)
            )
        }
        func clampToImage(_ point: CGPoint) -> CGPoint {
            let local = rotate(point, by: -theta, about: middle)
            let clamped = CGPoint(
                x: min(max(Double(local.x), imageBounds.minX), imageBounds.maxX),
                y: min(max(Double(local.y), imageBounds.minY), imageBounds.maxY)
            )
            return rotate(clamped, by: theta, about: middle)
        }
        func fits(_ point: CGPoint) -> Bool {
            let epsilon = 1e-6
            let local = rotate(point, by: -theta, about: middle)
            return Double(point.x) >= canvasBounds.minX - epsilon && Double(point.x) <= canvasBounds.maxX + epsilon
                && Double(point.y) >= canvasBounds.minY - epsilon && Double(point.y) <= canvasBounds.maxY + epsilon
                && Double(local.x) >= imageBounds.minX - epsilon && Double(local.x) <= imageBounds.maxX + epsilon
                && Double(local.y) >= imageBounds.minY - epsilon && Double(local.y) <= imageBounds.maxY + epsilon
        }

        let wanted = CGPoint(x: crop.midX * width, y: crop.midY * height)
        var canvasCentre = projectOntoIntersection(wanted, clampToCanvas, clampToImage)
        if !fits(canvasCentre) {
            // Safety net: slide from the middle (always valid) towards the projected point.
            let target = canvasCentre
            var low = 0.0
            var high = 1.0
            for _ in 0..<40 {
                let mid = (low + high) / 2
                let candidate = CGPoint(
                    x: Double(middle.x) + (Double(target.x) - Double(middle.x)) * mid,
                    y: Double(middle.y) + (Double(target.y) - Double(middle.y)) * mid
                )
                if fits(candidate) { low = mid } else { high = mid }
            }
            canvasCentre = CGPoint(
                x: Double(middle.x) + (Double(target.x) - Double(middle.x)) * low,
                y: Double(middle.y) + (Double(target.y) - Double(middle.y)) * low
            )
        }

        return CGRect(
            x: (canvasCentre.x - halfWidth) / width,
            y: (canvasCentre.y - halfHeight) / height,
            width: 2 * halfWidth / width,
            height: 2 * halfHeight / height
        )
    }

    /// Dykstra's alternating projections: converges to the point of A ∩ B nearest to `point`.
    private static func projectOntoIntersection(
        _ point: CGPoint,
        _ projectA: (CGPoint) -> CGPoint,
        _ projectB: (CGPoint) -> CGPoint
    ) -> CGPoint {
        var x = point
        var p = CGPoint.zero
        var q = CGPoint.zero
        for _ in 0..<200 {
            let y = projectA(CGPoint(x: x.x + p.x, y: x.y + p.y))
            p = CGPoint(x: x.x + p.x - y.x, y: x.y + p.y - y.y)
            let next = projectB(CGPoint(x: y.x + q.x, y: y.y + q.y))
            q = CGPoint(x: y.x + q.x - next.x, y: y.y + q.y - next.y)
            let moved = hypot(Double(next.x - x.x), Double(next.y - x.y))
            x = next
            if moved < 1e-9 { break }
        }
        return x
    }

    private static func rotate(_ point: CGPoint, by theta: Double, about centre: CGPoint) -> CGPoint {
        let dx = Double(point.x - centre.x)
        let dy = Double(point.y - centre.y)
        return CGPoint(
            x: Double(centre.x) + dx * cos(theta) - dy * sin(theta),
            y: Double(centre.y) + dx * sin(theta) + dy * cos(theta)
        )
    }
}

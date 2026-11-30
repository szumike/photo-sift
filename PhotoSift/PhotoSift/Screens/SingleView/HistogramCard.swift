import PhotoSiftCore
import SwiftUI

/// Hidden tools mode: histogram of the current photo with its edits (crop included), as the first card of the
/// side panel. Luminance in grey with the red, green and blue channels over it; while M is held it shows the
/// photo without light and colour changes, like the stage. Identifier: `histogram`.
struct HistogramCard: View {
    let session: Session
    @Environment(AppModel.self) private var model
    @Environment(ViewState.self) private var viewState

    @State private var histogram: Histogram?
    @State private var shownID: String?

    private struct Key: Equatable {
        let id: String
        let params: EditParams?
    }

    var body: some View {
        let item = session.currentPhoto
        let edit = item.flatMap { session.state(of: $0.id).edit }
        let params = viewState.isBeforeHeld ? edit?.withoutLightAndColor : edit
        Canvas { context, size in
            guard let histogram, shownID == item?.id else { return }
            let peak = Self.scale(histogram)
            guard peak > 0 else { return }
            context.fill(Self.path(histogram.luminance, peak: peak, size: size), with: .color(.white.opacity(0.22)))
            context.blendMode = .plusLighter
            for (bins, color) in [
                (histogram.red, Color(red: 1, green: 0.25, blue: 0.25)),
                (histogram.green, Color(red: 0.25, green: 0.9, blue: 0.35)),
                (histogram.blue, Color(red: 0.3, green: 0.5, blue: 1)),
            ] {
                context.fill(Self.path(bins, peak: peak, size: size), with: .color(color.opacity(0.4)))
            }
        }
        .frame(height: 90)
        .background(.black.opacity(0.35), in: RoundedRectangle(cornerRadius: 6))
        .clipShape(RoundedRectangle(cornerRadius: 6))
        .padding(10)
        .frame(maxWidth: .infinity)
        .background(Color.panelSurface, in: RoundedRectangle(cornerRadius: 14))
        .accessibilityElement(children: .ignore)
        .accessibilityIdentifier("histogram")
        .task(id: item.map { Key(id: $0.id, params: params) }) {
            guard let item else {
                histogram = nil
                return
            }
            // Coalesces slider drags: a newer key cancels this task before it renders.
            if shownID == item.id { try? await Task.sleep(for: .milliseconds(80)) }
            guard !Task.isCancelled, let base = try? await model.loader.preview(for: item) else { return }
            let computed = await Self.compute(base: base, params: params)
            guard !Task.isCancelled, let computed else { return }
            histogram = computed
            shownID = item.id
        }
    }

    @concurrent nonisolated private static func compute(base: CGImage, params: EditParams?) async -> Histogram? {
        Histogram.compute(base: base, params: params)
    }

    /// Height that maps to the top of the plot: the tallest bin, ignoring the clipped end bins and capped
    /// near the 99.5th percentile of bin heights so one spike does not flatten the rest.
    private static func scale(_ histogram: Histogram) -> Double {
        let inner = [histogram.luminance, histogram.red, histogram.green, histogram.blue]
            .flatMap { $0[1..<255] }
            .sorted()
        guard let last = inner.last, last > 0 else { return Double(histogram.luminance.max() ?? 0) }
        let percentile = inner[min(inner.count - 1, Int(Double(inner.count) * 0.995))]
        return Double(max(percentile, last / 3))
    }

    private static func path(_ bins: [Int], peak: Double, size: CGSize) -> Path {
        Path { path in
            let step = size.width / CGFloat(bins.count - 1)
            path.move(to: CGPoint(x: 0, y: size.height))
            for (index, count) in bins.enumerated() {
                let height = min(1, Double(count) / peak) * size.height
                path.addLine(to: CGPoint(x: CGFloat(index) * step, y: size.height - height))
            }
            path.addLine(to: CGPoint(x: size.width, y: size.height))
            path.closeSubpath()
        }
    }
}

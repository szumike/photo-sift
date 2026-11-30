import CoreGraphics
import CoreImage
import Testing

@testable import PhotoSiftCore

@Suite struct HistogramTests {
    private func image(_ red: CGFloat, _ green: CGFloat, _ blue: CGFloat) throws -> CGImage {
        let colour = CIColor(red: red, green: green, blue: blue, colorSpace: CGColorSpace(name: CGColorSpace.sRGB)!)!
        return try EditRenderer.render(CIImage(color: colour).cropped(to: CGRect(x: 0, y: 0, width: 40, height: 20)))
    }

    @Test func solidColourFillsOneBinPerChannel() throws {
        let histogram = Histogram.compute(try image(1, 0, 0.5))
        #expect(histogram.pixelCount == 800)
        #expect(histogram.red[255] == 800)
        #expect(histogram.green[0] == 800)
        #expect((127...128).contains(histogram.blue.firstIndex { $0 == 800 } ?? -1))
        #expect(histogram.luminance.reduce(0, +) == 800)
    }

    @Test func editsMoveTheHistogram() throws {
        let base = try image(0.5, 0.5, 0.5)
        var params = EditParams.identity(for: CGSize(width: 40, height: 20))
        let plain = try #require(Histogram.compute(base: base, params: params))
        params.exposure = 1
        let brighter = try #require(Histogram.compute(base: base, params: params))
        func peak(_ bins: [Int]) -> Int { bins.indices.max { bins[$0] < bins[$1] }! }
        #expect(peak(brighter.luminance) > peak(plain.luminance) + 20)
    }
}

import CoreGraphics
import Foundation
import Testing

@testable import PhotoSiftCore

@Suite struct ToneCurveTests {
    @Test func emptyAndDiagonalAreIdentity() {
        #expect(ToneCurve.identity.isIdentity)
        #expect(ToneCurve(points: [CGPoint(x: 0, y: 0), CGPoint(x: 1, y: 1)]).isIdentity)
        #expect(ToneCurve(points: [CGPoint(x: 0, y: 0), CGPoint(x: 0.4, y: 0.4), CGPoint(x: 1, y: 1)]).isIdentity)
        #expect(ToneCurve.identity.value(at: 0.3) == 0.3)
    }

    @Test func passesThroughItsPointsAndStaysInRange() {
        let curve = ToneCurve(points: [CGPoint(x: 0, y: 0.1), CGPoint(x: 0.3, y: 0.2), CGPoint(x: 0.7, y: 0.9), CGPoint(x: 1, y: 1)])
        #expect(abs(curve.value(at: 0) - 0.1) < 1e-9)
        #expect(abs(curve.value(at: 0.3) - 0.2) < 1e-9)
        #expect(abs(curve.value(at: 0.7) - 0.9) < 1e-9)
        #expect(abs(curve.value(at: 1) - 1) < 1e-9)
        var previous = -1.0
        for step in 0...200 {
            let y = curve.value(at: Double(step) / 200)
            #expect(y >= previous - 1e-12 && y >= 0 && y <= 1)
            previous = y
        }
    }

    @Test func noOvershootAroundAPeak() {
        let curve = ToneCurve(points: [CGPoint(x: 0, y: 0), CGPoint(x: 0.5, y: 0.8), CGPoint(x: 1, y: 0.8)])
        for step in 0...100 {
            #expect(curve.value(at: Double(step) / 100) <= 0.8 + 1e-9)
        }
    }

    @Test func serializationRoundTrip() throws {
        let curve = ToneCurve(points: [CGPoint(x: 0, y: 0), CGPoint(x: 0.25, y: 0.3), CGPoint(x: 1, y: 0.95)])
        let parsed = try #require(ToneCurve(serialized: curve.serialized))
        #expect(parsed == curve)
        #expect(ToneCurve(serialized: "")?.isIdentity == true)
        #expect(ToneCurve(serialized: "nonsense") == nil)
    }

    @Test func channelCurveIsAppliedBeforeRGB() {
        var curves = ToneCurves.identity
        curves.red = ToneCurve(points: [CGPoint(x: 0, y: 0), CGPoint(x: 1, y: 0.5)])
        curves.rgb = ToneCurve(points: [CGPoint(x: 0, y: 0), CGPoint(x: 0.5, y: 1), CGPoint(x: 1, y: 1)])
        #expect(abs(curves.value(1, channel: .red) - 1) < 1e-9)
        #expect(abs(curves.value(0.5, channel: .green) - 1) < 1e-9)
    }

    @Test func fingerprintKeepsOldValueWithoutHiddenTools() {
        var params = EditParams(
            crop: CGRect(x: 0.1, y: 0.2, width: 0.5, height: 0.25),
            orientation: .landscape, angle: 3.5, temperature: 20, tint: -10, exposure: 0.5
        )
        #expect(params.fingerprint == "74e35bf6d43f61cf3edee5c2def82c94")
        params.clarity = 10
        let clarified = params.fingerprint
        params.clarity = 0
        params.curves.green = ToneCurve(points: [CGPoint(x: 0, y: 0), CGPoint(x: 0.5, y: 0.6), CGPoint(x: 1, y: 1)])
        #expect(clarified != "74e35bf6d43f61cf3edee5c2def82c94")
        #expect(params.fingerprint != "74e35bf6d43f61cf3edee5c2def82c94")
        #expect(params.fingerprint != clarified)
        #expect(!params.isIdentity)
    }

    @Test func sidecarRoundTripAndPlainSidecarHasNoHiddenFields() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("ToneCurveTests-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let url = directory.appendingPathComponent("A.xmp")
        var edit = EditParams.identity(for: CGSize(width: 600, height: 400))
        edit.exposure = 0.3
        try SidecarStore().write(SidecarState(edit: edit, markedForDarkroom: false), to: url)
        let plain = try String(contentsOf: url, encoding: .utf8)
        #expect(!plain.contains("curve") && !plain.contains("clarity"))

        edit.clarity = -35
        edit.curves.rgb = ToneCurve(points: [CGPoint(x: 0, y: 0.05), CGPoint(x: 0.5, y: 0.55), CGPoint(x: 1, y: 1)])
        edit.curves.blue = ToneCurve(points: [CGPoint(x: 0, y: 0), CGPoint(x: 1, y: 0.9)])
        try SidecarStore().write(SidecarState(edit: edit, markedForDarkroom: false), to: url)
        #expect(try SidecarStore().read(at: url).edit == edit)
    }

    @Test func copyPasteCarriesCurvesAndClarity() {
        var source = EditParams.identity(for: CGSize(width: 600, height: 400))
        source.clarity = 40
        source.curves.red = ToneCurve(points: [CGPoint(x: 0, y: 0), CGPoint(x: 1, y: 0.8)])
        var target = EditParams.identity(for: CGSize(width: 600, height: 400))
        EditClipboard(source).apply(to: &target)
        #expect(target.clarity == 40 && target.curves == source.curves)
    }
}

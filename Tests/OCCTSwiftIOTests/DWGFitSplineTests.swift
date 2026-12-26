import Foundation
import OCCTSwift
import Testing
import simd

@testable import OCCTSwiftIO

/// A DWG's fit-point spline with end tangents is AutoCAD's curve of it, read from the DWG itself
/// (#137): SwiftDWG 0.4.0 writes the tangents and the knot bits the builder needs.
///
/// The drawings are ACadSharp's `samples/` (MIT), about 1 MB each and not in this repository, so
/// the tests are skipped when `DWG_CORPUS` is not set, as ``DWGCorpusTests`` are. The spline is
/// handle `434`: two fit points, both tangents, uniform knots. The fixture
/// `Fixtures/DXF/acadsharp/fit-spline-434.dxf` holds the same numbers as DXF text.
@Suite("A DWG's fit-point spline with tangents (DWG_CORPUS)")
struct DWGFitSplineTests {

    private static let needsCorpus: ConditionTrait = .enabled(
        if: DWGCorpusTests.corpus != nil, "set DWG_CORPUS to ACadSharp's samples folder")

    /// Where the spline starts and ends, as AutoCAD's DXF writes its first and last control
    /// points.
    private static let start = SIMD2(250.4587907832241, 17.42602418484477)
    private static let end = SIMD2(259.2245511100041, 27.28750455247221)

    /// The curve of the one edge of `file` that runs from ``start`` to ``end``, and the
    /// warnings of the read.
    private static func spline(in file: String) async throws -> (Curve3D, [DrawingWarning]) {
        let folder = try #require(DWGCorpusTests.corpus)
        let url = folder.appendingPathComponent(file)
        let format: CADFileFormat = url.pathExtension == "dwg" ? .dwg : .dxf
        let result = try await ShapeLoader.load(from: url, format: format)
        let shape = try #require(result.shapes.first)
        let found = shape.subShapes(ofType: .edge).compactMap { Edge($0) }.filter {
            let ends = $0.endpoints
            return simd_distance(SIMD2(ends.start.x, ends.start.y), start) < 1e-9
                && simd_distance(SIMD2(ends.end.x, ends.end.y), end) < 1e-9
        }
        #expect(found.count == 1, "\(file): \(found.count) edges between the spline's ends")
        return (try #require(found.first?.curve3D), result.warnings)
    }

    @Test(
        "the spline read from the DWG is the curve of AutoCAD's DXF of the same drawing",
        needsCorpus, arguments: ["AC1027", "AC1032"])
    func splineFromDWG(release: String) async throws {
        let (fromDWG, warnings) = try await Self.spline(in: "sample_\(release).dwg")
        let (autocad, _) = try await Self.spline(in: "sample_\(release)_ascii.dxf")
        #expect(!warnings.contains { $0.kind == .tangentsNotUsed })
        // Both are cubics over 0...1: uniform knots, as the DWG states and AutoCAD writes.
        #expect(fromDWG.domain == 0...1 && autocad.domain == 0...1)
        var worst = 0.0
        for i in 0...1000 {
            let u = Double(i) / 1000
            worst = max(worst, simd_distance(fromDWG.point(at: u), autocad.point(at: u)))
        }
        // AutoCAD writes 16 digits of coordinates near 260.
        #expect(worst < 1e-10, "\(release): \(worst) from AutoCAD's curve")
    }
}

import Foundation
import Testing

@testable import OCCTSwiftIO

/// DWGs that hold what no fixture here does: tolerances, a wipeout, viewports and other entities
/// SwiftDWG does not decode (#118).
///
/// They are ACadSharp's `samples/` (MIT), which SwiftDWG's own tests read from the folder
/// `DWG_CORPUS` names, each beside the DXF AutoCAD wrote from the same drawing
/// (`sample_AC1015.dwg` and `sample_AC1015_ascii.dxf`). They are about 1 MB each and not in this
/// repository, so the tests are skipped when `DWG_CORPUS` is not set. The measurements in the
/// changelog were made on ACadSharp at `0ff133f`.
@Suite("SwiftDWG's sample drawings (DWG_CORPUS)")
struct DWGCorpusTests {

    static let corpus: URL? = ProcessInfo.processInfo.environment["DWG_CORPUS"].map {
        URL(fileURLWithPath: $0, isDirectory: true)
    }

    /// Two releases that SwiftDWG reads differently inside: R2000 and R2018.
    static let releases = ["AC1015", "AC1032"]

    private static let needsCorpus: ConditionTrait = .enabled(
        if: corpus != nil, "set DWG_CORPUS to ACadSharp's samples folder")

    private struct Sample {
        let dwg: DrawingResult
        let twin: DrawingResult
        let url: URL
    }

    private static func sample(_ release: String) throws -> Sample {
        let folder = try #require(corpus)
        let url = folder.appendingPathComponent("sample_\(release).dwg")
        return Sample(
            dwg: try DrawingLoader.read(from: url),
            twin: try DrawingLoader.read(
                from: folder.appendingPathComponent("sample_\(release)_ascii.dxf")),
            url: url)
    }

    private static func tolerances(_ drawing: DXF.Drawing) -> [DXF.Tolerance] {
        drawing.entities.compactMap {
            if case .tolerance(let tolerance) = $0 { return tolerance }
            return nil
        }
    }

    private static func wipeouts(_ drawing: DXF.Drawing) -> [DXF.Wipeout] {
        drawing.entities.compactMap {
            if case .wipeout(let wipeout) = $0 { return wipeout }
            return nil
        }
    }

    /// A warning's type, layer and count, which is what the two reads are compared on.
    private static func counts(_ warnings: [DrawingWarning], of kind: DrawingWarning.Kind)
        -> [String: Int]
    {
        Dictionary(
            warnings.filter { $0.kind == kind }.map {
                ("\($0.type ?? "")|\($0.layer ?? "")", $0.count)
            }, uniquingKeysWith: +)
    }

    @Test(
        "a DWG's tolerances and wipeout have the content AutoCAD's DXF of the drawing gives them",
        needsCorpus, arguments: releases)
    func toleranceAndWipeoutContent(release: String) throws {
        let sample = try Self.sample(release)
        let tolerances = Self.tolerances(sample.dwg.drawing)
        let twinTolerances = Self.tolerances(sample.twin.drawing)
        #expect(tolerances.count == 3)
        // SwiftDWG 0.2 wrote these as bare records, which SwiftDXF 0.6 and later read as a
        // tolerance with no text at the origin and a wipeout that is a unit square.
        #expect(tolerances.allSatisfy { !$0.text.isEmpty })
        #expect(tolerances.map(\.text).sorted() == twinTolerances.map(\.text).sorted())

        let wipeouts = Self.wipeouts(sample.dwg.drawing)
        let twinWipeouts = Self.wipeouts(sample.twin.drawing)
        #expect(wipeouts.count == 1)
        #expect(wipeouts.first?.boundary.count == twinWipeouts.first?.boundary.count)
        if let wipeout = wipeouts.first, let twin = twinWipeouts.first {
            for (a, b) in zip(wipeout.boundary, twin.boundary) {
                #expect(abs(a.x - b.x) < 1e-9 && abs(a.y - b.y) < 1e-9)
            }
        }
    }

    @Test(
        "what a DWG does not decode is named by its type, on the layer AutoCAD's DXF puts it on",
        needsCorpus, arguments: releases)
    func notDecodedEntities(release: String) throws {
        let sample = try Self.sample(release)
        let dwg = Self.counts(sample.dwg.warnings, of: .skippedEntities)
        let twin = Self.counts(sample.twin.warnings, of: .skippedEntities)

        #expect(!sample.dwg.warnings.contains { $0.message.contains("NOT_DECODED") })
        #expect(dwg.keys.contains { $0.hasPrefix("VIEWPORT|") })
        // Every type and layer the DXF says, the DWG says with the same count. The DWG says one
        // more: a polyface mesh, which the DXF holds as a POLYLINE.
        for (key, count) in twin { #expect(dwg[key] == count, "\(key)") }
        #expect(Set(dwg.keys).subtracting(twin.keys).sorted() == ["POLYFACE_MESH|0"])
        // The layer is read: not every one of them is layer 0.
        #expect(
            sample.dwg.warnings.contains {
                $0.kind == .skippedEntities && $0.layer != nil && $0.layer != "0"
            })

        #expect(
            Self.counts(sample.dwg.warnings, of: .paperSpaceEntities)
                == Self.counts(sample.twin.warnings, of: .paperSpaceEntities))
        #expect(
            Self.counts(sample.dwg.warnings, of: .paperSpaceEntities) == ["VIEWPORT|": 2])
    }

    @Test(
        "the shapes path counts a DWG's tolerances and wipeout, and says what it skipped, by type",
        needsCorpus, arguments: releases)
    func shapesPath(release: String) async throws {
        let sample = try Self.sample(release)
        let shapes = try await ShapeLoader.load(from: sample.url, format: .dwg)
        let noEdges = Self.counts(shapes.warnings, of: .noEdges)
        #expect(noEdges["TOLERANCE|0"] == 3)
        #expect(noEdges["WIPEOUT|0"] == 1)
        #expect(
            Self.counts(shapes.warnings, of: .skippedEntities)
                == Self.counts(sample.dwg.warnings, of: .skippedEntities))
        #expect(
            shapes.warnings.filter { !$0.isShapesPathOnly }.map(\.message)
                == sample.dwg.warnings.map(\.message))
    }
}

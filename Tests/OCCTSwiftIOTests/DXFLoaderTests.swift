import Foundation
import OCCTSwift
import Testing

@testable import OCCTSwiftIO

@Suite("DXF vector loader")
struct DXFLoaderTests {
    static let dd12 = URL(
        fileURLWithPath: NSString(string: "~/Documents/Modelling/2DFiles/dd12.dxf")
            .expandingTildeInPath)

    /// Loads a real DXF drawing, where it is on this machine, and checks it maps to a non-empty OCCT
    /// compound whose in-plane extent matches the drawing.
    ///
    /// The file is SwiftJWW's DXF of dd12 at drawn size. Skipped where it is absent, as in CI, or
    /// present and not readable by the process (#113). (Hermetic synthetic + ezdxf-oracle coverage
    /// lives in SwiftDXF; the per-file entity-count oracle lives there too).
    @Test(
        .enabled(
            if: RealDrawing.isReadable(DXFLoaderTests.dd12),
            "dd12.dxf is not in the repository, or this process cannot read it"))
    func realDrawingExtent() throws {
        let result = try DXFLoader.load(from: Self.dd12)
        let shape = try #require(result.shapes.first)
        // #require, not a default: since OCCTSwift 3.0.0 a nil here means OCCT reported a void
        // bounding box, which has to fail the assertion rather than read as a zero-size drawing.
        let b = try #require(shape.bounds)
        // Geometry placed correctly in plane: the extent of the file's own coordinates, each ARC
        // over its sweep only. Its X extent is the one `JWWLoaderTests` has for dd12 on the sheet.
        #expect(abs(b.min.x - -124.59) < 0.01 && abs(b.max.x - 122.28) < 0.01)
        #expect(abs(b.min.y - -76.875) < 0.01 && abs(b.max.y - 74.375) < 0.01)
        // flat: all geometry in the Z=0 plane
        #expect(abs(b.min.z) < 1e-6 && abs(b.max.z) < 1e-6)
    }

    /// The #11 primary deliverable: the entity model (TEXT strings + per-entity layers) reachable
    /// through the OCCTSwiftIO import surface, not just the lossy Shape compound.
    @Test(
        .enabled(
            if: RealDrawing.isReadable(DXFLoaderTests.dd12),
            "dd12.dxf is not in the repository, or this process cannot read it"))
    func entityLevelReadKeepsTextAndLayers() throws {
        let dwg = try DXFLoader.readEntities(from: Self.dd12)  // DXF.* in scope via OCCTSwiftIO
        var texts: [String] = []
        var layers = Set<String>()
        for e in dwg.entities {
            switch e {
            case .text(_, _, _, let s, let layer, _):
                texts.append(s)
                layers.insert(layer)
            case .line(_, _, let layer, _): layers.insert(layer)
            case .arc(_, _, _, _, let layer, _): layers.insert(layer)
            case .circle(_, _, let layer, _): layers.insert(layer)
            default: break
            }
        }
        #expect(texts.count > 10)  // TEXT entities preserved...
        #expect(texts.allSatisfy { !$0.isEmpty })  // ...with their strings
        // The file is ASCII and writes its Japanese as `\U+XXXX`, which must come back decoded.
        #expect(texts.allSatisfy { !$0.contains("\\U+") && !$0.contains("\u{FFFD}") })
        #expect(
            texts.contains { $0.unicodeScalars.contains { (0x4E00...0x9FFF).contains($0.value) } })
        #expect(layers.count > 1)  // entities span multiple layers
    }

    /// A bulged LWPOLYLINE segment becomes a real arc edge (ezdxf convention: bulge 1 over a
    /// (0,0)→(2,0) chord is a CCW semicircle dipping to apex (1,−1)).
    @Test func bulgePolylineBecomesArc() throws {
        let dxf = """
            0
            SECTION
            2
            ENTITIES
            0
            LWPOLYLINE
            90
            2
            70
            0
            10
            0.0
            20
            0.0
            42
            1.0
            10
            2.0
            20
            0.0
            0
            ENDSEC
            0
            EOF
            """
        let tmp = FileManager.default.temporaryDirectory.appendingPathComponent(
            "bulge-\(UUID().uuidString).dxf")
        try dxf.write(to: tmp, atomically: true, encoding: .utf8)
        defer { try? FileManager.default.removeItem(at: tmp) }

        let result = try DXFLoader.load(from: tmp)
        let shape = try #require(result.shapes.first)
        // nil = void bounding box (OCCTSwift 3.0.0): fail here rather than default to a zero-size arc.
        let b = try #require(shape.bounds)
        #expect(abs(b.min.x) < 1e-6 && abs(b.max.x - 2) < 1e-6)  // chord endpoints
        #expect(b.min.y < -0.99 && b.min.y > -1.01)  // semicircle apex at y = −1
        #expect(abs(b.max.y) < 1e-6)  // arc stays on/below the chord
    }

    @Test func formatDetection() {
        #expect(CADFileFormat(fileExtension: "dxf") == .dxf)
        #expect(CADFileFormat(fileExtension: "DXF") == .dxf)
    }
}

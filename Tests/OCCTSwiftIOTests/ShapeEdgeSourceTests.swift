import Foundation
import OCCTSwift
import Testing
import simd

@testable import OCCTSwiftIO

/// Each edge of a drawing's compound names the entity it came from (#143).
///
/// The shapes path returned one compound of edges and nothing to say which entity an edge was, so
/// its layer, identity and line type were lost. `ShapeLoadResult.edgeSources` has one source for
/// each edge, in the order of the compound's edges, and `ShapeLoadResult.drawing` is the drawing
/// the indices are of.
///
/// The drawing of the first tests keeps each entity in a band of its own: entity `k` lies in
/// `100 k ... 100 k + 50` in x. So the band an edge lies in says which entity it was made from,
/// whatever the order of the edges, and that is held against what its source says.
@Suite("Edge sources on the shapes path")
struct ShapeEdgeSourceTests {

    // MARK: Building drawings

    private static func line(
        _ a: SIMD2<Double>, _ b: SIMD2<Double>, layer: String = "0", lineType: String? = nil
    ) -> [String] {
        ["0", "LINE", "8", layer] + (lineType.map { ["6", $0] } ?? [])
            + ["10", "\(a.x)", "20", "\(a.y)", "11", "\(b.x)", "21", "\(b.y)"]
    }

    private static func polyline(
        _ vertices: [(point: SIMD2<Double>, bulge: Double)], lineType: String? = nil,
        closed: Bool = false
    ) -> [String] {
        var groups =
            ["0", "LWPOLYLINE", "8", "0"] + (lineType.map { ["6", $0] } ?? [])
            + ["90", "\(vertices.count)", "70", closed ? "1" : "0"]
        for vertex in vertices {
            groups += ["10", "\(vertex.point.x)", "20", "\(vertex.point.y)"]
            groups += ["42", "\(vertex.bulge)"]
        }
        return groups
    }

    /// A clamped cubic of four control points in the band that starts at `x`.
    private static func spline(from x: Double, closed: Bool) -> [String] {
        var groups = [
            "0", "SPLINE", "8", "0", "70", closed ? "9" : "8", "71", "3", "72", "8", "73", "4",
            "74", "0",
        ]
        for knot in [0, 0, 0, 0, 1, 1, 1, 1] { groups += ["40", "\(knot)"] }
        for point in [SIMD2(x, 0), SIMD2(x + 10, 50), SIMD2(x + 40, 50), SIMD2(x + 50, 0)] {
            groups += ["10", "\(point.x)", "20", "\(point.y)", "30", "0"]
        }
        return groups
    }

    private static func block(_ name: String, _ entities: [String]) -> [String] {
        ["0", "BLOCK", "8", "0", "2", name, "70", "0", "10", "0", "20", "0", "3", name]
            + entities + ["0", "ENDBLK", "8", "0"]
    }

    private static func insert(_ name: String, at point: SIMD2<Double>) -> [String] {
        ["0", "INSERT", "8", "0", "2", name, "10", "\(point.x)", "20", "\(point.y)"]
    }

    private static func text(
        _ entities: [String], blocks: [String] = [], tables: [String] = []
    ) -> String {
        let groups =
            ["0", "SECTION", "2", "HEADER", "9", "$INSUNITS", "70", "4", "0", "ENDSEC"]
            + (tables.isEmpty ? [] : ["0", "SECTION", "2", "TABLES"] + tables + ["0", "ENDSEC"])
            + (blocks.isEmpty ? [] : ["0", "SECTION", "2", "BLOCKS"] + blocks + ["0", "ENDSEC"])
            + ["0", "SECTION", "2", "ENTITIES"] + entities + ["0", "ENDSEC", "0", "EOF"]
        return groups.joined(separator: "\n") + "\n"
    }

    /// The vertices of the polyline in band 6: its second segment has no length.
    private static let vertices: [(point: SIMD2<Double>, bulge: Double)] = [
        (SIMD2(600, 0), 0), (SIMD2(620, 0), 0), (SIMD2(620, 0), 0.4), (SIMD2(640, 20), 0),
        (SIMD2(650, 50), 0),
    ]

    /// One entity to a band: lines, an arc, a circle, a polyline of four segments (one of no
    /// length, one an arc), an ellipse, a spline closed by a line and an open one, a line in a
    /// block, and between them entities that make no edge (a text, a point, a line of no length,
    /// a solid fill).
    private static func banded() throws -> DXF.Drawing {
        var entities: [String] = []
        entities += line(SIMD2(0, 0), SIMD2(50, 50))
        entities += ["0", "TEXT", "8", "0", "10", "100", "20", "0", "40", "2.5", "1", "note"]
        entities += [
            "0", "ARC", "8", "0", "10", "225", "20", "25", "40", "25", "50", "0", "51", "180",
        ]
        entities += ["0", "CIRCLE", "8", "0", "10", "325", "20", "25", "40", "25"]
        entities += ["0", "POINT", "8", "0", "10", "400", "20", "0"]
        entities += line(SIMD2(500, 0), SIMD2(500, 0))
        entities += polyline(vertices)
        entities += [
            "0", "ELLIPSE", "8", "0", "10", "725", "20", "25", "30", "0", "11", "25", "21", "0",
            "31", "0", "40", "0.5", "41", "0", "42", "\(2 * Double.pi)",
        ]
        entities += spline(from: 800, closed: true)
        entities += spline(from: 900, closed: false)
        entities += [
            "0", "SOLID", "8", "0", "10", "1000", "20", "0", "11", "1050", "21", "0",
            "12", "1050", "22", "50", "13", "1000", "23", "50",
        ]
        entities += line(SIMD2(1100, 50), SIMD2(1150, 0))
        entities += insert("B", at: SIMD2(1200, 0))
        return try DXF.read(
            text: text(entities, blocks: block("B", line(SIMD2(0, 0), SIMD2(50, 50)))),
            options: DXFLoader.shapeReadOptions)
    }

    // MARK: Measuring

    private static func edges(of result: ShapeLoadResult) -> [Edge] {
        guard let shape = result.shapes.first else { return [] }
        return shape.subShapes(ofType: .edge).compactMap { Edge($0) }
    }

    /// The band an entity was drawn in, from a place on it.
    private static func band(of entity: DXF.Entity) -> Int? {
        let x: Double?
        switch entity {
        case .line(let a, _, _, _): x = a.x
        case .circle(let centre, _, _, _): x = centre.x
        case .arc(let centre, _, _, _, _, _): x = centre.x
        case .point(let at, _, _): x = at.x
        case .polyline(let vertices, _, _, _): x = vertices.first?.point.x
        case .ellipse(let centre, _, _, _, _, _, _): x = centre.x
        case .spline(let spline): x = spline.controlPoints.first?.x
        default: x = nil
        }
        return x.map { Int(($0 / 100).rounded(.down)) }
    }

    /// The band an edge lies in, or `nil` when it lies in none.
    private static func band(of edge: Edge) -> Int? {
        guard let box = edge.bounds else { return nil }
        let band = Int(((box.min.x + box.max.x) / 200).rounded(.down))
        let low = Double(band) * 100
        return box.min.x >= low - 0.01 && box.max.x <= low + 50.01 ? band : nil
    }

    private static func ends(of edge: Edge) -> [SIMD2<Double>] {
        guard let range = edge.parameterBounds, let a = edge.point(at: range.first),
            let b = edge.point(at: range.last)
        else { return [] }
        return [SIMD2(a.x, a.y), SIMD2(b.x, b.y)]
    }

    /// The pieces the sources name, by the band of the entity each names, in order.
    ///
    /// Each edge is held to lie in the band of the entity its source names.
    private static func piecesByBand(_ result: ShapeLoadResult) throws -> [Int: [Int]] {
        let drawing = try #require(result.drawing)
        let edges = edges(of: result)
        #expect(result.edgeSources.count == edges.count)
        var out: [Int: [Int]] = [:]
        for (edge, source) in zip(edges, result.edgeSources) {
            let entity = try #require(
                drawing.entities.indices.contains(source.entityIndex)
                    ? drawing.entities[source.entityIndex] : nil)
            let wanted = try #require(band(of: entity))
            #expect(band(of: edge) == wanted, "an edge of entity \(source.entityIndex)")
            out[wanted, default: []].append(source.piece)
        }
        return out
    }

    // MARK: The invariant

    @Test("there is one source for each edge, in the order of the compound's edges")
    func oneSourceForEachEdge() throws {
        let result = DXFLoader.shapes(of: try Self.banded())
        let drawing = try #require(result.drawing)
        // The block is expanded: the drawing the indices are of holds its line.
        #expect(drawing.entities.count == 13)
        // Each in a band of its own; the text and the solid fill are asked for no band.
        #expect(Set(drawing.entities.compactMap(Self.band)).count == 11)
        let pieces = try Self.piecesByBand(result)
        #expect(
            pieces == [
                0: [0], 2: [0], 3: [0], 6: [0, 2, 3], 7: [0], 8: [0, 1], 9: [0], 11: [0],
                12: [0],
            ])
        #expect(Self.edges(of: result).count == 12)
        // In the order of the entities.
        let indices = result.edgeSources.map(\.entityIndex)
        #expect(indices == indices.sorted())
        // What made no edge is in the drawing and in no source.
        #expect(result.warnings.contains { $0.kind == .noEdges && $0.type == "TEXT" })
        #expect(result.warnings.contains { $0.kind == .noEdges && $0.type == "SOLID" })
        #expect(result.warnings.contains { $0.kind == .degenerate && $0.type == "LINE" })
    }

    @Test("a polyline's piece is the segment, which starts at the vertex of that index")
    func polylineSegments() throws {
        let result = DXFLoader.shapes(of: try Self.banded())
        let drawing = try #require(result.drawing)
        var seen = 0
        for (edge, source) in zip(Self.edges(of: result), result.edgeSources) {
            guard case .polyline = drawing.entities[source.entityIndex] else { continue }
            seen += 1
            let ends = Self.ends(of: edge)
            #expect(ends.count == 2)
            for vertex in [Self.vertices[source.piece], Self.vertices[source.piece + 1]] {
                #expect(
                    ends.contains { simd_length($0 - vertex.point) < 1e-6 },
                    "segment \(source.piece) has no end at \(vertex.point)")
            }
        }
        #expect(seen == 3)
    }

    @Test("the segment that closes a closed polyline starts at its last vertex")
    func closedPolyline() throws {
        let entities = Self.polyline(
            [(SIMD2(0, 0), 0), (SIMD2(50, 0), 0), (SIMD2(50, 50), 0)], closed: true)
        let result = DXFLoader.shapes(
            of: try DXF.read(text: Self.text(entities), options: DXFLoader.shapeReadOptions))
        #expect(result.edgeSources.map(\.piece) == [0, 1, 2])
        #expect(result.edgeSources.allSatisfy { $0.entityIndex == 0 })
        let closing = try #require(Self.edges(of: result).last)
        let ends = Self.ends(of: closing)
        for corner in [SIMD2(50.0, 50.0), SIMD2(0.0, 0.0)] {
            #expect(ends.contains { simd_length($0 - corner) < 1e-6 })
        }
    }

    @Test("the vertex of a POINT is in the compound and has no source")
    func pointHasNoSource() throws {
        let entities =
            ["0", "POINT", "8", "0", "10", "400", "20", "0"]
            + Self.line(SIMD2(0, 0), SIMD2(50, 50))
        let result = DXFLoader.shapes(
            of: try DXF.read(text: Self.text(entities), options: DXFLoader.shapeReadOptions))
        #expect(Self.edges(of: result).count == 1)
        #expect(result.edgeSources == [DrawingEdgeSource(entityIndex: 1, piece: 0, layer: "0")])
        // The line's two and the point's one.
        #expect(result.shapes.first?.subShapes(ofType: .vertex).count == 3)
    }

    @Test("an ellipse or a spline built as a fit names each fitted piece, in order")
    func fallbackFit() throws {
        let result = DXFLoader.shapes(of: try Self.banded(), curves: { _, _ in .notBuilt })
        let pieces = try Self.piecesByBand(result)
        for band in [7, 8, 9] {
            let fitted = try #require(pieces[band])
            #expect(fitted.count > 1, "band \(band) is \(fitted.count) pieces")
            #expect(fitted == Array(0..<fitted.count))
        }
        // The rest is as it was.
        #expect(pieces[0] == [0])
        #expect(pieces[6] == [0, 2, 3])
        #expect(pieces[12] == [0])
        #expect(Set(pieces.keys) == [0, 2, 3, 6, 7, 8, 9, 11, 12])
        // Counted as fitted, and not as missing from the compound.
        #expect(
            result.warnings.contains {
                $0.kind == .fitted && $0.type == "ELLIPSE" && $0.count == 1
            })
        #expect(!result.warnings.contains { $0.kind == .notBuilt })
    }

    @Test("a drawing with no edge has the drawing and no sources")
    func noEdges() throws {
        let entities = ["0", "TEXT", "8", "0", "10", "1", "20", "1", "40", "2.5", "1", "note"]
        let result = DXFLoader.shapes(
            of: try DXF.read(text: Self.text(entities), options: DXFLoader.shapeReadOptions))
        #expect(result.shapes.isEmpty)
        #expect(result.edgeSources.isEmpty)
        #expect(result.drawing?.entities.count == 1)
    }

    // MARK: From a file to the dashed edges

    /// A drawing whose lines lie at heights of their own: a solid one at 0, and dashed ones at 10
    /// (the line type on the entity), 20 (on its layer), 30 (in a block) and 40 (a polyline of
    /// two segments), and a dashed circle whose lowest point is at 50.
    private static func dashedText() -> String {
        let tables = [
            "0", "TABLE", "2", "LTYPE", "70", "2",
            "0", "LTYPE", "2", "CONTINUOUS", "70", "0", "3", "Solid line", "72", "65", "73", "0",
            "40", "0",
            "0", "LTYPE", "2", "HIDDEN", "70", "0", "3", "Hidden", "72", "65", "73", "2",
            "40", "9.525", "49", "6.35", "49", "-3.175",
            "0", "ENDTAB",
            "0", "TABLE", "2", "LAYER", "70", "2",
            "0", "LAYER", "2", "0", "70", "0", "62", "7", "6", "CONTINUOUS",
            "0", "LAYER", "2", "HID", "70", "0", "62", "7", "6", "HIDDEN",
            "0", "ENDTAB",
        ]
        var entities: [String] = []
        entities += line(SIMD2(0, 0), SIMD2(100, 0))
        entities += line(SIMD2(0, 10), SIMD2(100, 10), lineType: "HIDDEN")
        entities += line(SIMD2(0, 20), SIMD2(100, 20), layer: "HID")
        entities += insert("B", at: SIMD2(0, 30))
        entities += polyline(
            [(SIMD2(0, 40), 0), (SIMD2(50, 40), 0), (SIMD2(100, 40), 0)], lineType: "HIDDEN")
        entities += [
            "0", "CIRCLE", "8", "0", "6", "HIDDEN", "10", "50", "20", "55", "40", "5",
        ]
        return text(
            entities,
            blocks: block("B", line(SIMD2(0, 0), SIMD2(100, 0), lineType: "HIDDEN")),
            tables: tables)
    }

    @Test("a caller picks the edges of dashed entities out of a DXF's compound")
    func dashedEdges() async throws {
        let url = try DrawingLoaderTests.temporaryFile("dashed.dxf", Data(Self.dashedText().utf8))
        let result = try await ShapeLoader.load(from: url, format: .dxf)
        let drawing = try #require(result.drawing)
        let compound = try #require(result.shapes.first)
        let edges = compound.subShapes(ofType: .edge)
        #expect(edges.count == 7)
        #expect(result.edgeSources.count == edges.count)

        // What a caller writes: the line type each edge's entity is drawn with.
        var dashed: [Shape] = []
        var solid: [Shape] = []
        for (edge, source) in zip(edges, result.edgeSources) {
            let name = drawing.effectiveLineType(ofEntityAt: source.entityIndex)
            if drawing.lineType(named: name)?.isContinuous ?? true {
                solid.append(edge)
            } else {
                dashed.append(edge)
            }
        }
        func heights(_ shapes: [Shape]) -> [Int] {
            shapes.compactMap { Edge($0)?.bounds }.map { Int($0.min.y.rounded()) }.sorted()
        }
        #expect(heights(solid) == [0])
        #expect(heights(dashed) == [10, 20, 30, 40, 40, 50])

        // The layer and the identity are reached the same way.
        #expect(result.edgeSources.map(\.layer) == ["0", "0", "HID", "0", "0", "0", "0"])
        let byLayer = try #require(result.edgeSources.first { $0.layer == "HID" })
        #expect(drawing.lineTypeName(ofEntityAt: byLayer.entityIndex) == nil)
        #expect(drawing.effectiveLineType(ofEntityAt: byLayer.entityIndex) == "HIDDEN")
        #expect(drawing.identities.count == drawing.entities.count)
        let inBlock = result.edgeSources.filter {
            !drawing.identity(ofEntityAt: $0.entityIndex).via.isEmpty
        }
        #expect(inBlock.count == 1)
    }

    // MARK: The other formats

    @Test("a DWG and a JWW have the drawing and a source for each edge")
    func drawingFormats() async throws {
        let files: [(URL, CADFileFormat)] = [
            (DrawingLoaderTests.plateDXF, .dxf), (DrawingLoaderTests.plateDWG, .dwg),
            (try DrawingLoaderTests.temporaryFile("plate.jww", JWWFixture.plate()), .jww),
        ]
        for (url, format) in files {
            let result = try await ShapeLoader.load(from: url, format: format)
            let count = Self.edges(of: result).count
            #expect(count > 0, "\(format)")
            #expect(result.edgeSources.count == count, "\(format)")
            let drawing = try #require(result.drawing)
            #expect(
                result.edgeSources.allSatisfy { drawing.entities.indices.contains($0.entityIndex) },
                "\(format)")
        }
    }

    @Test("a format with no drawing has neither")
    func noDrawing() async throws {
        let box = try #require(Shape.box(width: 1, height: 1, depth: 1))
        let url = try DrawingLoaderTests.temporaryFile("box.brep", Data())
        try await ExportManager.export(shapes: [box], format: .brep, to: url)
        let result = try await ShapeLoader.load(from: url, format: .brep)
        #expect(result.shapes.count == 1)
        #expect(result.drawing == nil)
        #expect(result.edgeSources.isEmpty)
        #expect(ShapeLoadResult().drawing == nil)
        #expect(ShapeLoadResult().edgeSources.isEmpty)
    }
}

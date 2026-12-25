import Foundation
import OCCTSwift
import Testing

@testable import OCCTSwiftIO

/// A point a PDF path repeats where a run of lines meets a curve, read through `DrawingLoader`.
///
/// It is a `lineto` to where the pen already is, between a curve and the lines beside it. From
/// OCCTSwiftPDF 0.10.0 the typed read has that vertex once in the polyline of the lines, and a
/// run left with two vertices is a `LINE`; on 0.9.0 the polyline had the vertex twice, so one
/// line beside a curve was a polyline of three vertices, and the shapes path counted a piece of
/// no size.
///
/// Each page is `PDFFixture`'s and carries no third party drawing. The curve is one Bezier curve
/// that is no arc, from (450, 150) to (750, 150) in points, and the lines run on from its end or
/// in to its start.
@Suite("Drawing loader: PDF joint vertices")
struct DrawingLoaderPDFJointVertexTests {
    typealias Entities = DrawingLoaderPDFEntityTests

    static let start = (450.0, 150.0)
    static let end = (750.0, 150.0)
    /// The curve, from ``start`` to ``end``.
    static let bezier = "550 210 650 90 \(end.0) \(end.1) c"
    /// Where the lines after the curve go, and where the lines before it come from, in order.
    static let after = [(780.0, 300.0), (700.0, 350.0)]
    static let before = [(300.0, 350.0), (380.0, 300.0)]

    /// The curve and then `lines` lines from its end, in one subpath, with the end written
    /// `repeats` more times between them as a `lineto`.
    static func curveThenLines(_ lines: Int, repeats: Int) -> String {
        var out = ["\(start.0) \(start.1) m", bezier]
        out += Array(repeating: "\(end.0) \(end.1) l", count: repeats)
        out += after.prefix(lines).map { "\($0.0) \($0.1) l" }
        return out.joined(separator: "\n") + " S"
    }

    /// `lines` lines that end where the curve starts and then the curve, in one subpath, with
    /// the start written `repeats` more times between them as a `lineto`.
    static func linesThenCurve(_ lines: Int, repeats: Int) -> String {
        let corners = before.suffix(lines)
        var out = corners.enumerated().map { "\($1.0) \($1.1) \($0 == 0 ? "m" : "l")" }
        out += Array(repeating: "\(start.0) \(start.1) l", count: repeats + 1)
        out.append(bezier)
        return out.joined(separator: "\n") + " S"
    }

    static func read(_ content: String) throws -> DXF.Drawing {
        try DrawingLoaderPDFTests.read(PDFFixture(pages: [content])).drawing
    }

    /// The vertices of the first polyline of `drawing`; empty when it has none.
    static func vertices(_ drawing: DXF.Drawing) -> [DXF.Point] {
        for entity in drawing.entities {
            if case .polyline(let vertices, _, _, _) = entity { return vertices.map(\.point) }
        }
        return []
    }

    @Test(
        "two lines after a curve, with the joint written again, are a polyline of three vertices",
        arguments: [1, 2])
    func linesAfter(repeats: Int) throws {
        let drawing = try Self.read(Self.curveThenLines(2, repeats: repeats))
        #expect(drawing.entities.map(\.typeName) == ["SPLINE", "POLYLINE"])
        let vertices = Self.vertices(drawing)
        #expect(vertices.count == 3)
        if let first = vertices.first {
            #expect(Entities.distance(first, Entities.millimetres(Self.end)) < Entities.position)
        }
        // It is the read of the path that writes the joint once.
        let plain = try Self.read(Self.curveThenLines(2, repeats: 0))
        #expect(drawing.entities.map { "\($0)" } == plain.entities.map { "\($0)" })
        #expect(DrawingLoaderPDFRepeatedPointTests.points(in: drawing) == 0)
    }

    @Test(
        "two lines before a curve, with the joint written again, are a polyline of three vertices",
        arguments: [1, 2])
    func linesBefore(repeats: Int) throws {
        let drawing = try Self.read(Self.linesThenCurve(2, repeats: repeats))
        #expect(drawing.entities.map(\.typeName) == ["POLYLINE", "SPLINE"])
        let vertices = Self.vertices(drawing)
        #expect(vertices.count == 3)
        if let last = vertices.last {
            #expect(Entities.distance(last, Entities.millimetres(Self.start)) < Entities.position)
        }
        let plain = try Self.read(Self.linesThenCurve(2, repeats: 0))
        #expect(drawing.entities.map { "\($0)" } == plain.entities.map { "\($0)" })
    }

    @Test(
        "one line beside a curve, with the joint written again, is a LINE",
        arguments: [true, false])
    func oneLine(after: Bool) throws {
        func content(_ repeats: Int) -> String {
            after
                ? Self.curveThenLines(1, repeats: repeats)
                : Self.linesThenCurve(1, repeats: repeats)
        }
        let drawing = try Self.read(content(1))
        #expect(
            drawing.entities.map(\.typeName) == (after ? ["SPLINE", "LINE"] : ["LINE", "SPLINE"]))
        let plain = try Self.read(content(0))
        #expect(drawing.entities.map { "\($0)" } == plain.entities.map { "\($0)" })
        #expect(DrawingLoaderPDFRepeatedPointTests.points(in: drawing) == 0)
    }

    @Test(
        "two lines after a recovered arc, with the joint written again, are three vertices",
        arguments: [1, 2])
    func linesAfterArc(repeats: Int) throws {
        // The arc is eight chords, which every floor since 0.4.0 fits, so only the joint is
        // under test: upstream reads a joint with a recovered entity on another branch than a
        // joint with a curve. This read is the same on 0.9.0, so the test holds that branch
        // where it is and does not show the change of 0.10.0.
        let arc = DrawingLoaderPDFSevenChordArcTests.self
        func content(_ repeats: Int) -> String {
            let angle = (arc.from + arc.sweep) * .pi / 180
            let x = PDFFixture.number(arc.center.0 + arc.radius * cos(angle))
            let y = PDFFixture.number(arc.center.1 + arc.radius * sin(angle))
            var out = [String(arc.arc(chords: 8).dropLast(2))]
            out += Array(repeating: "\(x) \(y) l", count: repeats)
            out += ["150 420 l", "100 380 l"]
            return out.joined(separator: "\n") + " S"
        }
        let drawing = try Self.read(content(repeats))
        #expect(drawing.entities.map(\.typeName) == ["ARC", "POLYLINE"])
        #expect(Self.vertices(drawing).count == 3)
        let plain = try Self.read(content(0))
        #expect(drawing.entities.map { "\($0)" } == plain.entities.map { "\($0)" })
    }

    @Test("the shapes path has an edge for the curve and each line, and nothing of no size")
    func edges() throws {
        let result = DXFLoader.shapes(of: try Self.read(Self.curveThenLines(2, repeats: 1)))
        let edges = try #require(result.shapes.first).subShapes(ofType: .edge)
        #expect(edges.count == 3)
        #expect(result.edgeSources.map(\.entityIndex) == [0, 1, 1])
        #expect(!result.warnings.contains { $0.isShapesPathOnly })
    }

    @Test("a vertex written again inside the lines, away from the curve, stays in the polyline")
    func insideLines() throws {
        // Only the joint is read once (OCCTSwiftPDF 0.10.0): a doubled vertex elsewhere in a
        // polyline that is not fitted is kept as the file writes it.
        let corner = Self.after[0]
        let content =
            ["\(Self.start.0) \(Self.start.1) m", Self.bezier, "\(corner.0) \(corner.1) l"]
            + ["\(corner.0) \(corner.1) l", "\(Self.after[1].0) \(Self.after[1].1) l"]
        let drawing = try Self.read(content.joined(separator: "\n") + " S")
        #expect(drawing.entities.map(\.typeName) == ["SPLINE", "POLYLINE"])
        #expect(Self.vertices(drawing).count == 4)
    }
}

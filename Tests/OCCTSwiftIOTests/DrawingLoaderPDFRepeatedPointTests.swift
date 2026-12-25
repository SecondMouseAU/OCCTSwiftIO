import Foundation
import OCCTSwift
import Testing

@testable import OCCTSwiftIO

/// A point a PDF path repeats, read through `DrawingLoader`.
///
/// It is a `lineto` to where the pen already is, in a subpath that draws more. From OCCTSwiftPDF
/// 0.9.0 the typed read has no entity for
/// it and does not end a chain of curves at it; on 0.8.0 it was a `LINE` of no length, and a
/// chain with one between two of its curves came back in two pieces.
///
/// Each page is `PDFFixture`'s and carries no third party drawing. The curves are the smooth
/// path of `DrawingLoaderPDFEntityTests`: three Bezier curves end to end that are no conic.
@Suite("Drawing loader: PDF repeated points")
struct DrawingLoaderPDFRepeatedPointTests {
    typealias Entities = DrawingLoaderPDFEntityTests

    /// The smooth path as one subpath, with a `lineto` to where the pen is before each curve
    /// whose index is in `repeats`, and after the last curve for the index 3.
    static func path(repeating repeats: Set<Int> = []) -> String {
        var at = Entities.start
        var out = ["\(at.0) \(at.1) m"]
        for (index, curve) in Entities.path.enumerated() {
            if repeats.contains(index) { out.append("\(at.0) \(at.1) l") }
            out.append(
                "\(curve.first.0) \(curve.first.1) \(curve.second.0) \(curve.second.1) "
                    + "\(curve.end.0) \(curve.end.1) c")
            at = curve.end
        }
        if repeats.contains(Entities.path.count) { out.append("\(at.0) \(at.1) l") }
        return out.joined(separator: "\n") + " S"
    }

    /// One Bezier curve that is no arc, with a `lineto` to where the pen is before it or after
    /// it (or none, for `nil`), and a line elsewhere on the page.
    static func curve(pointFirst: Bool?) -> String {
        let (start, end) = ((450.0, 150.0), (750.0, 150.0))
        let bezier = "550 210 650 90 \(end.0) \(end.1) c"
        var body = [bezier]
        if let pointFirst {
            if pointFirst {
                body.insert("\(start.0) \(start.1) l", at: 0)
            } else {
                body.append("\(end.0) \(end.1) l")
            }
        }
        return (["\(start.0) \(start.1) m"] + body).joined(separator: "\n") + " S\n"
            + PDFFixture.line((100, 100), (400, 100))
    }

    /// How many entities of `drawing` are a `LINE` whose two ends are one point.
    static func points(in drawing: DXF.Drawing) -> Int {
        DrawingLoaderPDFDashedPointTests.points(of: drawing).count
    }

    @Test(
        "a point repeated between two curves of a chain does not end it: one spline",
        arguments: [1, 2])
    func acrossChain(at joint: Int) throws {
        let result = try DrawingLoaderPDFTests.read(
            PDFFixture(pages: [Self.path(repeating: [joint])]))
        let drawing = result.drawing
        #expect(drawing.entities.map(\.typeName) == ["SPLINE"])
        #expect(Self.points(in: drawing) == 0)
        #expect(drawing.identities.first?.locator.hasSuffix(":FITTED") == true)
        // It is the spline of the three curves with no point among them.
        let plain = try DrawingLoaderPDFTests.read(PDFFixture(pages: [Self.path()])).drawing
        #expect(plain.entities.map(\.typeName) == ["SPLINE"])
        #expect(drawing.entities.map { "\($0)" } == plain.entities.map { "\($0)" })
        let spline = try #require(DrawingLoaderPDFTests.splines(drawing).first)
        let first = try #require(spline.controlPoints.first)
        let last = try #require(spline.controlPoints.last)
        let end = try #require(Entities.path.last).end
        #expect(Entities.distance(first, Entities.millimetres(Entities.start)) < Entities.position)
        #expect(Entities.distance(last, Entities.millimetres(end)) < Entities.position)
        // So the shapes path builds one edge of the path, and has nothing of no size to count.
        let shapes = DXFLoader.shapes(of: drawing)
        #expect(shapes.shapes.first?.subShapes(ofType: .edge).count == 1)
        #expect(!shapes.warnings.contains { $0.isShapesPathOnly })
    }

    @Test("a point repeated at either end of the chain is no entity either", arguments: [0, 3])
    func besideChain(at end: Int) throws {
        let drawing = try DrawingLoaderPDFTests.read(
            PDFFixture(pages: [Self.path(repeating: [end])])
        ).drawing
        let plain = try DrawingLoaderPDFTests.read(PDFFixture(pages: [Self.path()])).drawing
        #expect(drawing.entities.map(\.typeName) == ["SPLINE"])
        #expect(drawing.entities.map { "\($0)" } == plain.entities.map { "\($0)" })
    }

    @Test(
        "a point repeated beside a single curve gives no entity of no length",
        arguments: [true, false])
    func besideCurve(pointFirst: Bool) throws {
        let read = try DrawingLoaderPDFTests.read(
            PDFFixture(pages: [Self.curve(pointFirst: pointFirst)]))
        let drawing = read.drawing
        // The curve and the line elsewhere, and nothing for the point.
        #expect(drawing.entities.map(\.typeName) == ["SPLINE", "LINE"])
        #expect(Self.points(in: drawing) == 0)
        #expect(drawing.entityLineTypes.count == drawing.entities.count)
        // The point takes no piece number: each entity is the piece of its path that it is on
        // the page without the point (the operator's index is one more, for the `l`).
        let plain = try DrawingLoaderPDFTests.read(PDFFixture(pages: [Self.curve(pointFirst: nil)]))
        func pieces(_ drawing: DXF.Drawing) -> [Substring?] {
            drawing.identities.map { $0.id.split(separator: ":").last }
        }
        #expect(pieces(drawing) == ["0", "0"])
        #expect(pieces(drawing) == pieces(plain.drawing))
        #expect(Set(drawing.identities.map(\.id)).count == drawing.identities.count)
        // So the shapes path has an edge for each entity and nothing of no size to count.
        let result = DXFLoader.shapes(of: drawing)
        #expect(result.shapes.first?.subShapes(ofType: .edge).count == 2)
        #expect(!result.warnings.contains { $0.kind == .degenerate })
    }

    @Test("a stroke of no length that is a path of its own is still a LINE of no length")
    func ownPath() throws {
        // What 0.9.0 leaves out is a repeated point in a subpath that draws more, not this.
        let content = [
            PDFFixture.line((300, 300), (300, 300)), PDFFixture.line((100, 100), (400, 100)),
        ].joined(separator: "\n")
        let drawing = try DrawingLoaderPDFTests.read(PDFFixture(pages: [content])).drawing
        #expect(drawing.entities.map(\.typeName) == ["LINE", "LINE"])
        #expect(Self.points(in: drawing) == 1)
    }
}

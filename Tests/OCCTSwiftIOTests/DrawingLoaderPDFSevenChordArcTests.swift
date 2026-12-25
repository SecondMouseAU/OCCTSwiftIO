import Foundation
import OCCTSwift
import Testing

@testable import OCCTSwiftIO

/// An arc a PDF draws as seven chords, read through `DrawingLoader`.
///
/// From OCCTSwiftPDF 0.10.0 the typed read fits an arc to a run of seven chords
/// (`PDF.ArcFitting.minimumLineSegments`, 7 by default there and not set here); on 0.9.0 the
/// least was eight, and seven chords stayed a polyline, which the shapes path made seven straight
/// edges of.
///
/// Each page is `PDFFixture`'s and carries no third party drawing. The arc is a quarter of a
/// circle of 60 points about (300, 300), from 20 to 110 degrees, cut at equal angles with every
/// vertex on the circle as a `Double` writes it. A line is on the page too.
@Suite("Drawing loader: PDF arcs of seven chords")
struct DrawingLoaderPDFSevenChordArcTests {
    typealias Entities = DrawingLoaderPDFEntityTests

    // The arc, in points and degrees.
    static let center = (300.0, 300.0)
    static let radius = 60.0
    static let from = 20.0
    static let sweep = 90.0

    /// How far the fitted centre and radius may be from the circle drawn, in millimetres, and
    /// an end of the arc from the end drawn, in degrees: the vertices are on the circle, so
    /// only the arithmetic of the fit is left.
    static let fit = 0.001

    /// The arc as `chords` chords, one open path, drawn counter-clockwise or clockwise.
    static func arc(chords: Int, clockwise: Bool = false) -> String {
        let points = (0...chords).map { vertex -> String in
            let step = sweep * Double(clockwise ? chords - vertex : vertex) / Double(chords)
            let angle = (from + step) * .pi / 180
            let x = PDFFixture.number(center.0 + radius * cos(angle))
            let y = PDFFixture.number(center.1 + radius * sin(angle))
            return "\(x) \(y) \(vertex == 0 ? "m" : "l")"
        }
        return points.joined(separator: " ") + " S"
    }

    /// The arc and a line elsewhere on the page.
    static func page(chords: Int, clockwise: Bool = false) -> PDFFixture {
        PDFFixture(pages: [
            arc(chords: chords, clockwise: clockwise) + "\n"
                + PDFFixture.line((100, 100), (400, 100))
        ])
    }

    @Test(
        "seven chords of a quarter circle are one arc of its centre and radius",
        arguments: [false, true])
    func sevenChords(clockwise: Bool) throws {
        let drawing = try DrawingLoaderPDFTests.read(Self.page(chords: 7, clockwise: clockwise))
            .drawing
        #expect(drawing.entities.map(\.typeName) == ["ARC", "LINE"])
        #expect(drawing.identities.first?.locator.hasSuffix(":FITTED") == true)
        guard
            case .arc(let center, let radius, let startDeg, let endDeg, _, _) =
                drawing.entities.first
        else {
            Issue.record("the seven chords are no arc")
            return
        }
        #expect(Entities.distance(center, Entities.millimetres(Self.center)) < Self.fit)
        #expect(abs(radius - Self.radius * Entities.mm) < Self.fit)
        // An arc of a drawing runs counter-clockwise, whichever way the page drew it.
        #expect(abs(startDeg - Self.from) < Self.fit)
        #expect(abs(endDeg - (Self.from + Self.sweep)) < Self.fit)
    }

    @Test("six chords of the same quarter circle are still a polyline")
    func sixChords() throws {
        let drawing = try DrawingLoaderPDFTests.read(Self.page(chords: 6)).drawing
        #expect(drawing.entities.map(\.typeName) == ["POLYLINE", "LINE"])
        guard case .polyline(let vertices, _, _, _) = drawing.entities.first else { return }
        #expect(vertices.count == 7)
    }

    @Test("the shapes path builds one arc edge of the seven chords, and no straight edge of one")
    func edges() throws {
        let drawing = try DrawingLoaderPDFTests.read(Self.page(chords: 7)).drawing
        let result = DXFLoader.shapes(of: drawing)
        let edges = try #require(result.shapes.first).subShapes(ofType: .edge)
        try #require(result.edgeSources.count == edges.count)
        var kinds: [String] = []
        for edge in edges { kinds.append("\(try #require(Edge(edge)).curveType)") }
        // The arc and the line elsewhere: on 0.9.0 the arc was seven straight edges.
        #expect(kinds == ["circle", "line"])
        #expect(result.edgeSources.map(\.entityIndex) == [0, 1])
        #expect(!result.warnings.contains { $0.isShapesPathOnly })
    }
}

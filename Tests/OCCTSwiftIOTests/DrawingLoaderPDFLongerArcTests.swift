import Foundation
import OCCTSwift
import Testing

@testable import OCCTSwiftIO

/// An arc a PDF draws as more than seven chords on a coarse grid, read through `DrawingLoader`.
///
/// On OCCTSwiftPDF 0.10.0, where seven chords became the least of an arc, a run of seven could
/// take chords that a longer arc needs: the arc came back shorter, on a circle of another radius,
/// and the chords left over stayed a polyline (OCCTSwiftPDF#78). From 0.10.1 the arcs of eight
/// chords or more are found first and a shorter run only in the chords none of them took.
///
/// Each page is `PDFFixture`'s and carries no third party drawing. The two strokes follow the
/// shapes of OCCTSwiftPDF's own `LongerArcTests` (`ten` and `fourteen`): vertices in steps of
/// the grid a 300 dpi driver rounds to, 0.24 points, from a first vertex that is written twice.
/// A line is on the page too.
@Suite("Drawing loader: PDF arcs longer than seven chords")
struct DrawingLoaderPDFLongerArcTests {
    typealias Entities = DrawingLoaderPDFEntityTests

    /// A stroke of chords on the grid, and the arc it is.
    struct Stroke: Sendable, CustomTestStringConvertible {
        var name: String
        /// The vertices, in grid steps from the first.
        var vertices: [(Int, Int)]
        /// The sweep of the arc, in degrees.
        var sweep: Double

        var testDescription: String { name }
    }

    /// Ten chords, of which the first seven fit a circle a fifth larger within the tolerance
    /// of the grid.
    static let ten = Stroke(
        name: "ten chords",
        vertices: [
            (0, 0), (0, 0), (0, 2), (0, 4), (-1, 6), (-2, 7), (-3, 9), (-4, 10), (-6, 11),
            (-8, 11), (-10, 11), (-11, 11),
        ], sweep: 114)

    /// Fourteen chords, of which the fourth to the tenth fit another circle so.
    static let fourteen = Stroke(
        name: "fourteen chords",
        vertices: [
            (0, 0), (0, 0), (0, -2), (1, -4), (2, -6), (4, -7), (5, -8), (7, -8), (9, -8),
            (11, -8), (13, -7), (15, -6), (16, -4), (16, -2), (17, 0), (16, 1),
        ], sweep: 189)

    /// The grid, in points, and where the first vertex of a stroke is.
    static let step = 0.24
    static let origin = (300.0, 300.0)

    /// A vertex of a stroke, in points, as the page writes it: to two decimal places.
    static func point(_ vertex: (Int, Int)) -> (Double, Double) {
        (origin.0 + Double(vertex.0) * step, origin.1 + Double(vertex.1) * step)
    }

    /// The stroke as one open path, and a line elsewhere on the page.
    static func page(_ stroke: Stroke) -> PDFFixture {
        let path = stroke.vertices.enumerated().map { index, vertex -> String in
            let (x, y) = point(vertex)
            return String(format: "%.2f %.2f %@", x, y, index == 0 ? "m" : "l")
        }
        return PDFFixture(pages: [
            path.joined(separator: " ") + " S\n" + PDFFixture.line((100, 100), (400, 100))
        ])
    }

    /// A point of an arc of a drawing, in millimetres.
    static func point(_ center: DXF.Point, _ radius: Double, atDegrees angle: Double) -> DXF.Point {
        DXF.Point(
            center.x + radius * cos(angle * .pi / 180), center.y + radius * sin(angle * .pi / 180))
    }

    @Test(
        "a stroke of more than seven chords is one arc over all of them",
        arguments: [ten, fourteen])
    func whole(stroke: Stroke) throws {
        let drawing = try DrawingLoaderPDFTests.read(Self.page(stroke)).drawing
        // On 0.10.0 a shorter arc is here, with the chords it left as a polyline on one side of
        // it (the ten, whose arc swept 69 degrees) or on both (the fourteen).
        #expect(drawing.entities.map(\.typeName) == ["ARC", "LINE"])
        #expect(drawing.identities.first?.locator.hasSuffix(":FITTED") == true)
        guard
            case .arc(let center, let radius, let startDeg, let endDeg, _, _) =
                drawing.entities.first
        else {
            Issue.record("the chords are no one arc")
            return
        }
        let sweep = (endDeg - startDeg).truncatingRemainder(dividingBy: 360)
        #expect(abs((sweep < 0 ? sweep + 360 : sweep) - stroke.sweep) < 1)
        // The arc ends where the stroke does, to within a step of the grid, whichever way the
        // page drew it.
        let ends = [startDeg, endDeg].map { Self.point(center, radius, atDegrees: $0) }
        let grid = Self.step * Entities.mm
        for vertex in [stroke.vertices[0], stroke.vertices[stroke.vertices.count - 1]] {
            let drawn = Entities.millimetres(Self.point(vertex))
            let nearest = ends.map { Entities.distance($0, drawn) }.min() ?? .infinity
            #expect(nearest < grid, "an end of the stroke is \(nearest) mm from the arc's")
        }
        // Every vertex is on the circle to within a step.
        for vertex in stroke.vertices {
            let drawn = Entities.millimetres(Self.point(vertex))
            #expect(abs(Entities.distance(drawn, center) - radius) < grid)
        }
    }

    @Test("the shapes path builds one arc edge of the ten chords, and no straight edge of one")
    func edges() throws {
        let drawing = try DrawingLoaderPDFTests.read(Self.page(Self.ten)).drawing
        let result = DXFLoader.shapes(of: drawing)
        let edges = try #require(result.shapes.first).subShapes(ofType: .edge)
        try #require(result.edgeSources.count == edges.count)
        var kinds: [String] = []
        for edge in edges { kinds.append("\(try #require(Edge(edge)).curveType)") }
        // The arc and the line elsewhere: on 0.10.0 the arc was shorter, and three straight
        // edges of the chords it left followed it.
        #expect(kinds == ["circle", "line"])
        #expect(result.edgeSources.map(\.entityIndex) == [0, 1])
        #expect(!result.warnings.contains { $0.isShapesPathOnly })
    }
}

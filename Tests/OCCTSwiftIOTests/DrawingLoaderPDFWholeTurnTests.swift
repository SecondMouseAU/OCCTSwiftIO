import Foundation
import OCCTSwift
import Testing

@testable import OCCTSwiftIO

/// What a whole turn of chords on a coarse grid is taken for, read through `DrawingLoader`:
/// a true circle wherever its centre falls on the grid, and a small oval that is no circle.
///
/// OCCTSwiftPDF 0.12.0 and 0.13.0 asked three chi squares of a closed stroke of chords, which
/// take the errors of rounding as independent. Round a circle centred on a grid point, or
/// half a step from one, they repeat with the grid's symmetry, and a true circle was refused
/// up to 4 times in 10 (OCCTSwiftPDF#94). From 0.14.0 the question is whether some circle,
/// stepped round by one angle, has a place within half a grid step in x and in y of each
/// vertex in turn. A run that the older search finds going all the way round is asked the
/// same where its circle has 1.41 grid steps or more of circumference to a chord
/// (OCCTSwiftPDF#89), so a small oval in coarse chords that 0.13.0 read as a `CIRCLE` stays
/// its chords, or the arcs the read finds of its pieces. Finer chords are not asked.
///
/// Each page is `PDFFixture`'s and carries no third party drawing. The strokes follow
/// OCCTSwiftPDF's own tests (LGPL-2.1, as this package is): the circles are the `stepped` of
/// its `SteppedCutTests` at sizes, centres and starts it tries there, and the oval is the
/// `oval` of its `WholeTurnRunTests`. Vertices are in steps of the grid a 300 dpi driver
/// rounds to, 0.24 points. A line is on the page too.
@Suite("Drawing loader: PDF whole turns of chords, circles on the grid and ovals")
struct DrawingLoaderPDFWholeTurnTests {
    typealias Entities = DrawingLoaderPDFEntityTests
    typealias Closed = DrawingLoaderPDFClosedChordCircleTests

    /// A circle cut into equal steps and rounded to the grid, and what 0.13.0 made of it.
    struct Cut: Sendable, CustomTestStringConvertible {
        /// The radius and the centre, in grid steps.
        var radius: Double
        var center: (Double, Double)
        /// How many chords, and the angle of the first vertex, in radians.
        var chords: Int
        var first: Double
        /// What the stroke was read as on 0.13.0, for the record: nothing here asserts it.
        var before: String

        var testDescription: String {
            "\(chords) chords, \(radius) steps about (\(center.0), \(center.1)): was \(before)"
        }

        /// The vertices, in grid steps; the last is the first.
        var vertices: [(Int, Int)] {
            var vertices = (0..<chords).map { index -> (Int, Int) in
                let angle = first + 2 * .pi * Double(index) / Double(chords)
                return (
                    Int((center.0 + radius * cos(angle)).rounded()),
                    Int((center.1 + radius * sin(angle)).rounded())
                )
            }
            vertices.append(vertices[0])
            return vertices
        }
    }

    /// Three circles that 0.13.0 refused, each as measured there.
    ///
    /// Two are centred on a grid point and one half a step from one. The first angles are the
    /// starts 14, 0 and 4 of upstream's `gridCentres` (0.0731, and 0.2513 for each start
    /// after).
    static let cuts: [Cut] = [
        Cut(radius: 9.4, center: (0, 0), chords: 30, first: 3.5913, before: "three arcs"),
        Cut(radius: 6.5, center: (0, 0), chords: 20, first: 0.0731, before: "its chords"),
        Cut(radius: 9, center: (0, 0.5), chords: 24, first: 1.0783, before: "three arcs"),
    ]

    @Test(
        "a circle of chords centred on a grid point or half a step off is one circle",
        arguments: cuts)
    func circle(cut: Cut) throws {
        let vertices = cut.vertices
        #expect(vertices.count == cut.chords + 1)
        let drawing = try DrawingLoaderPDFTests.read(Closed.page(vertices)).drawing
        // On 0.13.0 the stroke is three arcs, or one polyline of all its chords.
        #expect(drawing.entities.map(\.typeName) == ["CIRCLE", "LINE"])
        #expect(drawing.identities.first?.locator.hasSuffix(":FITTED") == true)
        guard case .circle(let center, let radius, _, _) = drawing.entities.first else {
            Issue.record("the chords are no one circle: \(drawing.entities.map(\.typeName))")
            return
        }
        // The circle that was cut is known here: the centre and the radius read are its to
        // within half a step, which is what a vertex is rounded by.
        let grid = Closed.step * Entities.mm
        let expected = Entities.millimetres(Closed.point(cut.center))
        #expect(Entities.distance(center, expected) < grid / 2)
        #expect(abs(radius - cut.radius * grid) < grid / 2)
        // Every vertex is on the circle to within a step.
        for vertex in vertices {
            #expect(abs(Entities.distance(Closed.drawn(vertex), center) - radius) < grid)
        }
    }

    @Test("the shapes path builds one closed circular edge of such a circle", arguments: cuts)
    func edges(cut: Cut) throws {
        let drawing = try DrawingLoaderPDFTests.read(Closed.page(cut.vertices)).drawing
        let result = DXFLoader.shapes(of: drawing)
        let shapes = try #require(result.shapes.first).subShapes(ofType: .edge)
        try #require(result.edgeSources.count == shapes.count)
        var edges: [Edge] = []
        for shape in shapes { edges.append(try #require(Edge(shape))) }
        // The circle and the line elsewhere: on 0.13.0 each arc is an open edge of its own,
        // or every chord a straight edge.
        #expect(edges.map { "\($0.curveType)" } == ["circle", "line"])
        #expect(result.edgeSources.map(\.entityIndex) == [0, 1])
        #expect(!result.warnings.contains { $0.isShapesPathOnly })
        let circle = try #require(edges.first)
        try #require(circle.curveType == .circle)
        #expect(circle.isClosed3D)
        let grid = Closed.step * Entities.mm
        // A whole turn: its length is that of the circle, to half a step of radius.
        #expect(abs(circle.length / (2 * .pi) - cut.radius * grid) < grid / 2)
        let first = try #require(circle.parameterBounds).first
        let center = try #require(circle.centerOfCurvature(at: first))
        let expected = Entities.millimetres(Closed.point(cut.center))
        #expect(Entities.distance(DXF.Point(center.x, center.y), expected) < grid / 2)
    }

    /// A closed oval of semi-axes 8 and 7.6 grid steps, and what its stroke is read as.
    struct Oval: Sendable, CustomTestStringConvertible {
        /// Where the centre is on the grid, in steps, and how far the oval is turned, in
        /// radians.
        var placement: (x: Double, y: Double, turn: Double)
        /// How many chords it is cut into, at equal steps of its parameter.
        var chords: Int
        /// The entities of the stroke, as measured on 0.14.0.
        var read: [String]

        var testDescription: String {
            "\(chords) chords at (\(placement.x), \(placement.y)) turned \(placement.turn)"
        }

        /// The vertices, each rounded to the grid; the last is the first.
        var vertices: [(Int, Int)] {
            let (c, s) = (cos(placement.turn), sin(placement.turn))
            var vertices = (0..<chords).map { index -> (Int, Int) in
                let t = 2 * .pi * Double(index) / Double(chords)
                let (x, y) = (8 * cos(t), 7.6 * sin(t))
                return (
                    Int((placement.x + x * c - y * s).rounded()),
                    Int((placement.y + x * s + y * c).rounded())
                )
            }
            vertices.append(vertices[0])
            return vertices
        }
    }

    /// The oval in 25 chords at three placements where 0.13.0 read it as one `CIRCLE`.
    ///
    /// That is about 1.96 grid steps of circumference to a chord. The first two are placements
    /// of upstream's `ClosedChordShapeTests`. On 0.14.0 it is one polyline of all its chords
    /// at two of them, and at the third a polyline, an arc of 78 degrees and a polyline.
    static let coarse: [Oval] = [
        Oval(placement: (0, 0, 0), chords: 25, read: ["POLYLINE"]),
        Oval(placement: (0.87, 0.13, 1.1), chords: 25, read: ["POLYLINE"]),
        Oval(placement: (0.07, 0.71, 2.09), chords: 25, read: ["POLYLINE", "ARC", "POLYLINE"]),
    ]

    /// The most the arcs of the oval may sweep together, in degrees: half a turn.
    static let ovalSweep = 180.0

    @Test(
        "a small oval in coarse chords is read as its chords, with an arc at most",
        arguments: coarse)
    func oval(oval: Oval) throws {
        let vertices = oval.vertices
        #expect(vertices.count == oval.chords + 1)
        let drawing = try DrawingLoaderPDFTests.read(Closed.page(vertices)).drawing
        let types = drawing.entities.map(\.typeName)
        // On 0.13.0 each of these is ["CIRCLE", "LINE"], and the test stops here.
        try #require(types == oval.read + ["LINE"])
        // Arcs that together went round the turn would be a circle by another name.
        var swept = 0.0
        for case .arc(_, _, let startDeg, let endDeg, _, _) in drawing.entities {
            swept += Closed.sweep(from: startDeg, to: endDeg)
        }
        #expect(swept < Self.ovalSweep, "the arcs sweep \(swept) degrees")
        // The stroke is still there: each vertex is an end of an entity or a vertex of a
        // polyline, or lies on an arc within its sweep, to within a step.
        let grid = Closed.step * Entities.mm
        let stroke = drawing.entities.dropLast()
        for vertex in vertices {
            let drawn = Closed.drawn(vertex)
            let nearest = stroke.map { Closed.distance(drawn, to: $0) }.min() ?? .infinity
            #expect(nearest < grid, "a vertex is \(nearest) mm from what was read")
        }
        // Where the read is one polyline it holds every vertex of the stroke, in order.
        if oval.read == ["POLYLINE"], case .polyline(let read, _, _, _) = drawing.entities.first {
            #expect(read.count == vertices.count)
            for (point, vertex) in zip(read, vertices) {
                #expect(Entities.distance(point.point, Closed.drawn(vertex)) < Entities.position)
            }
        }
        // And the shapes path makes an arc edge of each arc, none of them closed, and
        // straight edges of the rest: on 0.13.0 it is one closed circular edge.
        let result = DXFLoader.shapes(of: drawing)
        let shapes = try #require(result.shapes.first).subShapes(ofType: .edge)
        var arcs = 0
        for shape in shapes {
            let edge = try #require(Edge(shape))
            if edge.curveType == .circle {
                arcs += 1
                #expect(!edge.isClosed3D)
            } else {
                #expect(edge.curveType == .line)
            }
        }
        #expect(arcs == types.filter { $0 == "ARC" }.count)
        if oval.read == ["POLYLINE"] { #expect(shapes.count == oval.chords + 1) }
        #expect(shapes.count - arcs >= 2)
    }

    /// The same oval where it is still one `CIRCLE`, on 0.13.0 and on 0.14.0 alike.
    ///
    /// In 25 chords at a placement where the question passes it, and in 36 chords, about 1.36
    /// grid steps of circumference to a chord, which is under the 1.41 the question is asked
    /// from.
    static let taken: [Oval] = [
        Oval(placement: (0.45, 0.55, 0), chords: 25, read: ["CIRCLE"]),
        Oval(placement: (0.45, 0.55, 0), chords: 36, read: ["CIRCLE"]),
    ]

    @Test(
        "the limit: the oval is still one circle at some placements and in finer chords",
        arguments: taken)
    func limit(oval: Oval) throws {
        // This pins a limit that is open upstream (OCCTSwiftPDF#89) and passes on 0.13.0 too:
        // it is here so that the documents do not say more than the read does, and so that a
        // release that closes the limit shows.
        let vertices = oval.vertices
        #expect(vertices.count == oval.chords + 1)
        let drawing = try DrawingLoaderPDFTests.read(Closed.page(vertices)).drawing
        #expect(drawing.entities.map(\.typeName) == oval.read + ["LINE"])
        guard case .circle(_, let radius, _, _) = drawing.entities.first else { return }
        // Its radius is between the semi-axes of the oval, to half a step.
        let grid = Closed.step * Entities.mm
        #expect(radius > (7.6 - 0.5) * grid && radius < (8 + 0.5) * grid)
    }
}

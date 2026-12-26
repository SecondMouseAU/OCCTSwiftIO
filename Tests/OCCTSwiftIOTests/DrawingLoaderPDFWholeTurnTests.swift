import Foundation
import OCCTSwift
import Testing

@testable import OCCTSwiftIO

/// What a whole turn of chords on a coarse grid is taken for, read through `DrawingLoader`:
/// a true circle cut in equal steps wherever its centre falls on the grid, and a small oval,
/// or a small circle cut in unequal steps, at placements where it is no longer one.
///
/// OCCTSwiftPDF 0.12.0 and 0.13.0 asked three chi squares of a closed stroke of chords, which
/// take the errors of rounding as independent. Round a circle centred on a grid point, or
/// half a step from one, they repeat with the grid's symmetry, and a true circle was refused
/// up to 4 times in 10 (OCCTSwiftPDF#94). From 0.14.0 the question is whether some circle,
/// stepped round by one angle, has a place within half a grid step in x and in y of each
/// vertex in turn. A run that the older search finds going all the way round is asked the
/// same where its circle has 1.41 grid steps or more of circumference to a chord
/// (OCCTSwiftPDF#89), so fewer small ovals in coarse chords are read as a `CIRCLE`: upstream's
/// oval of 8 by 7.6 grid steps in 25 chords at 7 of 40 placements where it was at 33. The
/// others are their chords, or the arcs the read finds of their pieces. Finer chords are not
/// asked. The question asks for one angle of step, so a true circle under ten grid steps of
/// radius that was not cut in equal steps is refused with the ovals.
///
/// Each page is `PDFFixture`'s and carries no third party drawing. The strokes follow
/// OCCTSwiftPDF's own tests (LGPL-2.1, as this package is): the circles are the `stepped` of
/// its `SteppedCutTests` at sizes, centres and starts it tries there, and the oval is the
/// `oval` of its `WholeTurnRunTests`. The circles cut in unequal steps are this suite's own.
/// Vertices are in steps of the grid a 300 dpi driver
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

    /// A closed oval of semi-axes 8 and 7.6 grid steps in 25 chords, about 1.96 grid steps of
    /// circumference to a chord.
    struct Oval: Sendable, CustomTestStringConvertible {
        /// Where the centre is on the grid, in steps, and how far the oval is turned, in
        /// radians.
        var placement: (x: Double, y: Double, turn: Double)

        /// How many chords it is cut into, at equal steps of its parameter.
        static let chords = 25

        var testDescription: String {
            "at (\(placement.x), \(placement.y)) turned \(placement.turn)"
        }

        /// The vertices, each rounded to the grid; the last is the first.
        var vertices: [(Int, Int)] {
            let (c, s) = (cos(placement.turn), sin(placement.turn))
            var vertices = (0..<Self.chords).map { index -> (Int, Int) in
                let t = 2 * .pi * Double(index) / Double(Self.chords)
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

    /// Three placements of the oval where 0.13.0 read it as one `CIRCLE` and 0.14.0 does not.
    ///
    /// The first two are placements of upstream's `ClosedChordShapeTests`. These are not all
    /// placements: at some the oval is a `CIRCLE` still, which is upstream's limit and is in
    /// the documents, not in a test.
    static let ovals: [Oval] = [
        Oval(placement: (0, 0, 0)), Oval(placement: (0.87, 0.13, 1.1)),
        Oval(placement: (0.07, 0.71, 2.09)),
    ]

    @Test("a small oval in coarse chords is not read as a circle", arguments: ovals)
    func oval(oval: Oval) throws {
        let vertices = oval.vertices
        #expect(vertices.count == Oval.chords + 1)
        // On 0.13.0 each of these is ["CIRCLE", "LINE"].
        try Self.expectNoCircle(of: vertices)
    }

    /// A true circle of 8 grid steps of radius cut into 25 chords of unequal steps.
    ///
    /// The step of chord `i` is the mean step, 14.4 degrees, times
    /// 1 + 0.3 cos(2 pi i / 25 + 0.3): from 10 to 19 degrees, so no chord is over the 24 a
    /// chord may subtend, and the chords average 2 grid steps of circumference.
    struct Uneven: Sendable, CustomTestStringConvertible {
        /// The centre, in grid steps, and the angle of the first vertex, in radians.
        var center: (Double, Double)
        var first: Double

        static let radius = 8.0
        static let chords = 25

        var testDescription: String { "about (\(center.0), \(center.1)) from \(first)" }

        /// The vertices, each rounded to the grid; the last is the first.
        var vertices: [(Int, Int)] {
            let weights = (0..<Self.chords).map {
                1 + 0.3 * cos(2 * .pi * Double($0) / Double(Self.chords) + 0.3)
            }
            let total = weights.reduce(0, +)
            var angle = first
            var vertices: [(Int, Int)] = []
            for weight in weights {
                vertices.append(
                    (
                        Int((center.0 + Self.radius * cos(angle)).rounded()),
                        Int((center.1 + Self.radius * sin(angle)).rounded())
                    ))
                angle += 2 * .pi * weight / total
            }
            vertices.append(vertices[0])
            return vertices
        }
    }

    /// Three such circles that 0.13.0 read as one `CIRCLE` and 0.14.0 does not.
    static let uneven: [Uneven] = [
        Uneven(center: (0.31, 0.72), first: 0.1), Uneven(center: (0.87, 0.13), first: 0.1),
        Uneven(center: (0, 0), first: 0.1),
    ]

    @Test("a small circle cut in unequal steps is not read as a circle", arguments: uneven)
    func unevenCut(circle: Uneven) throws {
        // What 0.14.0 costs: the stroke is a true circle, and the question, which asks for
        // one angle of step, refuses it as it refuses the oval. Upstream's README says so.
        // On 0.13.0 each of these is ["CIRCLE", "LINE"].
        let vertices = circle.vertices
        #expect(vertices.count == Uneven.chords + 1)
        // It is a circle: each vertex is within a grid step of the one it was cut from.
        for vertex in vertices {
            let (dx, dy) = (Double(vertex.0) - circle.center.0, Double(vertex.1) - circle.center.1)
            #expect(abs((dx * dx + dy * dy).squareRoot() - Uneven.radius) < 1)
        }
        try Self.expectNoCircle(of: vertices)
    }

    /// Expects the closed stroke of `vertices` to be read as something other than a circle,
    /// with nothing of it lost, and the shapes path to build no closed edge of it.
    ///
    /// How the read splits the stroke into polylines, lines and arcs is not asked: it is not
    /// what the documents claim, and it differs from one placement to the next.
    static func expectNoCircle(of vertices: [(Int, Int)]) throws {
        let drawing = try DrawingLoaderPDFTests.read(Closed.page(vertices)).drawing
        let types = drawing.entities.map(\.typeName)
        // The line elsewhere on the page is last, and the stroke is before it.
        try #require(types.count >= 2 && types.last == "LINE")
        // On 0.13.0 the stroke is a circle and the test stops here.
        try #require(!types.contains("CIRCLE"), "read as \(types)")
        let stroke = drawing.entities.dropLast()
        #expect(stroke.allSatisfy { ["POLYLINE", "LINE", "ARC"].contains($0.typeName) })
        // The stroke is still there: each vertex is an end of an entity or a vertex of a
        // polyline, or lies on an arc within its sweep, to within a step.
        let grid = Closed.step * Entities.mm
        for vertex in vertices {
            let drawn = Closed.drawn(vertex)
            let nearest = stroke.map { Closed.distance(drawn, to: $0) }.min() ?? .infinity
            #expect(nearest < grid, "a vertex is \(nearest) mm from what was read")
        }
        // The shapes path makes an arc edge of each arc, none of them closed, and straight
        // edges of the rest: on 0.13.0 it is one closed circular edge.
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
        // The line elsewhere is a straight edge, and the stroke is an edge or more.
        #expect(shapes.count - arcs >= 1 && shapes.count >= 2)
    }
}

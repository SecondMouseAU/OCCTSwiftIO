import Foundation
import OCCTSwift
import Testing

@testable import OCCTSwiftIO

/// A circle a PDF draws as one closed stroke of chords on a coarse grid, read through
/// `DrawingLoader`.
///
/// Up to OCCTSwiftPDF 0.11.0 such a stroke was two or three arcs, an arc with a chord or two
/// left over, or nothing but its chords, because the search for arcs cut the stroke before
/// its calibrated test saw the whole of it (OCCTSwiftPDF#80). From 0.12.0 a stroke of chords
/// alone that ends where it starts, on a grid of 0.04 to 0.09 mm, is put to that test whole: it
/// is one `CIRCLE` where it has 15 chords or more and three statistics of the whole turn pass,
/// and a stroke the rule refuses is read as before. From 0.14.0 one question stands where the
/// three statistics did: whether each vertex is within half a grid step, in x and in y, of its
/// place on a circle stepped round by one angle (OCCTSwiftPDF#94). The strokes here read the
/// same on 0.12.0, 0.13.0, 0.14.0 and 0.15.0; `DrawingLoaderPDFWholeTurnTests` holds the ones
/// that differ. From 0.15.0 a stroke of 7 to 14 chords is asked too where it carries a driver's
/// marks (OCCTSwiftPDF#90); `DrawingLoaderPDFFewChordCircleTests` holds those.
///
/// Each page is `PDFFixture`'s and carries no third party drawing. The strokes follow
/// OCCTSwiftPDF's own tests (LGPL-2.1, as this package is): the thirty chords are the `thirty`
/// of its `ClosedChordCircleTests`, and the rounded square is the `square` of its
/// `ClosedChordShapeTests` at the placements it is tried at there. Vertices are in steps of the
/// grid a 300 dpi driver rounds to, 0.24 points. A line is on the page too.
@Suite("Drawing loader: PDF circles of one closed stroke of chords")
struct DrawingLoaderPDFClosedChordCircleTests {
    typealias Entities = DrawingLoaderPDFEntityTests

    /// A closed stroke of chords on the grid, and the circle it was cut from.
    struct Stroke: Sendable, CustomTestStringConvertible {
        var name: String
        /// The vertices, in grid steps from the origin of the strokes; the last is the first.
        var vertices: [(Int, Int)]
        /// The centre and the radius of the circle, in grid steps.
        var center: (Double, Double)
        var radius: Double
        /// How far the centre read may be from `center`, in grid steps.
        var within: Double

        var testDescription: String { name }
    }

    /// Thirty chords as a 300 dpi driver cut them, the first vertex written twice.
    ///
    /// The stroke is 19 steps across and 19 up, so its circle is about (-9.5, 0.5), each known
    /// to half a step; upstream's fit of it has a radius of 0.7959 mm, which is 9.4 steps.
    static let thirty = Stroke(
        name: "thirty chords as a driver cut them",
        vertices: [
            (0, 0), (0, 0), (-1, 2), (-1, 4), (-2, 6), (-4, 7), (-5, 8), (-7, 9), (-9, 10),
            (-11, 9), (-13, 9), (-15, 8), (-16, 7), (-18, 5), (-19, 4), (-19, 2), (-19, 0),
            (-19, -2), (-18, -4), (-17, -6), (-16, -7), (-14, -8), (-12, -9), (-10, -9),
            (-8, -9), (-6, -9), (-5, -8), (-3, -7), (-2, -5), (-1, -3), (-1, -1), (0, 0),
        ], center: (-9.5, 0.5), radius: 9.4, within: 1)

    /// Thirty chords cut at equal angles from a circle of 9.4 steps whose centre is on no grid
    /// point and no half step, each vertex rounded to the grid: the circle is known here, and
    /// the centre read is its to within half a step, which is what a vertex is rounded by.
    static let even: Stroke = {
        let (center, radius) = ((0.31, 0.72), 9.4)
        let vertices = (0...30).map { index -> (Int, Int) in
            let angle = Double(index % 30) * .pi / 15 + 0.1
            return (
                Int((center.0 + radius * cos(angle)).rounded()),
                Int((center.1 + radius * sin(angle)).rounded())
            )
        }
        return Stroke(
            name: "thirty chords at equal angles", vertices: vertices, center: center,
            radius: radius, within: 0.5)
    }()

    /// Where on the grid a rounded square is put, in steps, and how far it is turned, in
    /// radians.
    static let placements: [(x: Double, y: Double, turn: Double)] = [
        (0, 0, 0), (0.45, 0.55, 0), (0.31, 0.72, 0.4), (0.87, 0.13, 1.1), (0.25, 0.5, 2.0),
        (0.62, 0.94, 2.9), (0.08, 0.41, 4.2), (0.77, 0.66, 5.5),
    ]

    /// A square of half-side 5 steps with corners of radius 3.5, each corner cut into four
    /// chords and each side one chord, rounded to the grid: a closed stroke of twenty chords
    /// that is 0.3 of a step off its best circle, less than the rounding.
    static func roundedSquare(at placement: (x: Double, y: Double, turn: Double)) -> [(Int, Int)] {
        let (corner, arcChords) = (3.5, 4)
        let inner = (5 - corner) * 2.0.squareRoot()
        var vertices: [(Int, Int)] = []
        for side in 0..<4 {
            let middle = .pi / 2 * Double(side) + placement.turn
            for index in 0...arcChords {
                let angle = middle - .pi / 4 + .pi / 2 * Double(index) / Double(arcChords)
                let vertex = (
                    Int((inner * cos(middle) + corner * cos(angle) + placement.x).rounded()),
                    Int((inner * sin(middle) + corner * sin(angle) + placement.y).rounded())
                )
                if let last = vertices.last, last == vertex { continue }
                vertices.append(vertex)
            }
        }
        if let first = vertices.first, let last = vertices.last, first != last {
            vertices.append(first)
        }
        return vertices
    }

    /// The grid, in points, and where the origin of a stroke is.
    static let step = 0.24
    static let origin = (300.0, 300.0)

    /// A place given in grid steps, in points.
    static func point(_ steps: (Double, Double)) -> (Double, Double) {
        (origin.0 + steps.0 * step, origin.1 + steps.1 * step)
    }

    /// A vertex of a stroke, in millimetres of the drawing.
    static func drawn(_ vertex: (Int, Int)) -> DXF.Point {
        Entities.millimetres(point((Double(vertex.0), Double(vertex.1))))
    }

    /// The vertices as one path that ends where it starts, written to two decimal places, and
    /// a line elsewhere on the page.
    static func page(_ vertices: [(Int, Int)]) -> PDFFixture {
        let path = vertices.enumerated().map { index, vertex -> String in
            let (x, y) = point((Double(vertex.0), Double(vertex.1)))
            return String(format: "%.2f %.2f %@", x, y, index == 0 ? "m" : "l")
        }
        return PDFFixture(pages: [
            path.joined(separator: " ") + " S\n" + PDFFixture.line((100, 100), (400, 100))
        ])
    }

    @Test("a closed stroke of thirty chords is one circle", arguments: [thirty, even])
    func circle(stroke: Stroke) throws {
        #expect(stroke.vertices.count >= 31)
        let drawing = try DrawingLoaderPDFTests.read(Self.page(stroke.vertices)).drawing
        // On 0.11.0 the driver's stroke is three arcs, and the one cut at equal angles three
        // arcs and a polyline of the chords they left.
        #expect(drawing.entities.map(\.typeName) == ["CIRCLE", "LINE"])
        #expect(drawing.identities.first?.locator.hasSuffix(":FITTED") == true)
        guard case .circle(let center, let radius, _, _) = drawing.entities.first else {
            Issue.record("the chords are no one circle: \(drawing.entities.map(\.typeName))")
            return
        }
        // The radius is the circle's to within half a step, and the centre as near as the
        // stroke says where it is.
        let grid = Self.step * Entities.mm
        let expected = Entities.millimetres(Self.point(stroke.center))
        #expect(Entities.distance(center, expected) < stroke.within * grid)
        #expect(abs(radius - stroke.radius * grid) < grid / 2)
        // Every vertex is on the circle to within a step.
        for vertex in stroke.vertices {
            #expect(abs(Entities.distance(Self.drawn(vertex), center) - radius) < grid)
        }
    }

    @Test(
        "the shapes path builds one closed circular edge of the thirty chords",
        arguments: [thirty, even])
    func edges(stroke: Stroke) throws {
        let drawing = try DrawingLoaderPDFTests.read(Self.page(stroke.vertices)).drawing
        let result = DXFLoader.shapes(of: drawing)
        let shapes = try #require(result.shapes.first).subShapes(ofType: .edge)
        try #require(result.edgeSources.count == shapes.count)
        var edges: [Edge] = []
        for shape in shapes { edges.append(try #require(Edge(shape))) }
        // The circle and the line elsewhere: on 0.11.0 each of the three arcs is an edge of
        // its own, and the four chords they left of the second stroke are straight edges.
        #expect(edges.map { "\($0.curveType)" } == ["circle", "line"])
        #expect(result.edgeSources.map(\.entityIndex) == [0, 1])
        #expect(!result.warnings.contains { $0.isShapesPathOnly })
        let circle = try #require(edges.first)
        try #require(circle.curveType == .circle)
        #expect(circle.isClosed3D)
        let grid = Self.step * Entities.mm
        // A whole turn: its length is that of the circle, to half a step of radius.
        #expect(abs(circle.length / (2 * .pi) - stroke.radius * grid) < grid / 2)
        let first = try #require(circle.parameterBounds).first
        let center = try #require(circle.centerOfCurvature(at: first))
        let expected = Entities.millimetres(Self.point(stroke.center))
        #expect(
            Entities.distance(DXF.Point(center.x, center.y), expected) < stroke.within * grid)
    }

    /// What the stroke of the rounded square is read as at each of the placements, as measured
    /// on 0.12.0 and the same on 0.13.0, 0.14.0 and 0.15.0: its chords, but for one placement where
    /// eight of them are an arc of 117 degrees.
    static let squareReads: [[String]] = placements.indices.map {
        $0 == 5 ? ["POLYLINE", "ARC", "POLYLINE"] : ["POLYLINE"]
    }

    /// The most the arcs of a rounded square may sweep together, in degrees: half a turn.
    static let squareSweep = 180.0

    @Test(
        "a small square with rounded corners is read as its chords, with an arc at most",
        arguments: 0..<placements.count)
    func roundedSquare(placement: Int) throws {
        let vertices = Self.roundedSquare(at: Self.placements[placement])
        // Twenty chords, which is over the fifteen the rule asks for: its count alone does not
        // keep the stroke from the rule. What refuses it is not shown here. Upstream's
        // `ClosedChordShapeTests` shows that from 0.14.0 it is the question of the cut where
        // the stroke gets that far, at seven of these eight placements or more: each side is
        // one long chord between four short ones, and no circle stepped round by one angle
        // has a place within half a step of each vertex. On 0.12.0 and 0.13.0 it was how
        // evenly the turn is cut, one of the three statistics. This test passes on 0.11.0
        // too, which had no such rule: it is here so that a looser rule shows.
        #expect(vertices.count == 21)
        let drawing = try DrawingLoaderPDFTests.read(Self.page(vertices)).drawing
        let types = drawing.entities.map(\.typeName)
        #expect(types == Self.squareReads[placement] + ["LINE"])
        // Arcs that together went round the turn would be a circle by another name.
        var swept = 0.0
        for case .arc(_, _, let startDeg, let endDeg, _, _) in drawing.entities {
            swept += Self.sweep(from: startDeg, to: endDeg)
        }
        #expect(swept < Self.squareSweep, "the arcs sweep \(swept) degrees")
        // The stroke is still there, as what the read made of it before: each vertex is an
        // end of an entity or a vertex of a polyline, or lies on an arc within its sweep, to
        // within a step.
        let grid = Self.step * Entities.mm
        let stroke = drawing.entities.dropLast()
        for vertex in vertices {
            let drawn = Self.drawn(vertex)
            let nearest = stroke.map { Self.distance(drawn, to: $0) }.min() ?? .infinity
            #expect(nearest < grid, "a vertex is \(nearest) mm from what was read")
        }
        // And the shapes path makes an arc edge of each arc, none of them closed, and
        // straight edges of the rest.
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
        #expect(shapes.count - arcs >= 2)
    }

    /// The sweep of an arc of a drawing, which runs counter-clockwise, in degrees.
    static func sweep(from startDeg: Double, to endDeg: Double) -> Double {
        let sweep = (endDeg - startDeg).truncatingRemainder(dividingBy: 360)
        return sweep <= 0 ? sweep + 360 : sweep
    }

    /// How far `point` is from a line, a polyline or an arc; infinite for any other entity.
    ///
    /// An arc is its sweep and no more of its circle: a point outside the sweep is as far as
    /// the nearer end of the arc.
    static func distance(_ point: DXF.Point, to entity: DXF.Entity) -> Double {
        switch entity {
        case .line(let a, let b, _, _):
            return Entities.distance(point, toPolyline: [a, b])
        case .polyline(let vertices, _, _, _):
            return Entities.distance(point, toPolyline: vertices.map(\.point))
        case .arc(let center, let radius, let startDeg, let endDeg, _, _):
            let angle = atan2(point.y - center.y, point.x - center.x) * 180 / .pi
            if sweep(from: startDeg, to: angle) <= sweep(from: startDeg, to: endDeg) {
                return abs(Entities.distance(point, center) - radius)
            }
            let ends = [startDeg, endDeg].map { degrees -> DXF.Point in
                DXF.Point(
                    center.x + radius * cos(degrees * .pi / 180),
                    center.y + radius * sin(degrees * .pi / 180))
            }
            return ends.map { Entities.distance(point, $0) }.min() ?? .infinity
        default:
            return .infinity
        }
    }
}

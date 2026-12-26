import Foundation
import OCCTSwift
import Testing

@testable import OCCTSwiftIO

/// A circle a PDF draws as two strokes of chords on a coarse grid, each a half of it, read
/// through `DrawingLoader`.
///
/// Up to OCCTSwiftPDF 0.12.1 such a circle was two `ARC`s. Each half is found a chord short,
/// takes the long chord at its end back in, and the join of the two then asked the step ratio
/// of every chord and refused (OCCTSwiftPDF#88). From 0.13.0 the join asks that of the chords
/// the halves were asked it of, so the two strokes are one `CIRCLE`. The other conditions of
/// the join are as they were: halves that do not meet, and halves stroked in two colours, are
/// two arcs on both.
///
/// Each page is `PDFFixture`'s and carries no third party drawing. The strokes are the `upper`
/// and `lower` of OCCTSwiftPDF's own `HalfCircleJoinTests` (LGPL-2.1, as this package is), about
/// the centre they have there. Vertices are in steps of the grid a 600 dpi driver rounds to,
/// 0.12 points. A line is on the page too.
@Suite("Drawing loader: PDF circles of two half-circle strokes of chords")
struct DrawingLoaderPDFHalfCircleTests {
    typealias Entities = DrawingLoaderPDFEntityTests

    /// The first stroke, in grid steps from the centre of the circle: 29 chords from the right
    /// round the top to the left, starting and ending 1.5 steps under the centre, about a
    /// circle of 22.6 steps.
    static let upper: [(Double, Double)] = [
        (22.5, -1.5), (22.5, 3.5), (21.5, 4.5), (21.5, 6.5), (20.5, 7.5), (20.5, 9.5),
        (18.5, 11.5), (18.5, 12.5), (13.5, 17.5), (12.5, 17.5), (10.5, 19.5), (8.5, 19.5),
        (7.5, 20.5), (5.5, 20.5), (4.5, 21.5), (-4.5, 21.5), (-5.5, 20.5), (-7.5, 20.5),
        (-8.5, 19.5), (-10.5, 19.5), (-12.5, 17.5), (-13.5, 17.5), (-18.5, 12.5), (-18.5, 11.5),
        (-20.5, 9.5), (-20.5, 7.5), (-21.5, 6.5), (-21.5, 4.5), (-22.5, 3.5), (-22.5, -1.5),
    ]

    /// The second stroke: 29 chords from the left round the bottom to the right.
    ///
    /// It is the first turned about the centre but for its end chords. It starts where the
    /// first ends and ends where the first starts.
    static let lower: [(Double, Double)] =
        [(-22.5, -1.5)] + upper.dropFirst().dropLast().map { (-$0.0, -$0.1 - 2) } + [(22.5, -1.5)]

    /// `lower`, moved down by `steps` of the grid, so that its ends are that far from the ends
    /// of `upper`.
    static func lower(movedDown steps: Double) -> [(Double, Double)] {
        lower.map { ($0.0, $0.1 - steps) }
    }

    /// The radius of the circle the strokes were cut from, in grid steps.
    static let radius = 22.6

    /// The grid, in points, and the centre of the circle: a whole number of steps.
    static let step = 0.12
    static let center = (1600 * step, 1400 * step)

    /// A place given in grid steps from the centre, in points.
    static func point(_ steps: (Double, Double)) -> (Double, Double) {
        (center.0 + steps.0 * step, center.1 + steps.1 * step)
    }

    /// A vertex of a stroke, in millimetres of the drawing.
    static func drawn(_ vertex: (Double, Double)) -> DXF.Point {
        Entities.millimetres(point(vertex))
    }

    /// Each of `strokes` as a path of its own, written to two decimal places (a vertex is on
    /// half a step, 0.06 points), and a line elsewhere on the page.
    ///
    /// With `secondInRed` the second stroke is stroked in red and the rest in black.
    static func page(_ strokes: [[(Double, Double)]], secondInRed: Bool = false) -> PDFFixture {
        let paths = strokes.enumerated().map { position, vertices -> String in
            let path = vertices.enumerated().map { index, vertex -> String in
                let (x, y) = point(vertex)
                return String(format: "%.2f %.2f %@", x, y, index == 0 ? "m" : "l")
            }
            let stroke = path.joined(separator: " ") + " S"
            return secondInRed && position == 1 ? "q 1 0 0 RG \(stroke) Q" : stroke
        }
        return PDFFixture(pages: [
            "0.24 w\n" + paths.joined(separator: "\n") + "\n"
                + PDFFixture.line((100, 100), (400, 100))
        ])
    }

    /// The two strokes in either order, and with one or both drawn the other way round.
    static let orders: [[[(Double, Double)]]] = [
        [upper, lower], [lower, upper], [upper, lower.reversed()], [upper.reversed(), lower],
        [upper.reversed(), lower.reversed()],
    ]

    @Test("two strokes that each draw half a circle are one circle", arguments: 0..<orders.count)
    func circle(order: Int) throws {
        let strokes = Self.orders[order]
        #expect(strokes.map(\.count) == [30, 30])
        let drawing = try DrawingLoaderPDFTests.read(Self.page(strokes)).drawing
        // On 0.12.1 each stroke is an arc of its own.
        #expect(drawing.entities.map(\.typeName) == ["CIRCLE", "LINE"])
        #expect(drawing.identities.first?.locator.hasSuffix(":FITTED") == true)
        guard case .circle(let center, let radius, _, _) = drawing.entities.first else {
            Issue.record("the strokes are no one circle: \(drawing.entities.map(\.typeName))")
            return
        }
        // The radius is the circle's to within half a step, and the centre is on the axis the
        // strokes mirror in, a step under the middle of the two at most.
        let grid = Self.step * Entities.mm
        #expect(abs(radius - Self.radius * grid) < grid / 2)
        #expect(Entities.distance(center, Entities.millimetres(Self.center)) < 1.5 * grid)
        // Every vertex of both strokes is on the circle to within a step.
        for vertex in strokes.joined() {
            #expect(abs(Entities.distance(Self.drawn(vertex), center) - radius) < grid)
        }
    }

    @Test("the shapes path builds one closed circular edge of the two strokes")
    func edges() throws {
        let drawing = try DrawingLoaderPDFTests.read(Self.page([Self.upper, Self.lower])).drawing
        let result = DXFLoader.shapes(of: drawing)
        let shapes = try #require(result.shapes.first).subShapes(ofType: .edge)
        try #require(result.edgeSources.count == shapes.count)
        var edges: [Edge] = []
        for shape in shapes { edges.append(try #require(Edge(shape))) }
        // The circle and the line elsewhere: on 0.12.1 each half is an arc edge of its own,
        // and neither is closed.
        #expect(edges.map { "\($0.curveType)" } == ["circle", "line"])
        #expect(result.edgeSources.map(\.entityIndex) == [0, 1])
        #expect(!result.warnings.contains { $0.isShapesPathOnly })
        let circle = try #require(edges.first)
        try #require(circle.curveType == .circle)
        #expect(circle.isClosed3D)
        // A whole turn: its length is that of the circle, to half a step of radius.
        let grid = Self.step * Entities.mm
        #expect(abs(circle.length / (2 * .pi) - Self.radius * grid) < grid / 2)
    }

    @Test("two half circles that do not meet stay two arcs")
    func apart() throws {
        // The second stroke is moved down by ten steps (0.42 mm), so its ends are that far
        // from the ends of the first and the two are arcs of two circles. The join refuses
        // them as no neighbours, before it asks the step ratio, on 0.12.1 as on 0.13.0: this
        // guards the test of where the ends and the circles are, and not the question 0.13.0
        // changed.
        let lower = Self.lower(movedDown: 10)
        let drawing = try DrawingLoaderPDFTests.read(Self.page([Self.upper, lower])).drawing
        #expect(drawing.entities.map(\.typeName) == ["ARC", "ARC", "LINE"])
        let grid = Self.step * Entities.mm
        var centers: [DXF.Point] = []
        for (entity, stroke) in zip(drawing.entities, [Self.upper, lower]) {
            guard case .arc(let center, let radius, let startDeg, let endDeg, _, _) = entity
            else { continue }
            centers.append(center)
            // Each arc is its own stroke's: about half a turn of a circle of the radius, with
            // every vertex of the stroke within a step of it.
            #expect(abs(radius - Self.radius * grid) < grid)
            let sweep = DrawingLoaderPDFClosedChordCircleTests.sweep(from: startDeg, to: endDeg)
            #expect(sweep > 160 && sweep < 200, "an arc sweeps \(sweep) degrees")
            for vertex in stroke {
                #expect(abs(Entities.distance(Self.drawn(vertex), center) - radius) < grid)
            }
        }
        // The centres are as far apart as the strokes were moved, to within two steps.
        if centers.count == 2 {
            #expect(abs(Entities.distance(centers[0], centers[1]) - 10 * grid) < 2 * grid)
        }
        // And the shapes path makes an open arc edge of each.
        let result = DXFLoader.shapes(of: drawing)
        let shapes = try #require(result.shapes.first).subShapes(ofType: .edge)
        var arcs = 0
        for shape in shapes {
            let edge = try #require(Edge(shape))
            if edge.curveType == .circle {
                arcs += 1
                #expect(!edge.isClosed3D)
            }
        }
        #expect(arcs == 2 && shapes.count == 3)
    }

    @Test("two half circles that meet, stroked in two colours, stay two arcs")
    func twoColours() throws {
        // The strokes of the circle above, where they are, the second in red. The join is of
        // strokes of one style only (layer, colour and dash pattern), so these are never put
        // to it together, on 0.12.1 as on 0.13.0. Without the colour they are one circle from
        // 0.13.0 (`circle(order:)`), so the colour is all that keeps them apart here.
        let strokes = [Self.upper, Self.lower]
        let drawing = try DrawingLoaderPDFTests.read(Self.page(strokes, secondInRed: true))
            .drawing
        #expect(drawing.entities.map(\.typeName) == ["ARC", "ARC", "LINE"])
        let grid = Self.step * Entities.mm
        for (entity, stroke) in zip(drawing.entities, strokes) {
            guard case .arc(let center, let radius, let startDeg, let endDeg, _, _) = entity
            else { continue }
            #expect(abs(radius - Self.radius * grid) < grid)
            #expect(Entities.distance(center, Entities.millimetres(Self.center)) < 2 * grid)
            let sweep = DrawingLoaderPDFClosedChordCircleTests.sweep(from: startDeg, to: endDeg)
            #expect(sweep > 160 && sweep < 200, "an arc sweeps \(sweep) degrees")
            for vertex in stroke {
                #expect(abs(Entities.distance(Self.drawn(vertex), center) - radius) < grid)
            }
        }
    }
}

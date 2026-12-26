import Foundation
import OCCTSwift
import Testing

@testable import OCCTSwiftIO

/// A circle a PDF draws as one closed stroke of Bezier curves that the tolerances of the
/// fitting cut into arcs, read through `DrawingLoader`, and closed strokes of curves that
/// OCCTSwiftPDF's rule refuses.
///
/// Up to OCCTSwiftPDF 0.16.0 the tolerances cut such a stroke: a small circle where the
/// writer's rounding put it further from its circle than they allow, and a circle of any
/// size where the stroke starts on a curve too short to be an arc (OCCTSwiftPDF#98). The
/// symbol here, four grid steps in radius, was two arcs and a spline, the curve of one step
/// between them (upstream's "two `ARC`s" counts the arcs); the circle of 65 steps, which
/// starts on such a curve, was one arc of 359 degrees and that curve as a spline. From
/// 0.17.0 a subpath of curves only that ends on its start point, of which the tolerances
/// took arcs that are not a whole circle, is asked whole, and is one `CIRCLE` where it
/// passes upstream's test: within the tolerance, or 3.5 times the noise of the file's
/// coordinates where that is more, of one circle, once round it, and (where the noise is
/// the wider) no second to sixth harmonic in its distance from the circle. The rule is
/// OCCTSwiftPDF's `PDF.ArcFitting.closedCurveCircles`, on by default, and `DrawingLoader`
/// takes the default.
///
/// What no test here holds, because it is upstream's to change: a closed shape of curves
/// near a circle (a rounded square, a rounded hexagon or an obround, most of all under 3
/// grid steps of half-width, 6 across, on a coarse grid) can be read as a `CIRCLE`
/// (OCCTSwiftPDF#125), on a file of finer numbers the tolerance alone decides, the test of
/// harmonics leaves some true circles of six curves or more as the arcs they were, and the
/// radius read is that of the stroke as the writer rounded it, which need not be the
/// drawing's (OCCTSwiftPDF#118). The documents state them.
///
/// The shapes refused here are not all far from a circle: they are ones upstream's own tests
/// assert are refused, with these margins there. The square is 0.543 of a grid step from
/// its best circle, nearer than the symbol is to its own (0.64), and inside the bound of
/// the noise (1.01 steps): its harmonics refuse it, 99.6 where the limit is 23.21. The
/// obround of ten steps by thirteen is 0.79 of a step from its circle, inside that bound
/// too, and its harmonics are over five times the limit. The obround of eight by thirteen
/// is outside the bound of the noise. A stroke that is not closed is not asked.
///
/// Each page is `PDFFixture`'s and carries no third party drawing. The strokes follow
/// OCCTSwiftPDF's own tests (LGPL-2.1, as this package is): `fromCorner`, `fromLeft`,
/// `fromHook`, `roundedSquare` and `obround` are those of its `ClosedCurveCircleTests`, with
/// each `y` operator there written as the `c` it stands for. Points are in steps of a grid
/// of 0.06 points (0.021 mm), from the start of the stroke. A line is on the page too.
@Suite("Drawing loader: PDF circles of one closed stroke of curves")
struct DrawingLoaderPDFClosedCurveCircleTests {
    typealias Entities = DrawingLoaderPDFEntityTests

    /// A stroke as its curves after the `m`, each the three points a `c` names, in grid steps
    /// from the start.
    struct Stroke: Sendable, CustomTestStringConvertible {
        var name: String
        var curves: [[(Int, Int)]]

        var testDescription: String { name }

        /// Half the width of the stroke's extent, in grid steps: the radius of a circle.
        var radius: Double { Double(extent.x.count - 1) / 2 }

        /// The least and the greatest step the stroke's ends reach, each way.
        var extent: (x: ClosedRange<Int>, y: ClosedRange<Int>) {
            let ends = [(0, 0)] + curves.compactMap(\.last)
            let (xs, ys) = (ends.map(\.0), ends.map(\.1))
            return ((xs.min() ?? 0)...(xs.max() ?? 0), (ys.min() ?? 0)...(ys.max() ?? 0))
        }
    }

    /// A circle of four grid steps in radius in six curves, from the corner by its right side
    /// round the top: its ends reach from -7 to 1 across and from -3 to 5 up.
    static let fromCorner = Stroke(
        name: "six curves from the corner by the right side",
        curves: [
            [(1, 0), (1, 0), (1, 1)], [(1, 3), (-1, 5), (-3, 5)], [(-6, 5), (-7, 3), (-7, 1)],
            [(-7, 0), (-7, 0), (-7, 0)], [(-7, -2), (-6, -3), (-3, -3)],
            [(-1, -3), (0, -2), (0, 0)],
        ])

    /// The same six curves from the left side round the bottom.
    static let fromLeft = Stroke(
        name: "six curves from the left side",
        curves: [
            [(0, -2), (1, -3), (4, -3)], [(6, -3), (7, -2), (7, 0)], [(8, 0), (8, 0), (8, 1)],
            [(8, 3), (6, 5), (4, 5)], [(1, 5), (0, 3), (0, 1)], [(0, 0), (0, 0), (0, 0)],
        ])

    /// A circle of 65 grid steps in radius (1.38 mm) as two halves with a curve of a step or
    /// two between them, from the first of those curves: its ends reach from -130 to 0 across
    /// and from -64 to 66 up.
    static let fromHook = Stroke(
        name: "six curves of 65 steps from the curve between the halves",
        curves: [
            [(0, -1), (0, -1), (0, 1)], [(0, 36), (-30, 66), (-65, 66)],
            [(-101, 66), (-130, 36), (-130, 1)], [(-130, -1), (-130, -1), (-130, 0)],
            [(-130, -36), (-101, -64), (-65, -64)], [(-30, -64), (-1, -36), (0, 0)],
        ])

    static let circles = [fromCorner, fromLeft, fromHook]

    /// A square of ten steps with corners of three, its sides curves that are straight.
    static let roundedSquare = Stroke(
        name: "a square of ten steps with corners of three",
        curves: [
            [(1, 0), (3, 0), (4, 0)], [(6, 0), (7, 1), (7, 3)], [(7, 4), (7, 6), (7, 7)],
            [(7, 9), (6, 10), (4, 10)], [(3, 10), (1, 10), (0, 10)],
            [(-2, 10), (-3, 9), (-3, 7)], [(-3, 6), (-3, 4), (-3, 3)],
            [(-3, 1), (-2, 0), (0, 0)],
        ])

    /// Two half circles of `radius` steps, `apart` steps apart, joined by two straight curves.
    static func obround(radius r: Int, handle k: Int, apart s: Int) -> Stroke {
        Stroke(
            name: "an obround of \(2 * r) steps by \(2 * r + s)",
            curves: [
                [(k, 0), (r, r - k), (r, r)], [(r, r + k), (k, 2 * r), (0, 2 * r)],
                [(-s, 2 * r), (-s, 2 * r), (-s, 2 * r)],
                [(-s - k, 2 * r), (-s - r, r + k), (-s - r, r)],
                [(-s - r, r - k), (-s - k, 0), (-s, 0)], [(0, 0), (0, 0), (0, 0)],
            ])
    }

    /// Closed strokes of curves that are no circle: the square, and obrounds of eight steps
    /// by thirteen and of ten by thirteen.
    static let shapes = [
        roundedSquare, obround(radius: 4, handle: 2, apart: 5),
        obround(radius: 5, handle: 3, apart: 3),
    ]

    /// The grid, in points, and where a stroke starts: a place on the grid.
    static let step = 0.06
    static let start = (296.7, 371.16)

    /// A place given in grid steps from the start of a stroke, in points.
    static func point(_ steps: (Double, Double)) -> (Double, Double) {
        (start.0 + steps.0 * step, start.1 + steps.1 * step)
    }

    /// The operators of `stroke`, written to two decimal places as the writer of such a
    /// drawing writes them.
    static func operators(_ stroke: Stroke) -> String {
        func place(_ steps: (Int, Int)) -> String {
            let (x, y) = point((Double(steps.0), Double(steps.1)))
            return String(format: "%.2f %.2f", x, y)
        }
        let curves = stroke.curves.map { $0.map(place).joined(separator: " ") + " c" }
        return ([place((0, 0)) + " m"] + curves).joined(separator: " ") + " S"
    }

    /// The stroke at the width such a drawing draws it, and a line elsewhere on the page,
    /// whose ends are on the grid too.
    static func page(_ stroke: Stroke) -> PDFFixture {
        PDFFixture(pages: [
            "0.36 w " + operators(stroke) + "\n" + PDFFixture.line((96.0, 96.0), (396.0, 96.0))
        ])
    }

    /// The words of the stroke's own path in the content of `page`: up to its first `S`.
    static func words(_ page: PDFFixture) -> [Substring] {
        let all = (page.pages.first ?? "").split(whereSeparator: \.isWhitespace)
        return Array(all.prefix { $0 != "S" })
    }

    /// Whether the content of `page` is one `m`, then `curves` `c` operators and no other,
    /// the last of which ends on the point the `m` names.
    static func isClosedCurves(_ page: PDFFixture, curves: Int) -> Bool {
        let words = words(page)
        // `0.36 w`, `x y m`, and six numbers and a `c` for each curve.
        guard words.count == 5 + 7 * curves, words[1] == "w", words[4] == "m" else { return false }
        let operators = words.filter { $0.allSatisfy(\.isLetter) }
        guard operators == ["w", "m"] + Array(repeating: "c", count: curves) else { return false }
        return Array(words[2...3]) == Array(words[(words.count - 3)...(words.count - 2)])
    }

    /// The page as OCCTSwiftPDF reads it, with no call of `DrawingLoader`.
    static func pdfPage(_ stroke: Stroke) throws -> PDF.Page {
        try #require(try PDF.read(data: page(stroke).data(), maximumPages: 1).pages.first)
    }

    @Test("each stroke is curves alone, and ends on its start point")
    func strokes() throws {
        #expect(Self.circles.map(\.curves.count) == [6, 6, 6])
        #expect(Self.shapes.map(\.curves.count) == [8, 6, 6])
        for stroke in Self.circles + Self.shapes {
            #expect(stroke.curves.allSatisfy { $0.count == 3 })
            #expect(Self.isClosedCurves(Self.page(stroke), curves: stroke.curves.count))
            // What the page holds before any recovery: a spline for each curve, and the line.
            let plain = try Self.pdfPage(stroke).drawing().entities.map(\.typeName)
            #expect(
                plain == Array(repeating: "SPLINE", count: stroke.curves.count) + ["LINE"],
                "\(stroke.name) reads as \(plain)")
        }
        // A stroke one curve short is not closed, and the check says so.
        var open = Self.fromCorner
        open.curves.removeLast()
        #expect(!Self.isClosedCurves(Self.page(open), curves: 5))
        // Each circle reaches as far across as up: eight steps, eight, and 130.
        #expect(Self.circles.map(\.radius) == [4, 4, 65])
        for stroke in Self.circles {
            #expect(stroke.extent.x.count == stroke.extent.y.count)
        }
    }

    /// The centre of the stroke's extent, in millimetres of the drawing.
    static func middle(of stroke: Stroke) -> DXF.Point {
        let extent = stroke.extent
        return Entities.millimetres(
            point(
                (
                    Double(extent.x.lowerBound + extent.x.upperBound) / 2,
                    Double(extent.y.lowerBound + extent.y.upperBound) / 2
                )))
    }

    @Test(
        "a closed stroke of six curves that was cut into arcs is one circle",
        arguments: circles)
    func circle(stroke: Stroke) throws {
        let page = Self.page(stroke)
        try #require(Self.isClosedCurves(page, curves: 6))
        let drawing = try DrawingLoaderPDFTests.read(page).drawing
        // On 0.15.0 the symbol is two arcs and a spline, and the circle of 65 steps one arc
        // and a spline.
        #expect(drawing.entities.map(\.typeName) == ["CIRCLE", "LINE"])
        #expect(drawing.identities.first?.locator.hasSuffix(":FITTED") == true)
        guard case .circle(let center, let radius, _, _) = drawing.entities.first else {
            Issue.record("the curves are no one circle: \(drawing.entities.map(\.typeName))")
            return
        }
        // The stroke is as far across as up: a circle of half that about its middle, each to
        // within half a step, which is what the writer rounded a point by.
        let grid = Self.step * Entities.mm
        #expect(Entities.distance(center, Self.middle(of: stroke)) < grid / 2)
        #expect(abs(radius - stroke.radius * grid) < grid / 2)
        // Every end of a curve is by the circle. The bound is two steps, which any circle
        // within the two bounds above keeps: the symbol's corner end is 0.84 of a step
        // inside a circle of four steps about the middle, and half a step of centre and half
        // a step of radius can add one more. A bound of one step would refuse a radius
        // nearer the drawing's than the stroke's (OCCTSwiftPDF#118).
        for curve in stroke.curves {
            let end = try #require(curve.last)
            let drawn = Entities.millimetres(Self.point((Double(end.0), Double(end.1))))
            #expect(abs(Entities.distance(drawn, center) - radius) < 2 * grid)
        }
    }

    @Test("the shapes path builds one closed circular edge of such a stroke", arguments: circles)
    func edges(stroke: Stroke) throws {
        let drawing = try DrawingLoaderPDFTests.read(Self.page(stroke)).drawing
        let result = DXFLoader.shapes(of: drawing)
        let shapes = try #require(result.shapes.first).subShapes(ofType: .edge)
        try #require(result.edgeSources.count == shapes.count)
        var edges: [Edge] = []
        for shape in shapes { edges.append(try #require(Edge(shape))) }
        // The circle and the line elsewhere: on 0.15.0 each arc is an edge of its own, none
        // of them closed, and the spline another (three edges of the symbol, two of the
        // circle of 65 steps).
        #expect(edges.map { "\($0.curveType)" } == ["circle", "line"])
        #expect(result.edgeSources.map(\.entityIndex) == [0, 1])
        #expect(!result.warnings.contains { $0.isShapesPathOnly })
        let circle = try #require(edges.first)
        try #require(circle.curveType == .circle)
        #expect(circle.isClosed3D)
        let grid = Self.step * Entities.mm
        // A whole turn: its length is that of the stroke's circle, to half a step of radius.
        #expect(abs(circle.length / (2 * .pi) - stroke.radius * grid) < grid / 2)
        let first = try #require(circle.parameterBounds).first
        let center = try #require(circle.centerOfCurvature(at: first))
        #expect(
            Entities.distance(DXF.Point(center.x, center.y), Self.middle(of: stroke)) < grid / 2)
    }

    /// The read a caller that does not want the rule gets from OCCTSwiftPDF itself, which is
    /// what the documents point to: `DrawingLoader` has no option for it.
    @Test("with OCCTSwiftPDF's option off the same page is arcs and no circle", arguments: circles)
    func optionOff(stroke: Stroke) throws {
        let page = try Self.pdfPage(stroke)
        let off = page.fittedDrawing(PDF.ArcFitting(closedCurveCircles: false)).drawing
        let types = off.entities.map(\.typeName)
        #expect(!types.contains("CIRCLE"), "read as \(types)")
        // An arc at least, by the rule's own terms: it asks only a stroke of which the
        // tolerances took arcs, and upstream states that with the option off the read is
        // that of 0.16.0, which is those arcs.
        #expect(types.filter { $0 == "ARC" }.count >= 1)
        #expect(types.last == "LINE")
        #expect(types.dropLast().allSatisfy { ["ARC", "SPLINE"].contains($0) })
        // And with the default it is the circle `DrawingLoader` gives.
        #expect(page.fittedDrawing().drawing.entities.map(\.typeName) == ["CIRCLE", "LINE"])
    }

    /// Expects `stroke` to be read as arcs and splines with no circle among them, and the
    /// shapes path to build no closed circular edge of it.
    ///
    /// How the read splits the stroke is not asked: it is upstream's, and not what the
    /// documents claim.
    static func expectNoCircle(of stroke: Stroke) throws {
        let drawing = try DrawingLoaderPDFTests.read(page(stroke)).drawing
        let types = drawing.entities.map(\.typeName)
        try #require(types.count >= 2 && types.last == "LINE")
        #expect(!types.contains("CIRCLE"), "read as \(types)")
        #expect(types.dropLast().allSatisfy { ["ARC", "SPLINE", "LINE"].contains($0) })
        let result = DXFLoader.shapes(of: drawing)
        let shapes = try #require(result.shapes.first).subShapes(ofType: .edge)
        #expect(shapes.count >= 2)
        for shape in shapes {
            let edge = try #require(Edge(shape))
            if edge.curveType == .circle { #expect(!edge.isClosed3D) }
        }
    }

    /// Negatives that pass on 0.15.0 too, which asked no closed stroke of curves whole.
    ///
    /// They are shapes upstream's own tests assert are refused, and two of the three are
    /// near a circle: the harmonics refuse the square (half a step from its circle) and the
    /// obround of ten steps by thirteen (0.79 of a step), and the bound of the noise the
    /// obround of eight by thirteen. They are here so that a rule without those two
    /// questions shows.
    @Test(
        "a rounded square and an obround drawn in closed curves are no circle (so on 0.15.0 too)",
        arguments: shapes)
    func shape(stroke: Stroke) throws {
        try #require(Self.isClosedCurves(Self.page(stroke), curves: stroke.curves.count))
        try Self.expectNoCircle(of: stroke)
    }

    @Test("the circle's stroke stopped a curve short of its start is no circle (so on 0.15.0 too)")
    func stopsShort() throws {
        var open = Self.fromCorner
        open.name = "five of the six curves"
        open.curves.removeLast()
        try #require(!Self.isClosedCurves(Self.page(open), curves: 5))
        try Self.expectNoCircle(of: open)
    }
}

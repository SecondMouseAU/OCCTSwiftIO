import Foundation
import OCCTSwift
import Testing

@testable import OCCTSwiftIO

/// A whole circle a printer driver starts half a device unit from where its last curve ends,
/// read through `DrawingLoader`, and a whole turn of chords longer than a driver cuts.
///
/// A driver that lays a page out in whole device units writes the `m` of a stroke as a whole
/// number of them, and draws a circle as four Bezier curves that end on a half unit, so the
/// stroke ends half a unit from its start: 0.042 mm at 300 to the inch, 0.021 mm at 600. Up
/// to OCCTSwiftPDF 0.18.1 that was an `ARC` just short of the turn, and on the shapes path an
/// open edge with that gap. From 0.19.0 it is one `CIRCLE` and one closed circular edge where
/// the page shows a device grid (the start of every stroked subpath and the end of every `l`
/// a whole number of one step, at least 32 such positions), the arc is the whole of its
/// subpath of curves, its ends are within 0.51 of a step of each other, and the sweep it
/// lacks is no more than 1.1 times what that gap subtends, nor than 20 degrees
/// (OCCTSwiftPDF#138). The rule is OCCTSwiftPDF's `PDF.ArcFitting.gridGapCircles`, on by
/// default, and `DrawingLoader` takes the default.
///
/// From OCCTSwiftPDF 0.18.0 a whole turn of chords on a coarse grid whose chord, on its
/// fitted circle, is over 3 grid steps is a polygon and stays its chords, where it was a
/// `CIRCLE` (OCCTSwiftPDF#108). A driver cuts a circle of any size into chords of about two
/// steps: `DrawingLoaderPDFClosedChordCircleTests` holds those, thirty chords of 1.97 steps,
/// which are one circle and one closed circular edge before and after.
///
/// What no test here holds, because it is upstream's to change: a real ring open by half a
/// grid step or less is read as a circle, one stray position off the grid turns the rule off
/// for the page, a true circle cut into chords of over 3 grid steps is a polyline, and a
/// polygon in sides of 3 steps or under is a circle. The documents state them. A page that
/// shows no grid is asked only to read as OCCTSwiftPDF reads it with the rule off.
///
/// Each page is `PDFFixture`'s and carries no third party drawing. The two strokes, the
/// lines that show the page's grid and the rings follow OCCTSwiftPDF's own
/// `GridGapCircleTests` (LGPL-2.1, as this package is).
@Suite("Drawing loader: PDF circles a driver starts half a device unit along")
struct DrawingLoaderPDFGridGapCircleTests {
    typealias Entities = DrawingLoaderPDFEntityTests
    typealias Chords = DrawingLoaderPDFClosedChordCircleTests

    /// A stroke of one `m` and four `c`, as the driver wrote it, and the device unit of its
    /// page in points.
    struct Stroke: Sendable, CustomTestStringConvertible {
        var name: String
        var operators: String
        var unit: Double

        var testDescription: String { name }

        /// The numbers of the stroke, in the order written.
        var numbers: [Double] {
            operators.split(whereSeparator: \.isWhitespace).compactMap { Double($0) }
        }

        /// Where the stroke starts, in points: the two numbers of its `m`.
        var start: (Double, Double) { (numbers[0], numbers[1]) }

        /// Where each curve ends, in points: the last two of the six numbers of each `c`.
        var ends: [(Double, Double)] {
            let curves: [Double] = Array(numbers.dropFirst(2))
            return stride(from: 4, to: curves.count, by: 6).map { (curves[$0], curves[$0 + 1]) }
        }

        /// The box of the ends of the curves, in points: a circle of four quarter turns
        /// reaches each side of it.
        var box: (x: ClosedRange<Double>, y: ClosedRange<Double>) {
            let (xs, ys) = (ends.map(\.0), ends.map(\.1))
            return ((xs.min() ?? 0)...(xs.max() ?? 0), (ys.min() ?? 0)...(ys.max() ?? 0))
        }

        /// The middle of the box, in millimetres of the drawing.
        var middle: DXF.Point {
            Entities.millimetres(
                (
                    (box.x.lowerBound + box.x.upperBound) / 2,
                    (box.y.lowerBound + box.y.upperBound) / 2
                ))
        }

        /// Half the width of the box, in millimetres.
        var radius: Double { (box.x.upperBound - box.x.lowerBound) / 2 * Entities.mm }
    }

    /// A circle in a box of 13 units of 0.24 point (300 to the inch): it starts at 432.24 and
    /// its last curve ends at 432.12, half a unit below.
    static let coarse = Stroke(
        name: "a box of 13 units at 300 to the inch",
        operators: """
            315.84 432.24 m
            315.84 432.9811 315.1411 433.68 314.28 433.68 c
            313.4189 433.68 312.72 432.9811 312.72 432.12 c
            312.72 431.2589 313.4189 430.56 314.28 430.56 c
            315.1411 430.56 315.84 431.2589 315.84 432.12 c
            S
            """, unit: 0.24)

    /// A circle in a box of 9 units of 0.12 point (600 to the inch): it starts at 235.68 and
    /// its last curve ends at 235.62, half a unit below.
    static let fine = Stroke(
        name: "a box of 9 units at 600 to the inch",
        operators: """
            179.52 235.68 m
            179.52 235.9181 179.2781 236.16 178.98 236.16 c
            178.6819 236.16 178.44 235.9181 178.44 235.62 c
            178.44 235.3219 178.6819 235.08 178.98 235.08 c
            179.2781 235.08 179.52 235.3219 179.52 235.62 c
            S
            """, unit: 0.12)

    static let circles = [coarse, fine]

    /// How many lines a page has beside its stroke, unless said: 40 pen positions, and the
    /// start of the stroke one more, where the rule asks for 32.
    static let lineCount = 20

    /// Strokes of one line each, on whole multiples of `unit` points, as the rest of such a
    /// sheet is: what shows the page's grid. `offset` moves each off it by its own multiple.
    static func lines(unit: Double, offset: Double = 0, count: Int = lineCount) -> String {
        (0..<count).map { index -> String in
            let x: Double = Double(170 + index * 7) * unit + offset * Double(index + 1)
            let y: Double = Double(250 + index * 3) * unit + offset * Double(index + 2)
            return String(
                format: "%.3f %.3f m %.3f %.3f l S", x, y, x + 25 * unit, y + 11 * unit)
        }.joined(separator: "\n")
    }

    /// The lines, then the stroke, at the width and with the caps such a driver writes.
    static func page(
        _ operators: String, unit: Double, offset: Double = 0, count: Int = lineCount
    ) -> PDFFixture {
        PDFFixture(pages: [
            "0.24 w 1 J 1 j\n" + lines(unit: unit, offset: offset, count: count) + "\n"
                + operators
        ])
    }

    /// The kinds a page of `count` lines and one more entity reads as.
    static func kinds(_ last: String, count: Int = lineCount) -> [String] {
        Array(repeating: "LINE", count: count) + [last]
    }

    /// Whether `value` is a whole number of `unit`, to a millionth of a point.
    static func isWhole(_ value: Double, of unit: Double) -> Bool {
        abs(value / unit - (value / unit).rounded()) * unit < 1e-6
    }

    @Test("each stroke is four curves from a grid point that end half a unit from it")
    func strokes() throws {
        for stroke in Self.circles {
            let words = stroke.operators.split(whereSeparator: \.isWhitespace)
            #expect(words.filter { Double($0) == nil } == ["m", "c", "c", "c", "c", "S"])
            try #require(stroke.numbers.count == 26 && stroke.ends.count == 4)
            // The start is on the grid, and the last curve ends half a unit below it.
            #expect(Self.isWhole(stroke.start.0, of: stroke.unit))
            #expect(Self.isWhole(stroke.start.1, of: stroke.unit))
            let end = stroke.ends[3]
            #expect(abs(end.0 - stroke.start.0) < 1e-9)
            #expect(abs(stroke.start.1 - end.1 - stroke.unit / 2) < 1e-9)
            // As far across as up: a circle of half that about the middle of the box.
            let box = stroke.box
            #expect(
                abs(
                    (box.x.upperBound - box.x.lowerBound) - (box.y.upperBound - box.y.lowerBound))
                    < 1e-9)
            // What the page holds before any recovery: the lines, and a spline for each curve.
            let page = try #require(
                try PDF.read(
                    data: Self.page(stroke.operators, unit: stroke.unit).data(), maximumPages: 1
                ).pages.first)
            let plain = page.drawing().entities.map(\.typeName)
            #expect(
                plain
                    == Array(repeating: "LINE", count: Self.lineCount)
                    + Array(repeating: "SPLINE", count: 4))
        }
        #expect(abs(Self.coarse.radius - 6.5 * 0.24 * Entities.mm) < 1e-9)
        #expect(abs(Self.fine.radius - 4.5 * 0.12 * Entities.mm) < 1e-9)
    }

    /// How far the centre and the radius read may be from the middle and the half width of
    /// the stroke's box, in millimetres: a twentieth of the half unit the stroke is open by
    /// at 300 to the inch, and a tenth of it at 600.
    static let within = 0.002

    @Test("the driver's circle on a page that shows its grid is one circle", arguments: circles)
    func circle(stroke: Stroke) throws {
        let drawing = try DrawingLoaderPDFTests.read(
            Self.page(stroke.operators, unit: stroke.unit)
        ).drawing
        // On 0.17.0 the stroke is an arc that lacks the half unit.
        #expect(drawing.entities.map(\.typeName) == Self.kinds("CIRCLE"))
        #expect(drawing.identities.last?.locator.hasSuffix(":FITTED") == true)
        guard case .circle(let center, let radius, _, _) = drawing.entities.last else {
            Issue.record("the stroke is no circle: \(drawing.entities.last.map(\.typeName) ?? "")")
            return
        }
        #expect(Entities.distance(center, stroke.middle) < Self.within)
        #expect(abs(radius - stroke.radius) < Self.within)
        // Every end of a curve is by the circle, the last one too, which is where the
        // stroke stops half a unit short of its start: to twice the bound, since the centre
        // and the radius may each be out by it (the fit takes in the start of the stroke,
        // which is off the circle of the box).
        for end in stroke.ends {
            let drawn = Entities.millimetres(end)
            #expect(abs(Entities.distance(drawn, center) - radius) < 2 * Self.within)
        }
    }

    /// The edges the shapes path builds of `drawing`, in the order of their entities.
    static func edges(of drawing: DXF.Drawing) throws -> (edges: [Edge], sources: [Int]) {
        let result = DXFLoader.shapes(of: drawing)
        let shapes = try #require(result.shapes.first).subShapes(ofType: .edge)
        try #require(result.edgeSources.count == shapes.count)
        var edges: [Edge] = []
        for shape in shapes { edges.append(try #require(Edge(shape))) }
        #expect(!result.warnings.contains { $0.isShapesPathOnly })
        return (edges, result.edgeSources.map(\.entityIndex))
    }

    @Test("the shapes path builds one closed circular edge of such a stroke", arguments: circles)
    func edges(stroke: Stroke) throws {
        let drawing = try DrawingLoaderPDFTests.read(
            Self.page(stroke.operators, unit: stroke.unit)
        ).drawing
        let (edges, sources) = try Self.edges(of: drawing)
        // An edge for each line and one for the stroke, and no other: on 0.17.0 the one of
        // the stroke is an arc whose ends are the half unit apart.
        #expect(
            edges.map { "\($0.curveType)" }
                == Array(repeating: "line", count: Self.lineCount) + ["circle"])
        #expect(sources == Array(0...Self.lineCount))
        let circle = try #require(edges.last)
        try #require(circle.curveType == .circle)
        #expect(circle.isClosed3D)
        // A whole turn: its length is that of the circle in the stroke's box.
        #expect(abs(circle.length / (2 * .pi) - stroke.radius) < Self.within)
        let first = try #require(circle.parameterBounds).first
        let center = try #require(circle.centerOfCurvature(at: first))
        #expect(Entities.distance(DXF.Point(center.x, center.y), stroke.middle) < Self.within)
    }

    /// Where a ring starts, in points: a point of the grid of 0.24 point.
    static let ringStart = (314.4, 432.24)

    /// How far to the left of its start the centre of a ring is, in units of 0.24 point.
    static let ringAcross = 10.0

    /// An arc of four curves from ``ringStart`` round a centre ``ringAcross`` units to its
    /// left and half of `gap` units below it, to the point `gap` units below the start: a
    /// ring open by that many units, written to four decimals.
    static func ring(gap: Double) -> String {
        let unit: Double = coarse.unit
        let centre: (Double, Double) = (
            ringStart.0 - ringAcross * unit, ringStart.1 - gap / 2 * unit
        )
        let radius: Double = hypot(ringAcross, gap / 2) * unit
        let first: Double = atan2(gap / 2, ringAcross)
        let step: Double = (2 * Double.pi - 2 * first) / 4
        let handle: Double = 4.0 / 3.0 * tan(step / 4) * radius
        func on(_ angle: Double) -> (Double, Double) {
            (centre.0 + radius * cos(angle), centre.1 + radius * sin(angle))
        }
        func text(_ point: (Double, Double)) -> String {
            String(format: "%.4f %.4f", point.0, point.1)
        }
        var out = String(format: "%.2f %.2f m", ringStart.0, ringStart.1)
        for piece in 0..<4 {
            let from: Double = first + Double(piece) * step
            let to: Double = from + step
            let (a, b) = (on(from), on(to))
            let one: (Double, Double) = (a.0 - handle * sin(from), a.1 + handle * cos(from))
            let two: (Double, Double) = (b.0 + handle * sin(to), b.1 - handle * cos(to))
            out += "\n\(text(one)) \(text(two)) \(text(b)) c"
        }
        return out + "\nS"
    }

    /// A ring that is open by a device unit or more is a ring: the drawing has an arc there.
    @Test(
        "a ring open by one whole unit, and by two, is an arc and an open edge (so on 0.17.0 too)",
        arguments: [1.0, 2.0])
    func ring(gap: Double) throws {
        let unit = Self.coarse.unit
        let drawing = try DrawingLoaderPDFTests.read(Self.page(Self.ring(gap: gap), unit: unit))
            .drawing
        #expect(drawing.entities.map(\.typeName) == Self.kinds("ARC"))
        guard case .arc(_, let radius, let startDeg, let endDeg, _, _) = drawing.entities.last
        else {
            Issue.record("the ring is no arc: \(drawing.entities.last.map(\.typeName) ?? "")")
            return
        }
        // The arc lacks what the opening subtends at the centre of the ring.
        let lacking: Double = 2 * atan2(gap / 2, Self.ringAcross) * 180 / .pi
        #expect(abs(Chords.sweep(from: startDeg, to: endDeg) - (360 - lacking)) < 0.5)
        #expect(abs(radius - hypot(Self.ringAcross, gap / 2) * unit * Entities.mm) < Self.within)
        let (edges, _) = try Self.edges(of: drawing)
        #expect(
            edges.map { "\($0.curveType)" }
                == Array(repeating: "line", count: Self.lineCount) + ["circle"])
        let arc = try #require(edges.last)
        #expect(!arc.isClosed3D)
        // Its ends are as far apart as the ring is open.
        let ends = arc.endpoints
        let apart: Double = hypot(ends.start.x - ends.end.x, ends.start.y - ends.end.y)
        #expect(abs(apart - gap * unit * Entities.mm) < Self.within)
    }

    /// The vertices of a regular polygon whose sides are `side` steps of the grid of 0.24
    /// point, each rounded to the grid, about a centre on no grid point and no half step;
    /// the last is the first. ``Chords`` writes the page.
    static func polygon(sides: Int, side: Double) -> [(Int, Int)] {
        let radius: Double = side / (2 * sin(Double.pi / Double(sides)))
        let center: (Double, Double) = (0.31, 0.72)
        return (0...sides).map { index -> (Int, Int) in
            let angle: Double = Double(index % sides) * 2 * Double.pi / Double(sides) + 0.1
            return (
                Int((center.0 + radius * cos(angle)).rounded()),
                Int((center.1 + radius * sin(angle)).rounded())
            )
        }
    }

    @Test("a closed stroke of twenty chords of five grid steps is a polygon: straight edges")
    func polygon() throws {
        let vertices = Self.polygon(sides: 20, side: 5)
        try #require(vertices.count == 21 && vertices.first.map { $0 == vertices[20] } == true)
        // Each side is over the three steps upstream allows a driver's chord, after rounding.
        for (a, b) in zip(vertices, vertices.dropFirst()) {
            let length: Double = hypot(Double(b.0 - a.0), Double(b.1 - a.1))
            #expect(length > 4 && length < 6)
        }
        let drawing = try DrawingLoaderPDFTests.read(Chords.page(vertices)).drawing
        // On 0.17.0 the stroke is one circle through its corners.
        let types = drawing.entities.map(\.typeName)
        #expect(types == ["POLYLINE", "LINE"])
        guard case .polyline(let read, _, _, _) = drawing.entities.first else {
            Issue.record("the polygon is no polyline: \(types)")
            return
        }
        // Every corner is a vertex of it, where the page has it.
        for vertex in vertices {
            let drawn = Chords.drawn(vertex)
            let nearest = read.map { Entities.distance($0.point, drawn) }.min() ?? .infinity
            #expect(nearest < Entities.position)
        }
        // Twenty straight edges of the polygon and the line elsewhere, and no circular one.
        let (edges, sources) = try Self.edges(of: drawing)
        #expect(edges.count == 21)
        #expect(edges.allSatisfy { $0.curveType == .line })
        #expect(sources == Array(repeating: 0, count: 20) + [1])
    }

    // The tests below name `gridGapCircles`, which OCCTSwiftPDF has from 0.19.0.

    /// What OCCTSwiftPDF reads of `page` with the rule off and the options `DrawingLoader`
    /// sets: the read a caller that does not want the rule asks OCCTSwiftPDF for.
    static func ruleOff(_ page: PDFFixture) throws -> DXF.Drawing {
        let read = try #require(try PDF.read(data: page.data(), maximumPages: 1).pages.first)
        return read.fittedDrawing(PDF.ArcFitting(dashedLines: .marked, gridGapCircles: false))
            .drawing
    }

    /// Pages that show no grid: each line its own few hundredths of a point off any step,
    /// and fifteen lines only, whose 30 positions and the start of the stroke are one short
    /// of the 32 the rule asks for.
    static let gridless: [(name: String, offset: Double, count: Int)] = [
        ("lines off any grid", 0.0173, lineCount), ("fifteen lines", 0, 15),
    ]

    @Test(
        "on a page that shows no grid the stroke reads as OCCTSwiftPDF reads it with the rule off",
        arguments: 0..<gridless.count)
    func noGrid(index: Int) throws {
        let (_, offset, count) = Self.gridless[index]
        let page = Self.page(
            Self.coarse.operators, unit: Self.coarse.unit, offset: offset, count: count)
        let drawing = try DrawingLoaderPDFTests.read(page).drawing
        let off = try Self.ruleOff(page)
        // The lines and what the stroke is read as, which is upstream's to say.
        try #require(drawing.entities.count > count)
        #expect(
            drawing.entities.prefix(count).map(\.typeName)
                == Array(repeating: "LINE", count: count))
        #expect(String(describing: drawing.entities) == String(describing: off.entities))
        #expect(drawing.identities == off.identities)
        #expect(drawing.entityLineTypes == off.entityLineTypes)
    }

    @Test("on a page that shows its grid the read is not the one with the rule off")
    func gridded() throws {
        // The same comparison where the rule acts, so that the one above can fail.
        for stroke in Self.circles {
            let page = Self.page(stroke.operators, unit: stroke.unit)
            let drawing = try DrawingLoaderPDFTests.read(page).drawing
            let off = try Self.ruleOff(page)
            try #require(drawing.entities.count == Self.lineCount + 1)
            #expect(String(describing: drawing.entities) != String(describing: off.entities))
        }
    }
}

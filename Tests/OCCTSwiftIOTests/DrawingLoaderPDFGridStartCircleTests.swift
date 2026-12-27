import Foundation
import OCCTSwift
import Testing

@testable import OCCTSwiftIO

/// A printer driver's circle in a box of one device unit, read through `DrawingLoader`.
///
/// A driver that lays a page out in whole device units draws its smallest circle in a box of
/// one unit: four Bezier curves round a centre on a half unit, a radius of half a unit, 0.0423
/// mm at 300 to the inch and 0.0212 mm at 600. It writes the `m` of the stroke as a whole
/// number of units, which for this circle is a whole radius off it: the stroke starts at the
/// corner of the box, and its first curve runs from there to the top of the circle. Up to
/// OCCTSwiftPDF 0.19.0 that was an `ARC` of two of the curves and a `SPLINE` of the other two,
/// or one `SPLINE` of the four. From 0.20.0 it is one `CIRCLE`, read from where the stroke
/// ends, where the page shows a device grid (OCCTSwiftPDF#139). The rule runs under
/// OCCTSwiftPDF's `PDF.ArcFitting.gridGapCircles`, on by default, and `DrawingLoader` takes
/// the default.
///
/// The radius is under a tenth of a millimetre, and the shapes path makes an edge of a circle
/// of any radius over zero (`DXFLoader.shapes(of:)` asks nothing else of a `CIRCLE`), so these
/// tests also hold that OCCT builds one closed circular edge of a circle of 0.0212 mm, that it
/// is valid, and that no warning of the shapes path counts it as dropped, fitted or not built.
///
/// What no test here holds, because it is upstream's to change: which strokes the rule takes
/// (the least radius it asks, how round the curves must be, how far the start may be from the
/// end, how a page shows its grid), and what the stroke is where the rule does not take it. No
/// test names upstream's option. The documents state them.
///
/// Each page is `PDFFixture`'s and carries no third party drawing. The two strokes follow
/// OCCTSwiftPDF's own `GridStartCircleTests` (LGPL-2.1, as this package is), and the lines
/// that show the page's grid are `DrawingLoaderPDFGridGapCircleTests`'s.
@Suite("Drawing loader: PDF circles of one device unit a driver starts off the circle")
struct DrawingLoaderPDFGridStartCircleTests {
    typealias Entities = DrawingLoaderPDFEntityTests
    typealias Gap = DrawingLoaderPDFGridGapCircleTests

    /// A driver's stroke of one `m` and four `c` round a circle in a box of one device unit,
    /// the unit of its page in points, and where its copies are on the page.
    struct Sheet: Sendable, CustomTestStringConvertible {
        var name: String
        /// The stroke as the driver wrote it.
        var operators: String
        /// The device unit of the page, in points.
        var unit: Double
        /// The centre of the circle of ``operators``, in points.
        var centre: (x: Double, y: Double)
        /// How far each circle of the page is from that one, in whole units.
        ///
        /// The first is the stroke itself. The second is three units from the first, a gap of
        /// two units between them, and the last two are five units apart.
        var offsets: [(x: Int, y: Int)] = [(0, 0), (3, 0), (-40, 25), (-200, -310), (-200, -305)]

        var testDescription: String { name }

        /// The numbers of the stroke, in the order written.
        var numbers: [Double] {
            operators.split(whereSeparator: \.isWhitespace).compactMap { Double($0) }
        }

        /// The stroke moved by `offset` units: its numbers to four decimals, as the driver
        /// writes them.
        func stroke(movedBy offset: (x: Int, y: Int)) -> String {
            let moved: [String] = numbers.enumerated().map { index, number in
                let by: Int = index % 2 == 0 ? offset.x : offset.y
                return String(format: "%.4f", number + Double(by) * unit)
            }
            var out = "\(moved[0]) \(moved[1]) m"
            for curve in stride(from: 2, to: moved.count, by: 6) {
                out += "\n" + moved[curve..<curve + 6].joined(separator: " ") + " c"
            }
            return out + "\nS"
        }

        /// The strokes of the page, in the order of ``offsets``.
        var strokes: [String] { offsets.map { stroke(movedBy: $0) } }

        /// The page: the lines that show its grid, then the strokes.
        var page: PDFFixture {
            Gap.page(strokes.joined(separator: "\n"), unit: unit)
        }

        /// Where the centre of each circle is, in millimetres of the drawing.
        var centres: [DXF.Point] {
            offsets.map { offset -> DXF.Point in
                let x: Double = centre.x + Double(offset.x) * unit
                let y: Double = centre.y + Double(offset.y) * unit
                return Entities.millimetres((x, y))
            }
        }

        /// The radius of each circle, in millimetres: half a unit.
        var radius: Double { unit / 2 * Entities.mm }
    }

    /// The circle of one unit of 0.24 point (300 to the inch) about (731.40, 200.04): it
    /// starts at the corner of its box, (731.52, 200.16), and its last curve ends on the
    /// circle at 200.04.
    static let coarse = Sheet(
        name: "one unit at 300 to the inch",
        operators: """
            731.52 200.16 m
            731.52 200.1062 731.4662 200.16 731.4 200.16 c
            731.3338 200.16 731.28 200.1062 731.28 200.04 c
            731.28 199.9738 731.3338 199.92 731.4 199.92 c
            731.4662 199.92 731.52 199.9738 731.52 200.04 c
            S
            """, unit: 0.24, centre: (731.4, 200.04))

    /// The circle of one unit of 0.12 point (600 to the inch) about (359.22, 166.62).
    static let fine = Sheet(
        name: "one unit at 600 to the inch",
        operators: """
            359.28 166.68 m
            359.28 166.6531 359.2531 166.68 359.22 166.68 c
            359.1869 166.68 359.16 166.6531 359.16 166.62 c
            359.16 166.5869 359.1869 166.56 359.22 166.56 c
            359.2531 166.56 359.28 166.5869 359.28 166.62 c
            S
            """, unit: 0.12, centre: (359.22, 166.62))

    static let sheets = [coarse, fine]

    /// How far a radius or a centre read may be from the half unit and the centre of the box,
    /// in millimetres: the strokes are written to four decimals of a point, 0.00004 mm.
    static let within = 1e-4

    @Test("each stroke starts a whole radius off its circle, at the corner of a box of one unit")
    func strokes() throws {
        for sheet in Self.sheets {
            let words = sheet.operators.split(whereSeparator: \.isWhitespace)
            #expect(words.filter { Double($0) == nil } == ["m", "c", "c", "c", "c", "S"])
            let numbers = sheet.numbers
            try #require(numbers.count == 26)
            let half: Double = sheet.unit / 2
            // The start is on the grid, half a unit right of the centre and half a unit above.
            #expect(Gap.isWhole(numbers[0], of: sheet.unit))
            #expect(Gap.isWhole(numbers[1], of: sheet.unit))
            #expect(abs(numbers[0] - sheet.centre.x - half) < 1e-9)
            #expect(abs(numbers[1] - sheet.centre.y - half) < 1e-9)
            // Each curve ends on the circle of half a unit, and the last one a whole radius
            // below the start.
            for curve in stride(from: 2, to: 26, by: 6) {
                let from: Double = hypot(
                    numbers[curve + 4] - sheet.centre.x, numbers[curve + 5] - sheet.centre.y)
                #expect(abs(from - half) < 1e-9)
            }
            #expect(abs(numbers[24] - numbers[0]) < 1e-9)
            #expect(abs(numbers[1] - numbers[25] - half) < 1e-9)
            // The copies are the stroke moved by whole units, the first not at all.
            let first = try #require(sheet.strokes.first)
            let written = first.split(whereSeparator: \.isWhitespace).compactMap { Double($0) }
            #expect(written == numbers)
            #expect(Set(sheet.strokes).count == sheet.offsets.count)
        }
        #expect(abs(Self.coarse.radius - 0.0423) < 0.0001)
        #expect(abs(Self.fine.radius - 0.0212) < 0.0001)
    }

    @Test(
        "each circle of one unit on a page that shows its grid is one CIRCLE of half a unit",
        arguments: sheets, [true, false])
    func circles(sheet: Sheet, dashes: Bool) throws {
        let drawing = try DrawingLoaderPDFTests.read(
            sheet.page, options: Gap.options(dashes: dashes)
        ).drawing
        // On 0.19.0 each stroke is an arc and a spline, or one spline.
        let circles = Array(repeating: "CIRCLE", count: sheet.offsets.count)
        try #require(
            drawing.entities.map(\.typeName)
                == Array(repeating: "LINE", count: Gap.lineCount) + circles)
        for (index, expected) in sheet.centres.enumerated() {
            let entity = Gap.lineCount + index
            #expect(drawing.identities[entity].locator.hasSuffix(":FITTED"))
            guard case .circle(let center, let radius, _, _) = drawing.entities[entity] else {
                Issue.record("stroke \(index) is no circle")
                continue
            }
            #expect(abs(radius - sheet.radius) < Self.within)
            #expect(Entities.distance(center, expected) < Self.within)
        }
    }

    @Test(
        "the shapes path builds one closed, valid circular edge of each, and warns of none",
        arguments: sheets, [true, false])
    func edges(sheet: Sheet, dashes: Bool) throws {
        let drawing = try DrawingLoaderPDFTests.read(
            sheet.page, options: Gap.options(dashes: dashes)
        ).drawing
        // An edge for each line and one for each stroke, each of its own entity, and no
        // warning of the shapes path: on 0.19.0 a stroke is two edges, an arc and a
        // B-spline, or one B-spline.
        let result = DXFLoader.shapes(of: drawing)
        #expect(!result.warnings.contains { $0.isShapesPathOnly })
        #expect(result.shapes.count == 1)
        let compound = try #require(result.shapes.first)
        #expect(compound.isValid)
        let shapes = compound.subShapes(ofType: .edge)
        let count = Gap.lineCount + sheet.offsets.count
        try #require(shapes.count == count)
        #expect(result.edgeSources.map(\.entityIndex) == Array(0..<count))
        var edges: [Edge] = []
        for shape in shapes { edges.append(try #require(Edge(shape))) }
        #expect(
            edges.map { "\($0.curveType)" }
                == Array(repeating: "line", count: Gap.lineCount)
                + Array(repeating: "circle", count: sheet.offsets.count))
        for (index, expected) in sheet.centres.enumerated() {
            let edge = edges[Gap.lineCount + index]
            guard edge.curveType == .circle else { continue }
            #expect(edge.isClosed3D)
            #expect(shapes[Gap.lineCount + index].isValid)
            // One vertex, where the circle starts and ends.
            #expect(shapes[Gap.lineCount + index].subShapes(ofType: .vertex).count == 1)
            let ends = edge.endpoints
            #expect(ends.start == ends.end)
            // A whole turn of half a unit: by its length, and by its curvature at each end
            // and in the middle of its parameters.
            #expect(abs(edge.length / (2 * .pi) - sheet.radius) < Self.within)
            let bounds = try #require(edge.parameterBounds)
            #expect(abs(bounds.last - bounds.first - 2 * .pi) < 1e-9)
            for parameter in [bounds.first, (bounds.first + bounds.last) / 2, bounds.last] {
                let curvature = try #require(edge.curvature(at: parameter))
                #expect(abs(1 / curvature - sheet.radius) < Self.within)
                let center = try #require(edge.centerOfCurvature(at: parameter))
                #expect(Entities.distance(DXF.Point(center.x, center.y), expected) < Self.within)
                #expect(center.z == 0)
            }
        }
    }
}

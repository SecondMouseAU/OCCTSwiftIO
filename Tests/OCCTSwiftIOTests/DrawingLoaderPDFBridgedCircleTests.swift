import Foundation
import OCCTSwift
import Testing

@testable import OCCTSwiftIO

/// A circle a PDF draws as two half strokes that meet exactly, read through `DrawingLoader`.
///
/// Acrobat Distiller lays a page out on steps of 0.06 point and draws some circles as two
/// strokes of half a turn each. The two meet exactly, so the file has a closed ring, and one
/// of them starts and ends with a `c` one step long whose control points lie on the line of
/// its ends: a piece of the circle too short for the grid to bend. Up to OCCTSwiftPDF 0.21.0
/// the two strokes were joined into one `ARC` that took in one of the two pieces and not the
/// other, so it stopped a step short of the turn, and the piece left over was a `SPLINE` one
/// step long (0.021 mm); on the shapes path that was an edge of the piece and an open
/// circular edge. From 0.22.0, on a page that shows a device grid, the ring is one `CIRCLE`
/// and one closed circular edge (OCCTSwiftPDF#148).
///
/// Two of the pages show their grid only to 0.22.0. Distiller's grid is half a thousandth of
/// a point off along y, so a file that keeps three decimals writes y with two remainders of
/// the step, a thousandth apart, and up to 0.21.0 such a page showed no grid
/// (OCCTSwiftPDF#147). The rings on those two pages are circles because that grid is found
/// and because the ring is read; the other two pages have one remainder along y.
///
/// What no test here holds, because it is upstream's to change: which rings the rule takes
/// (how long the piece may be, how it may bend, how much of the turn the arc may lack, how a
/// page shows its grid), and what a ring is where the rule does not take it. No test names
/// an option of upstream's or reads a page with one off. The documents state them.
///
/// Each page is `PDFFixture`'s and carries no third party drawing. The strokes of the rings
/// and of the lines that show each page's grid follow OCCTSwiftPDF's own `BridgedCircleTests`
/// and `PageGridOffsetTests` (LGPL-2.1, as this package is); one ring is moved down by
/// 10,000 steps, and two lines that run above the top of the fixture's page are left out.
@Suite("Drawing loader: PDF circles drawn as two half strokes that meet")
struct DrawingLoaderPDFBridgedCircleTests {
    typealias Entities = DrawingLoaderPDFEntityTests
    typealias Gap = DrawingLoaderPDFGridGapCircleTests

    /// The step of each page's grid, in points: 1200 to the inch.
    static let step = 0.06

    /// One subpath of curves: where its `m` is and, for each `c`, its two control points
    /// and its end, in points.
    struct Subpath: Equatable {
        var start: [Double]
        var curves: [[Double]]

        /// Where the last curve ends.
        var end: [Double] { Array((curves.last ?? start).suffix(2)) }
    }

    /// The subpaths of curves in `operators`, in the order written.
    static func subpaths(_ operators: String) -> [Subpath] {
        var out: [Subpath] = []
        var numbers: [Double] = []
        for word in operators.split(whereSeparator: \.isWhitespace) {
            if let number = Double(word) {
                numbers.append(number)
            } else if word == "m" {
                out.append(Subpath(start: numbers, curves: []))
                numbers = []
            } else if word == "c", !out.isEmpty {
                out[out.count - 1].curves.append(numbers)
                numbers = []
            }
        }
        return out
    }

    /// One ring: the half stroke with a piece of one step at each end, then the half stroke
    /// that closes it.
    struct Ring: Sendable {
        var operators: String

        var subpaths: [Subpath] { DrawingLoaderPDFBridgedCircleTests.subpaths(operators) }

        /// The box of the ends of the curves, in points: the lowest and highest x, then y.
        var box: (x: ClosedRange<Double>, y: ClosedRange<Double>) {
            let ends = subpaths.flatMap(\.curves).map { $0.suffix(2) }
            let (xs, ys) = (ends.compactMap(\.first), ends.compactMap(\.last))
            return ((xs.min() ?? 0)...(xs.max() ?? 0), (ys.min() ?? 0)...(ys.max() ?? 0))
        }

        /// The middle of the box, in millimetres of the drawing.
        var centre: DXF.Point {
            Entities.millimetres(
                (
                    (box.x.lowerBound + box.x.upperBound) / 2,
                    (box.y.lowerBound + box.y.upperBound) / 2
                ))
        }

        /// Half the width of the box, in millimetres.
        var radius: Double { (box.x.upperBound - box.x.lowerBound) / 2 * Entities.mm }
    }

    /// A page: the lines that show its grid, the strokes as the page has them, and the rings
    /// those strokes draw.
    struct Sheet: Sendable, CustomTestStringConvertible {
        var name: String
        var lines: [String]
        /// The strokes of the rings, in the paths the page has them in.
        var strokes: String
        var rings: [Ring]

        var testDescription: String { name }

        var page: PDFFixture {
            PDFFixture(pages: ["0.24 w 1 J 1 j\n" + lines.joined(separator: "\n") + "\n" + strokes])
        }
    }

    /// Lines on steps of 0.06 point, the x on whole steps and the y 0.0505 point off: the
    /// three decimals leave 0.051 on some (186.051) and 0.050 on others (511.790).
    static let splitLines: [String] = [
        "277.2 186.051 m 265.68 186.051 l S", "277.2 186.051 m 265.68 188.511 l S",
        "277.2 188.511 m 265.68 188.511 l S", "265.02 181.911 m 265.02 180.291 l S",
        "264.6 179.871 m 263.7 179.871 l S", "265.98 195.231 m 265.98 188.511 l S",
        "265.98 186.051 m 265.98 182.931 l S", "288.72 186.051 m 277.2 186.051 l S",
        "288.72 186.051 m 288.72 188.511 l S", "269.82 177.231 m 265.14 177.231 l S",
        "277.14 185.211 m 277.14 184.671 l S", "273.6 185.211 m 273.6 184.671 l S",
        "364.98 511.79 m 364.98 514.01 l S", "411.24 511.79 m 411.24 516.411 l S",
        "418.32 511.79 m 411.24 511.79 l S", "418.32 511.79 m 418.32 516.411 l S",
        "418.32 511.79 m 363.84 511.79 l S", "364.98 561.11 m 364.98 563.331 l S",
        "418.32 521.93 m 418.32 523.671 l S", "419.7 521.93 m 418.32 521.93 l S",
        "418.32 551.451 m 418.32 553.19 l S", "305.34 508.31 m 305.34 508.971 l S",
        "306.54 509.451 m 306.54 508.31 l S", "287.04 520.37 m 241.92 520.37 l S",
    ]

    /// Lines on steps of 0.06 point, the y of each 0.028 point off: one remainder along y.
    static let offsetLines: [String] = (0..<20).map { index -> String in
        let x = Double(1700 + index * 7) * 0.06
        let y = Double(2500 + index * 3) * 0.06 + 0.028
        return String(format: "%.3f %.3f m %.3f %.3f l S", x, y, x + 1.5, y + 0.66)
    }

    /// A ring in a box of 3.12 points: its right half, with a piece of one step along x at
    /// each end, and its left half, each a stroke of its own.
    static let small = Ring(
        operators: """
            158.28 174.111 m
            158.28 174.111 158.28 174.111 158.34 174.111 c
            159.18 174.111 159.9 174.771 159.9 175.671 c
            159.9 176.511 159.18 177.231 158.34 177.231 c
            158.28 177.231 158.28 177.231 158.28 177.231 c
            S
            158.28 177.231 m
            157.44 177.171 156.78 176.511 156.78 175.671 c
            156.78 174.771 157.44 174.111 158.28 174.111 c
            S
            """)

    /// A ring in a box of 6.12 points about the centre of ``small``.
    static let large = Ring(
        operators: """
            158.28 172.611 m
            158.28 172.611 158.28 172.611 158.34 172.611 c
            160.02 172.611 161.4 173.931 161.4 175.671 c
            161.4 177.351 160.02 178.731 158.34 178.731 c
            158.28 178.731 158.28 178.731 158.28 178.731 c
            S
            158.28 178.731 m
            156.6 178.671 155.28 177.351 155.28 175.671 c
            155.28 173.991 156.6 172.611 158.28 172.611 c
            S
            """)

    /// The two rings as one page has them: the right halves of both in one path, and the
    /// left halves in another.
    static let halvesInTwoPaths = """
        158.28 174.111 m
        158.28 174.111 158.28 174.111 158.34 174.111 c
        159.18 174.111 159.9 174.771 159.9 175.671 c
        159.9 176.511 159.18 177.231 158.34 177.231 c
        158.28 177.231 158.28 177.231 158.28 177.231 c
        158.28 172.611 m
        158.28 172.611 158.28 172.611 158.34 172.611 c
        160.02 172.611 161.4 173.931 161.4 175.671 c
        161.4 177.351 160.02 178.731 158.34 178.731 c
        158.28 178.731 158.28 178.731 158.28 178.731 c
        S
        158.28 177.231 m
        157.44 177.171 156.78 176.511 156.78 175.671 c
        156.78 174.771 157.44 174.111 158.28 174.111 c
        158.28 178.731 m
        156.6 178.671 155.28 177.351 155.28 175.671 c
        155.28 173.991 156.6 172.611 158.28 172.611 c
        S
        """

    /// A ring in a box of 7.56 points, both halves in one path: each piece of one step has a
    /// control point one step past an end, along the line of its ends.
    static let pastTheEnd = Ring(
        operators: """
            315.96 297.148 m
            315.9 297.148 315.96 297.148 316.02 297.148 c
            318.06 297.148 319.8 298.828 319.8 300.928 c
            319.8 302.968 318.06 304.708 316.02 304.708 c
            315.96 304.708 315.9 304.708 315.96 304.708 c
            315.96 304.708 m
            313.86 304.648 312.24 302.968 312.24 300.928 c
            312.24 298.828 313.86 297.148 315.96 297.148 c
            S
            """)

    /// A ring in a box of 5.88 points whose halves are the upper and the lower: the pieces
    /// of one step run along y.
    static let upright = Ring(
        operators: """
            435.54 231.028 m
            435.54 231.028 435.54 231.028 435.54 231.088 c
            435.54 232.708 434.22 234.028 432.6 234.028 c
            430.98 234.028 429.66 232.708 429.66 231.088 c
            429.66 231.028 429.66 231.028 429.66 231.028 c
            S
            429.66 231.028 m
            429.66 229.408 430.98 228.148 432.6 228.148 c
            434.16 228.148 435.48 229.408 435.54 231.028 c
            S
            """)

    static let sheets = [
        Sheet(
            name: "two rings about one centre, their halves in two paths, y split in two",
            lines: splitLines, strokes: halvesInTwoPaths, rings: [small, large]),
        Sheet(
            name: "one ring in two strokes, y split in two",
            lines: splitLines, strokes: small.operators, rings: [small]),
        Sheet(
            name: "a piece with a control point past its end",
            lines: offsetLines, strokes: pastTheEnd.operators, rings: [pastTheEnd]),
        Sheet(
            name: "pieces along y",
            lines: offsetLines, strokes: upright.operators, rings: [upright]),
    ]

    /// How far a radius or a centre read may be from the half width and the middle of the
    /// ring's box, in millimetres: under half a step of the grid, which is 0.0106 mm.
    ///
    /// The curves are the writer's and are no quarter turns about the middle of the box, and
    /// the circle is fitted to all of them: measured on 0.22.0, the centres are 0.0018 to
    /// 0.0043 mm from the middle and the radii 0.0000 to 0.0013 mm from the half width.
    static let within = 0.01

    /// The remainder of `value` by the step, in thousandths of a point.
    static func remainder(_ value: Double) -> Int {
        Int((value * 1000).rounded()) % 60
    }

    @Test("each ring is two half strokes that meet, one with a piece of one step at each end")
    func strokes() throws {
        for sheet in Self.sheets {
            // The page has the subpaths of its rings and no other curve.
            let written = Self.subpaths(sheet.strokes)
            let rings = sheet.rings.flatMap(\.subpaths)
            #expect(written.count == rings.count)
            #expect(written.allSatisfy { rings.contains($0) })
            for ring in sheet.rings {
                let halves = ring.subpaths
                try #require(halves.count == 2)
                try #require(halves[0].curves.count == 4 && halves[1].curves.count == 2)
                // Each half starts where the other ends, as written.
                #expect(halves[0].end == halves[1].start)
                #expect(halves[1].end == halves[0].start)
                // The first and the last curve of the longer half are one step from end to
                // end, along one axis.
                let first = halves[0].curves[0].suffix(2)
                let before = halves[0].curves[2].suffix(2)
                for (from, to) in [(halves[0].start, Array(first)), (Array(before), halves[0].end)]
                {
                    let length: Double = hypot(to[0] - from[0], to[1] - from[1])
                    #expect(abs(length - Self.step) < 1e-9)
                    #expect(from[0] == to[0] || from[1] == to[1])
                }
                // As far across as up, and every end of a curve within a step of the circle
                // of the box.
                let box = ring.box
                let across: Double = box.x.upperBound - box.x.lowerBound
                #expect(abs(across - (box.y.upperBound - box.y.lowerBound)) < 1e-9)
                for curve in halves.flatMap(\.curves) {
                    let end = Entities.millimetres((curve[4], curve[5]))
                    let off: Double = Entities.distance(end, ring.centre) - ring.radius
                    #expect(abs(off) < Self.step * Entities.mm)
                }
            }
            // The pen positions of the lines: x on whole steps, and y with one remainder of
            // the step or with two a thousandth apart.
            let positions: [[Double]] = sheet.lines.map {
                $0.split(separator: " ").compactMap { Double($0) }
            }
            #expect(positions.count >= 20 && positions.allSatisfy { $0.count == 4 })
            #expect(positions.allSatisfy { Self.remainder($0[0]) == 0 })
            #expect(positions.allSatisfy { Self.remainder($0[2]) == 0 })
            let remainders = Set(
                positions.flatMap { [Self.remainder($0[1]), Self.remainder($0[3])] })
            let split = sheet.lines == Self.splitLines
            #expect(remainders == (split ? [50, 51] : [28]))
        }
        #expect(abs(Self.small.radius - 1.56 * Entities.mm) < 1e-9)
        #expect(abs(Self.large.radius - 3.06 * Entities.mm) < 1e-9)
        #expect(abs(Self.pastTheEnd.radius - 3.78 * Entities.mm) < 1e-9)
        #expect(abs(Self.upright.radius - 2.94 * Entities.mm) < 1e-9)
        #expect(Entities.distance(Self.small.centre, Self.large.centre) < 1e-9)
    }

    @Test(
        "each ring on a page that shows its grid is one CIRCLE of its box",
        arguments: sheets, [true, false])
    func circles(sheet: Sheet, dashes: Bool) throws {
        let drawing = try DrawingLoaderPDFTests.read(
            sheet.page, options: Gap.options(dashes: dashes)
        ).drawing
        // On 0.20.0 each ring is a spline of one step and an arc a step short of the turn.
        #expect(
            drawing.entities.map(\.typeName)
                == Array(repeating: "LINE", count: sheet.lines.count)
                + Array(repeating: "CIRCLE", count: sheet.rings.count))
        var found: [(center: DXF.Point, radius: Double)] = []
        for (index, entity) in drawing.entities.enumerated() {
            guard case .circle(let center, let radius, _, _) = entity else { continue }
            #expect(drawing.identities[index].locator.hasSuffix(":FITTED"))
            found.append((center, radius))
        }
        // One circle for each ring, and each ring's own.
        for ring in sheet.rings {
            let own = found.filter {
                abs($0.radius - ring.radius) < Self.within
                    && Entities.distance($0.center, ring.centre) < Self.within
            }
            #expect(own.count == 1)
        }
    }

    @Test(
        "the shapes path builds one closed, valid circular edge of each ring, and warns of none",
        arguments: sheets, [true, false])
    func edges(sheet: Sheet, dashes: Bool) throws {
        let drawing = try DrawingLoaderPDFTests.read(
            sheet.page, options: Gap.options(dashes: dashes)
        ).drawing
        // An edge for each line and one for each ring, each of its own entity, and no
        // warning of the shapes path: on 0.20.0 a ring is two edges, one of the piece of
        // one step and an open circular edge.
        let result = DXFLoader.shapes(of: drawing)
        #expect(!result.warnings.contains { $0.isShapesPathOnly })
        #expect(result.shapes.count == 1)
        let compound = try #require(result.shapes.first)
        #expect(compound.isValid)
        let shapes = compound.subShapes(ofType: .edge)
        let count = sheet.lines.count + sheet.rings.count
        try #require(shapes.count == count)
        #expect(result.edgeSources.map(\.entityIndex) == Array(0..<count))
        var edges: [Edge] = []
        for shape in shapes { edges.append(try #require(Edge(shape))) }
        #expect(
            edges.map { "\($0.curveType)" }
                == Array(repeating: "line", count: sheet.lines.count)
                + Array(repeating: "circle", count: sheet.rings.count))
        var found: [(center: DXF.Point, radius: Double)] = []
        for (edge, shape) in zip(edges, shapes) where edge.curveType == .circle {
            #expect(edge.isClosed3D)
            #expect(shape.isValid)
            // One vertex, where the circle starts and ends, and a whole turn of parameters.
            #expect(shape.subShapes(ofType: .vertex).count == 1)
            let ends = edge.endpoints
            #expect(ends.start == ends.end)
            let bounds = try #require(edge.parameterBounds)
            #expect(abs(bounds.last - bounds.first - 2 * .pi) < 1e-9)
            // The radius by its curvature is the one its length gives.
            let curvature = try #require(edge.curvature(at: bounds.first))
            #expect(abs(1 / curvature - edge.length / (2 * .pi)) < 1e-9)
            let center = try #require(edge.centerOfCurvature(at: bounds.first))
            #expect(center.z == 0)
            found.append((DXF.Point(center.x, center.y), 1 / curvature))
        }
        for ring in sheet.rings {
            let own = found.filter {
                abs($0.radius - ring.radius) < Self.within
                    && Entities.distance($0.center, ring.centre) < Self.within
            }
            #expect(own.count == 1)
        }
    }
}

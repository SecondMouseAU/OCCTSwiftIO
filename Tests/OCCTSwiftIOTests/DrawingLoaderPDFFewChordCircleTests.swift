import Foundation
import OCCTSwift
import Testing

@testable import OCCTSwiftIO

/// A small circle a printer driver cut into 7 to 14 chords on a coarse grid, read through
/// `DrawingLoader`, and the strokes that look like one and are not asked.
///
/// Up to OCCTSwiftPDF 0.14.0 a closed stroke of chords was asked whether it is a circle only
/// from 15 chords, so a circle of fewer stayed its chords (OCCTSwiftPDF#90). The question (a
/// circle stepped round by one angle within half a grid step of each vertex) cannot tell a
/// circle from a regular polygon, so from 0.15.0 a stroke of 7 to 14 chords is asked it only
/// where two marks of a driver's cut are present: its first vertex is written twice (`m P`
/// then `l P`), and its chord on the fitted circle is 1.5 to 3 grid steps. A polygon as a CAD
/// draws it at the size of a symbol has neither mark and stays a `POLYLINE`.
///
/// What no test here holds, because it is upstream's to change: a true circle in such chords
/// whose first vertex is written once stays its chords, which is what another driver's
/// circle may be; a polygon, an oval or a rounded square inside that band of chords that
/// carries the mark can be read as a `CIRCLE`; and a regular polygon of 15 sides or more on
/// a coarse grid is one with or without it where its sides are 3 grid steps or under (in
/// longer sides it is a `POLYLINE` from 0.18.0, OCCTSwiftPDF#108, which
/// `DrawingLoaderPDFGridGapCircleTests` holds). The documents state all three.
///
/// Each page is `PDFFixture`'s and carries no third party drawing. The strokes follow
/// OCCTSwiftPDF's own tests (LGPL-2.1, as this package is): `seven`, `ten` and `fourteen` are
/// those of its `FewChordCircleTests`, and the others are its `driven` and `polygon`.
/// Vertices are in steps of the grid a 300 dpi driver rounds to, 0.24 points. A line is on
/// the page too.
@Suite("Drawing loader: PDF circles of 7 to 14 chords as a driver cut them")
struct DrawingLoaderPDFFewChordCircleTests {
    typealias Entities = DrawingLoaderPDFEntityTests
    typealias Closed = DrawingLoaderPDFClosedChordCircleTests
    typealias WholeTurn = DrawingLoaderPDFWholeTurnTests

    /// A closed stroke of chords with its first vertex written twice, and its circle.
    struct Turn: Sendable, CustomTestStringConvertible {
        var name: String
        /// The vertices, in grid steps; the second is the first again, and the last too.
        var vertices: [(Int, Int)]
        /// How many chords the stroke has.
        var chords: Int
        /// The centre and the radius of the circle, in grid steps.
        var center: (Double, Double)
        var radius: Double
        /// How far the centre read may be from `center`, in grid steps.
        var within: Double

        var testDescription: String { name }

        /// The same stroke with its first vertex written once: read by no test, and here to
        /// show that the page of `vertices` differs from it.
        var once: [(Int, Int)] { Array(vertices.dropFirst()) }
    }

    /// Three strokes as a 300 dpi driver cut them, with the radius of upstream's fit of each
    /// (0.2057, 0.2571 and 0.3847 mm) and the middle of each stroke's extent for its centre,
    /// which is known to a step.
    static let driver: [Turn] = [
        Turn(
            name: "seven chords as a driver cut them",
            vertices: [
                (0, 0), (0, 0), (-2, 1), (-4, 0), (-4, -2), (-3, -4), (-1, -4), (0, -2), (0, 0),
                (0, 0),
            ], chords: 7, center: (-2, -1.5), radius: 2.43, within: 1),
        Turn(
            name: "ten chords as a driver cut them",
            vertices: [
                (0, 0), (0, 0), (-1, 2), (-2, 3), (-4, 3), (-6, 1), (-6, -1), (-5, -2), (-3, -3),
                (-1, -2), (0, -1), (0, 0),
            ], chords: 10, center: (-3, 0), radius: 3.04, within: 1),
        Turn(
            name: "fourteen chords as a driver cut them",
            vertices: [
                (0, 0), (0, 0), (0, 2), (-2, 3), (-4, 4), (-6, 4), (-7, 3), (-9, 2), (-9, 0),
                (-8, -2), (-7, -4), (-5, -5), (-3, -5), (-2, -4), (0, -2), (0, 0),
            ], chords: 14, center: (-4.5, -0.5), radius: 4.54, within: 1),
    ]

    /// A circle of `radius` grid steps cut as that driver cuts one: a vertex every two grid
    /// steps of arc from the angle `first`, each rounded to the grid, closed by what is left
    /// of the turn, and the first vertex written twice.
    ///
    /// The circle is known here, so the centre read is held to it and not to the stroke's
    /// extent.
    static func driven(radius: Double, center: (Double, Double), first: Double) -> Turn {
        let parts = Double.pi * radius
        var vertices: [(Int, Int)] = []
        for index in 0..<Int((parts - 1e-9).rounded(.up)) {
            let angle = first + 2 * .pi * Double(index) / parts
            let vertex = (
                Int((center.0 + radius * cos(angle)).rounded()),
                Int((center.1 + radius * sin(angle)).rounded())
            )
            // A place the rounding put on the one before it is written once.
            if let last = vertices.last, last == vertex { continue }
            vertices.append(vertex)
        }
        let chords = vertices.count
        return Turn(
            name: "\(chords) chords cut from \(radius) steps about \(center)",
            vertices: vertices.prefix(1) + vertices + vertices.prefix(1), chords: chords,
            center: center, radius: radius, within: 0.75)
    }

    /// Circles of 2.4, 3.0 and 4.3 grid steps (0.20, 0.25 and 0.36 mm), on no grid point.
    static let cut: [Turn] = [
        driven(radius: 2.4, center: (0.31, 0.72), first: 0.4),
        driven(radius: 3.0, center: (0.87, 0.13), first: 1.1),
        driven(radius: 4.3, center: (0.62, 0.94), first: 2.9),
    ]

    static let turns = driver + cut

    /// Whether the content of `page` begins a path and then draws a line to where it began:
    /// the first vertex written twice.
    static func beginsTwice(_ page: PDFFixture) -> Bool {
        let words = (page.pages.first ?? "").split(whereSeparator: \.isWhitespace)
        guard words.count >= 6, words[2] == "m", words[5] == "l" else { return false }
        return words[0] == words[3] && words[1] == words[4]
    }

    /// How many chords of some length `vertices` has.
    static func chords(_ vertices: [(Int, Int)]) -> Int {
        zip(vertices, vertices.dropFirst()).filter { $0 != $1 }.count
    }

    @Test("the strokes are of 7 to 14 chords, and three of them of 7, 10 and 14")
    func strokes() {
        #expect(Self.driver.map(\.chords) == [7, 10, 14])
        #expect(Self.cut.map(\.chords) == [8, 10, 14])
        for turn in Self.turns {
            #expect(Self.chords(turn.vertices) == turn.chords)
            #expect(Self.chords(turn.once) == turn.chords)
            // The page has the first vertex twice, as it is in `vertices`, and once without.
            #expect(Self.beginsTwice(Closed.page(turn.vertices)))
            #expect(!Self.beginsTwice(Closed.page(turn.once)))
        }
    }

    @Test("a circle a driver cut into 7 to 14 chords is one circle", arguments: turns)
    func circle(turn: Turn) throws {
        let page = Closed.page(turn.vertices)
        try #require(Self.beginsTwice(page))
        let drawing = try DrawingLoaderPDFTests.read(page).drawing
        // On 0.14.0 the stroke is one polyline of its chords.
        #expect(drawing.entities.map(\.typeName) == ["CIRCLE", "LINE"])
        #expect(drawing.identities.first?.locator.hasSuffix(":FITTED") == true)
        guard case .circle(let center, let radius, _, _) = drawing.entities.first else {
            Issue.record("the chords are no one circle: \(drawing.entities.map(\.typeName))")
            return
        }
        let grid = Closed.step * Entities.mm
        let expected = Entities.millimetres(Closed.point(turn.center))
        #expect(Entities.distance(center, expected) < turn.within * grid)
        #expect(abs(radius - turn.radius * grid) < grid / 2)
        // Every vertex is on the circle to within the rounding: half a step in x and in y.
        for vertex in turn.vertices {
            #expect(abs(Entities.distance(Closed.drawn(vertex), center) - radius) < 0.71 * grid)
        }
    }

    @Test("the shapes path builds one closed circular edge of such a circle", arguments: turns)
    func edges(turn: Turn) throws {
        let drawing = try DrawingLoaderPDFTests.read(Closed.page(turn.vertices)).drawing
        let result = DXFLoader.shapes(of: drawing)
        let shapes = try #require(result.shapes.first).subShapes(ofType: .edge)
        try #require(result.edgeSources.count == shapes.count)
        var edges: [Edge] = []
        for shape in shapes { edges.append(try #require(Edge(shape))) }
        // The circle and the line elsewhere: on 0.14.0 every chord is a straight edge.
        #expect(edges.map { "\($0.curveType)" } == ["circle", "line"])
        #expect(result.edgeSources.map(\.entityIndex) == [0, 1])
        #expect(!result.warnings.contains { $0.isShapesPathOnly })
        let circle = try #require(edges.first)
        try #require(circle.curveType == .circle)
        #expect(circle.isClosed3D)
        let grid = Closed.step * Entities.mm
        // A whole turn: its length is that of the circle, to half a step of radius.
        #expect(abs(circle.length / (2 * .pi) - turn.radius * grid) < grid / 2)
        let first = try #require(circle.parameterBounds).first
        let center = try #require(circle.centerOfCurvature(at: first))
        let expected = Entities.millimetres(Closed.point(turn.center))
        #expect(Entities.distance(DXF.Point(center.x, center.y), expected) < turn.within * grid)
    }

    /// A regular polygon of 8 sides, its first vertex written once and its last the first.
    struct Octagon: Sendable, CustomTestStringConvertible {
        /// The circumradius and the centre, in grid steps, and the angle of the first vertex.
        var radius: Double
        var center: (Double, Double)
        var first: Double

        var testDescription: String { "\(radius) steps about \(center) from \(first)" }

        var vertices: [(Int, Int)] {
            var vertices = (0..<8).map { index -> (Int, Int) in
                let angle = first + .pi / 4 * Double(index)
                return (
                    Int((center.0 + radius * cos(angle)).rounded()),
                    Int((center.1 + radius * sin(angle)).rounded())
                )
            }
            vertices.append(vertices[0])
            return vertices
        }
    }

    /// Octagons of the size of a symbol: 6 and 10 grid steps of circumradius, 1.0 and 1.7 mm
    /// across.
    static let octagons: [Octagon] = [
        Octagon(radius: 6, center: (0, 0), first: 0),
        Octagon(radius: 6, center: (0.31, 0.72), first: 0.4),
        Octagon(radius: 10, center: (0.87, 0.13), first: 1.1),
        Octagon(radius: 10, center: (0.25, 0.5), first: 2.0),
    ]

    /// A negative that passes on 0.14.0 too, which asked no stroke of under 15 chords.
    ///
    /// It is here so that a rule that takes a polygon of the size of a symbol shows. Its sides
    /// are over three grid steps, so the length of its chords refuses it, with the mark or not.
    @Test(
        "an octagon as a CAD draws it, at the size of a symbol, is no circle (so on 0.14.0 too)",
        arguments: octagons)
    func octagon(octagon: Octagon) throws {
        let vertices = octagon.vertices
        #expect(vertices.count == 9 && Self.chords(vertices) == 8)
        try #require(!Self.beginsTwice(Closed.page(vertices)))
        try WholeTurn.expectNoCircle(of: vertices)
    }
}

import Foundation
import OCCTSwift
import Testing

@testable import OCCTSwiftIO

/// A stroke of no length beside the dashes of a line, a circle or an arc that a PDF draws dash by
/// dash, read through `DrawingLoader` (`Options.recoversPDFDashedLines`, on by default).
///
/// A writer that draws its dashes one by one draws a move and a line to one point where a dash is
/// cut to nothing and where the dashed entity ends. From OCCTSwiftPDF 0.8.0 such a stroke that
/// follows a run of dashes is part of the run (`PDF.DashRecovery.zeroLengthStrokes`, on by default
/// there and not set here); on 0.7.0 it ended the run and stayed `Continuous` beside it.
///
/// Each page is `PDFFixture`'s and carries no third party drawing. The row and the circle are
/// those of `DrawingLoaderPDFDashedLineTests` and `DrawingLoaderPDFDashedArcTests`: eight dashes
/// of 6 points with 3 between them from x = 100, so the last dash ends at x = 169.
@Suite("Drawing loader: PDF strokes of no length beside dashes")
struct DrawingLoaderPDFDashedPointTests {
    typealias Lines = DrawingLoaderPDFDashedLineTests
    typealias Arcs = DrawingLoaderPDFDashedArcTests

    static let mm = Lines.mm
    /// Where the last of eight dashes ends, in points.
    static let lastEnd = 100 + 8 * Lines.dash + 7 * Lines.gap

    /// A stroke of no length at `x` on the row: a move and a line to one point.
    static func point(_ x: Double, y: Double = Lines.row) -> String {
        PDFFixture.line((x, y), (x, y))
    }

    /// A page with `count` dashes of the row and then a stroke of no length at `x`.
    static func page(dashes count: Int = 8, pointAt x: Double) -> PDFFixture {
        Lines.page(Lines.strokes(count) + "\n" + point(x))
    }

    /// The indices of the entities of `drawing` that are lines of no length.
    static func points(of drawing: DXF.Drawing) -> [Int] {
        drawing.entities.indices.filter { index in
            guard case .line(let start, let end, _, _) = drawing.entities[index] else {
                return false
            }
            return start.x == end.x && start.y == end.y
        }
    }

    @Test("a point one gap past the last dash has the run's line type and is in its range")
    func gapPast() throws {
        let fixture = Self.page(pointAt: Self.lastEnd + Lines.gap)
        let result = try DrawingLoaderPDFTests.read(fixture)
        let drawing = result.drawing
        // The point is an entity of its own, a LINE of no length: eight dashes, it, two lines.
        #expect(DrawingLoaderPDFTests.counts(drawing) == ["LINE": 11])
        let points = Self.points(of: drawing)
        try #require(points.count == 1)
        #expect(drawing.lineTypeName(ofEntityAt: points[0]) == Lines.recoveredName)
        #expect(
            Lines.lineTypes(of: drawing, at: Lines.row)
                == Array(repeating: Lines.recoveredName, count: 9))
        // The name is that of the whole dashes: no `0` is in it, and no other name is made.
        #expect(
            drawing.lineTypes.map(\.name)
                == [PDF.continuousLineType, Lines.statedName, Lines.recoveredName])

        try #require(result.recoveredDashedLines.count == 1)
        let line = result.recoveredDashedLines[0]
        #expect(line.lineType == Lines.recoveredName)
        #expect(line.entities.count == 9)
        #expect(line.entities.contains(points[0]))
        #expect(line.entities.upperBound == points[0] + 1)
        // A point a gap from its neighbour is a dash of length 0, and the line ends on it.
        #expect(line.strokes.count == 9)
        #expect(line.dashes.count == 9)
        #expect(line.dashes.last == 0)
        #expect(abs(line.start.x - 100 * Self.mm) < 1e-6)
        #expect(abs(line.end.x - (Self.lastEnd + Lines.gap) * Self.mm) < 1e-6)
        if let last = line.strokes.last { #expect(drawing.identities[points[0]] == last) }
        #expect(result.recoveredDashedArcs.isEmpty)

        // Nothing but line types differs from a read that leaves the strokes alone.
        let plain = try DrawingLoaderPDFTests.read(fixture, options: Lines.off).drawing
        #expect(drawing.entities.map { "\($0)" } == plain.entities.map { "\($0)" })
        #expect(drawing.identities == plain.identities)
    }

    @Test("a point on the end of the last dash has the run's line type and is no dash of its own")
    func onTheEnd() throws {
        let result = try DrawingLoaderPDFTests.read(Self.page(pointAt: Self.lastEnd))
        let drawing = result.drawing
        #expect(DrawingLoaderPDFTests.counts(drawing) == ["LINE": 11])
        let points = Self.points(of: drawing)
        try #require(points.count == 1)
        #expect(drawing.lineTypeName(ofEntityAt: points[0]) == Lines.recoveredName)
        try #require(result.recoveredDashedLines.count == 1)
        let line = result.recoveredDashedLines[0]
        #expect(line.lineType == Lines.recoveredName)
        #expect(line.entities.count == 9)
        #expect(line.entities.contains(points[0]))
        // Nine strokes and eight dashes: `strokes` is longer than `dashes`, and the end is where
        // the last dash ends.
        #expect(line.strokes.count == 9)
        #expect(line.dashes.count == 8)
        for length in line.dashes { #expect(abs(length - Lines.dash * Self.mm) < 1e-6) }
        #expect(abs(line.end.x - Self.lastEnd * Self.mm) < 1e-6)
    }

    @Test("a point nearer than a gap past the last dash is where the line ends, past the dash")
    func inTheGap() throws {
        let x = Self.lastEnd + Lines.gap / 2
        let result = try DrawingLoaderPDFTests.read(Self.page(pointAt: x))
        let points = Self.points(of: result.drawing)
        try #require(points.count == 1)
        #expect(result.drawing.lineTypeName(ofEntityAt: points[0]) == Lines.recoveredName)
        try #require(result.recoveredDashedLines.count == 1)
        let line = result.recoveredDashedLines[0]
        #expect(line.entities.contains(points[0]))
        #expect(line.strokes.count == 9)
        #expect(line.dashes.count == 8)
        // The reported end is on the point, half a gap past the last dash.
        #expect(abs(line.end.x - x * Self.mm) < 1e-6)
    }

    @Test("two dashes and a point one gap past them are a dashed line; a point starts no run")
    func twoAndAPoint() throws {
        let twoEnd = 100 + 2 * Lines.dash + Lines.gap
        let result = try DrawingLoaderPDFTests.read(
            Self.page(dashes: 2, pointAt: twoEnd + Lines.gap))
        #expect(
            Lines.lineTypes(of: result.drawing, at: Lines.row)
                == Array(repeating: Lines.recoveredName, count: 3))
        try #require(result.recoveredDashedLines.count == 1)
        #expect(result.recoveredDashedLines[0].entities.count == 3)
        #expect(result.recoveredDashedLines[0].dashes.count == 3)

        // A point drawn first, a gap before the row, is not in the run that follows it.
        let before = try DrawingLoaderPDFTests.read(
            Lines.page(Self.point(100 - Lines.gap) + "\n" + Lines.strokes(8)))
        let points = Self.points(of: before.drawing)
        try #require(points.count == 1)
        #expect(before.drawing.lineTypeName(ofEntityAt: points[0]) == PDF.continuousLineType)
        try #require(before.recoveredDashedLines.count == 1)
        #expect(before.recoveredDashedLines[0].entities.count == 8)
        #expect(!before.recoveredDashedLines[0].entities.contains(points[0]))
        #expect(abs(before.recoveredDashedLines[0].start.x - 100 * Self.mm) < 1e-6)
    }

    @Test("points a gap from the dashes each side are dots of the pattern, with a 0 in its name")
    func dots() throws {
        // A dash of 6 points, a gap of 3, a point, a gap of 3, and so on: four dashes and
        // three points.
        var x = 100.0
        var row: [String] = []
        for index in 0..<7 {
            let length = index.isMultiple(of: 2) ? Lines.dash : 0
            row.append(PDFFixture.line((x, Lines.row), (x + length, Lines.row)))
            x += length + Lines.gap
        }
        let result = try DrawingLoaderPDFTests.read(Lines.page(row.joined(separator: "\n")))
        let drawing = result.drawing
        let name = "PDF_2100_1100_0_1100"
        #expect(Self.points(of: drawing).count == 3)
        #expect(Lines.lineTypes(of: drawing, at: Lines.row) == Array(repeating: name, count: 7))
        try #require(result.recoveredDashedLines.count == 1)
        let line = result.recoveredDashedLines[0]
        #expect(line.lineType == name)
        #expect(line.entities.count == 7)
        #expect(line.dashes.count == 7)
        #expect(line.dashes.count { $0 == 0 } == 3)
        // The record has a dash of no length, which a DXF's LTYPE reads as a dot.
        let record = try #require(drawing.lineType(named: name))
        try #require(record.pattern.count == 4)
        #expect(abs(record.pattern[0] - 2.1) < 1e-9)
        #expect(abs(record.pattern[1] + 1.1) < 1e-9)
        #expect(record.pattern[2] == 0)
        #expect(abs(record.pattern[3] + 1.1) < 1e-9)
    }

    @Test("with the option off the dashes and the point are Continuous and nothing is listed")
    func optionOff() throws {
        for x in [Self.lastEnd, Self.lastEnd + Lines.gap] {
            let result = try DrawingLoaderPDFTests.read(Self.page(pointAt: x), options: Lines.off)
            let drawing = result.drawing
            #expect(DrawingLoaderPDFTests.counts(drawing) == ["LINE": 11])
            #expect(Self.points(of: drawing).count == 1)
            #expect(
                Lines.lineTypes(of: drawing, at: Lines.row)
                    == Array(repeating: PDF.continuousLineType, count: 9))
            #expect(drawing.lineTypes.map(\.name) == [PDF.continuousLineType, Lines.statedName])
            #expect(result.recoveredDashedLines.isEmpty)
            #expect(result.recoveredDashedArcs.isEmpty)
        }
    }

    @Test("a point one gap past the last dash of an arc is in the arc's range, which ends on it")
    func arc() throws {
        // Six dashes from 30 degrees, the last from 180 to 200, and a point at 210 degrees.
        let angle = 210.0 * .pi / 180
        let x = PDFFixture.number(Arcs.center.x + Arcs.radius * cos(angle))
        let y = PDFFixture.number(Arcs.center.y + Arcs.radius * sin(angle))
        let fixture = Lines.page(Arcs.strokes(6, from: 30) + "\n\(x) \(y) m \(x) \(y) l S")
        let result = try DrawingLoaderPDFTests.read(fixture)
        let drawing = result.drawing
        #expect(DrawingLoaderPDFTests.counts(drawing) == ["LINE": 3, "POLYLINE": 6])
        let points = Self.points(of: drawing)
        try #require(points.count == 1)
        #expect(drawing.lineTypeName(ofEntityAt: points[0]) == Arcs.recoveredName)
        #expect(result.recoveredDashedLines.isEmpty)
        try #require(result.recoveredDashedArcs.count == 1)
        let arc = result.recoveredDashedArcs[0]
        #expect(arc.shape == .arc)
        #expect(arc.lineType == Arcs.recoveredName)
        #expect(arc.entities.count == 7)
        #expect(arc.entities.contains(points[0]))
        #expect(arc.strokes.count == 7)
        // One gap past the last dash, so a seventh dash, of no length, and not a closing point.
        try #require(arc.dashes.count == 7)
        #expect(arc.dashes[6] == 0)
        #expect(arc.dashes[..<6].allSatisfy { $0 > 1 })
        #expect(abs(arc.startDeg - 30) < 1e-6)
        #expect(abs(arc.endDeg - 210) < 1e-6)

        let plain = try DrawingLoaderPDFTests.read(fixture, options: Lines.off)
        #expect(plain.recoveredDashedArcs.isEmpty)
        #expect(plain.drawing.lineTypeName(ofEntityAt: points[0]) == PDF.continuousLineType)
        #expect(drawing.entities.map { "\($0)" } == plain.drawing.entities.map { "\($0)" })
    }

    @Test("no edge is built of the point: it is one degenerate LINE in the warnings, either way")
    func edges() throws {
        let fixture = Self.page(pointAt: Self.lastEnd + Lines.gap)
        let read = try DrawingLoaderPDFTests.read(fixture)
        let point = try #require(Self.points(of: read.drawing).first)
        let result = DXFLoader.shapes(of: read.drawing)
        let drawing = try #require(result.drawing)
        let compound = try #require(result.shapes.first)
        let edges = compound.subShapes(ofType: .edge)
        // An edge for each dash and for the two whole lines, and none for the point.
        #expect(edges.count == 10)
        try #require(result.edgeSources.count == edges.count)
        #expect(!result.edgeSources.contains { $0.entityIndex == point })
        for edge in edges {
            let bounds = try #require(Edge(edge)?.bounds)
            #expect(bounds.max.x - bounds.min.x > 1)
        }
        // The eight edges of the row name entities of the recovered line, which has nine.
        let line = try #require(read.recoveredDashedLines.first)
        #expect(result.edgeSources.count { line.entities.contains($0.entityIndex) } == 8)
        // The point is said to be left out, as a LINE of no length is in any drawing.
        let degenerate = result.warnings.filter { $0.kind == .degenerate }
        try #require(degenerate.count == 1)
        #expect(degenerate[0].type == "LINE")
        #expect(degenerate[0].count == 1)
        #expect(!result.warnings.contains { $0.kind == .notBuilt })
        // The entity the warning counts has the dashed line type in the drawing.
        #expect(drawing.effectiveLineType(ofEntityAt: point) == Lines.recoveredName)

        // With the option off the edges, their sources and the warnings are the same, and only
        // the line type the drawing answers with differs.
        let plainRead = try DrawingLoaderPDFTests.read(fixture, options: Lines.off)
        let plain = DXFLoader.shapes(of: plainRead.drawing)
        let plainDrawing = try #require(plain.drawing)
        #expect(plain.shapes.first?.subShapes(ofType: .edge).count == 10)
        #expect(plain.edgeSources.map(\.entityIndex) == result.edgeSources.map(\.entityIndex))
        #expect(plain.warnings.map(\.message) == result.warnings.map(\.message))
        #expect(plainDrawing.effectiveLineType(ofEntityAt: point) == PDF.continuousLineType)
    }
}

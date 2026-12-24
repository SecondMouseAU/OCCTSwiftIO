import Foundation
import OCCTSwift
import Testing

@testable import OCCTSwiftIO

/// A dashed circle or arc that a PDF draws dash by dash, as short solid strokes with no dash
/// pattern, read through `DrawingLoader` (`Options.recoversPDFDashedLines`, on by default, which
/// governs lines, circles and arcs alike).
///
/// Each page is `PDFFixture`'s and carries no third party drawing. A dash is an open polyline of
/// chords with a vertex on the circle every 4 degrees, a path of its own, as a writer that
/// flattens its curves draws one. The circle has a radius of 40 points about (300, 400): a dash of
/// 20 degrees is 4.926 mm along it and a gap of 10 degrees 2.463 mm, which OCCTSwiftPDF names to
/// two significant figures, so the line type is `PDF_4900_2500`. A solid line and a line stroked
/// with a real dash pattern are on the page too, to show that neither is touched.
@Suite("Drawing loader: PDF dashed circles and arcs drawn as strokes")
struct DrawingLoaderPDFDashedArcTests {

    /// One point is this many millimetres.
    static let mm = DrawingLoaderPDFDashedLineTests.mm

    // The circle, in points, and a dash and the gap after it, in degrees.
    static let center = (x: 300.0, y: 400.0)
    static let radius = 40.0
    static let dash = 20.0
    static let gap = 10.0
    /// The name of that pattern, measured along the circle: 4.9 mm and 2.5 mm.
    static let recoveredName = "PDF_4900_2500"
    static let statedName = DrawingLoaderPDFDashedLineTests.statedName

    /// `count` dashes round the circle, counter-clockwise from `start` degrees, each an open
    /// polyline with a vertex every 4 degrees and a path of its own (`m l l l l l S`).
    static func strokes(_ count: Int, from start: Double = 0) -> String {
        let chords = 5
        return (0..<count).map { index -> String in
            let first = start + Double(index) * (dash + gap)
            let points = (0...chords).map { vertex -> String in
                let angle = (first + dash * Double(vertex) / Double(chords)) * .pi / 180
                let x = PDFFixture.number(center.x + radius * cos(angle))
                let y = PDFFixture.number(center.y + radius * sin(angle))
                return "\(x) \(y) \(vertex == 0 ? "m" : "l")"
            }
            return points.joined(separator: " ") + " S"
        }.joined(separator: "\n")
    }

    /// Whether `entity` is a stroke of the circle: a polyline whose vertices are all on it.
    static func isOnCircle(_ entity: DXF.Entity) -> Bool {
        guard case .polyline(let vertices, _, _, _) = entity, !vertices.isEmpty else {
            return false
        }
        return vertices.allSatisfy { vertex in
            let distance = hypot(vertex.point.x / mm - center.x, vertex.point.y / mm - center.y)
            return abs(distance - radius) < 0.01
        }
    }

    /// The line type of each stroke of the circle in `drawing`, in order.
    static func lineTypes(of drawing: DXF.Drawing) -> [String?] {
        drawing.entities.indices.filter { isOnCircle(drawing.entities[$0]) }.map {
            drawing.lineTypeName(ofEntityAt: $0)
        }
    }

    static let off = DrawingLoaderPDFDashedLineTests.off

    @Test("a circle of short solid strokes with equal gaps has the dashed line type on every one")
    func marked() throws {
        // Twelve dashes of 20 degrees and twelve gaps of 10: the whole circle.
        let fixture = DrawingLoaderPDFDashedLineTests.page(Self.strokes(12))
        let result = try DrawingLoaderPDFTests.read(fixture)
        let drawing = result.drawing
        // Every stroke is still an entity of its own, and no CIRCLE is put in their place.
        #expect(DrawingLoaderPDFTests.counts(drawing) == ["LINE": 2, "POLYLINE": 12])
        try #require(drawing.entityLineTypes.count == drawing.entities.count)
        #expect(Self.lineTypes(of: drawing) == Array(repeating: Self.recoveredName, count: 12))
        // The lines the file states are as they were.
        #expect(
            DrawingLoaderPDFDashedLineTests.lineTypes(
                of: drawing, at: DrawingLoaderPDFDashedLineTests.solidLine)
                == [PDF.continuousLineType])
        #expect(
            DrawingLoaderPDFDashedLineTests.lineTypes(
                of: drawing, at: DrawingLoaderPDFDashedLineTests.statedLine)
                == [Self.statedName])

        // The record of the name, with the pattern in millimetres as a DXF's LTYPE has it.
        #expect(
            drawing.lineTypes.map(\.name)
                == [PDF.continuousLineType, Self.statedName, Self.recoveredName])
        let record = try #require(drawing.lineType(named: Self.recoveredName))
        try #require(record.pattern.count == 2)
        #expect(abs(record.pattern[0] - 4.9) < 1e-9)
        #expect(abs(record.pattern[1] + 2.5) < 1e-9)

        // Nothing but line types differs from a read that leaves the strokes alone.
        let plain = try DrawingLoaderPDFTests.read(fixture, options: Self.off).drawing
        #expect(drawing.entities.map { "\($0)" } == plain.entities.map { "\($0)" })
        #expect(drawing.identities == plain.identities)
        #expect(drawing.identities.allSatisfy { !$0.locator.hasSuffix(":FITTED") })
    }

    @Test("the circle is listed among the dashed arcs, with its centre and radius, not the lines")
    func listed() throws {
        let result = try DrawingLoaderPDFTests.read(
            DrawingLoaderPDFDashedLineTests.page(Self.strokes(12)))
        let drawing = result.drawing
        #expect(result.recoveredDashedLines.isEmpty)
        try #require(result.recoveredDashedArcs.count == 1)
        let arc = result.recoveredDashedArcs[0]
        #expect(arc.shape == .circle)
        #expect(abs(arc.center.x - Self.center.x * Self.mm) < 1e-6)
        #expect(abs(arc.center.y - Self.center.y * Self.mm) < 1e-6)
        #expect(abs(arc.radius - Self.radius * Self.mm) < 1e-6)
        #expect(arc.sweepDeg == 360)
        #expect(arc.lineType == Self.recoveredName)
        #expect(arc.entities.count == 12)
        #expect(arc.strokes.count == 12)
        #expect(arc.dashes.count == 12)
        // Along the circle: 20 degrees of a radius of 40 points, and 10.
        let unit = Self.radius * Self.mm * .pi / 180
        for length in arc.dashes { #expect(abs(length - Self.dash * unit) < 1e-6) }
        #expect(abs(arc.gap - Self.gap * unit) < 1e-6)
        // The range is the circle's strokes and no others: the dashed line the file states is
        // not in it, though its line type is a `PDF_` name too.
        try #require(arc.entities.upperBound <= drawing.entities.count)
        for index in drawing.entities.indices {
            let isStroke = Self.isOnCircle(drawing.entities[index])
            #expect(arc.entities.contains(index) == isStroke)
            if isStroke {
                #expect(drawing.identities[index] == arc.strokes[index - arc.entities.lowerBound])
            }
        }
    }

    @Test("dashes part of the way round are listed as an arc, from the first to the last")
    func arc() throws {
        // Six dashes from 30 degrees: 30 to 50, 60 to 80 and on to 180 to 200.
        let result = try DrawingLoaderPDFTests.read(
            DrawingLoaderPDFDashedLineTests.page(Self.strokes(6, from: 30)))
        #expect(
            Self.lineTypes(of: result.drawing) == Array(repeating: Self.recoveredName, count: 6))
        #expect(result.recoveredDashedLines.isEmpty)
        try #require(result.recoveredDashedArcs.count == 1)
        let arc = result.recoveredDashedArcs[0]
        #expect(arc.shape == .arc)
        #expect(abs(arc.center.x - Self.center.x * Self.mm) < 1e-6)
        #expect(abs(arc.center.y - Self.center.y * Self.mm) < 1e-6)
        #expect(abs(arc.radius - Self.radius * Self.mm) < 1e-6)
        #expect(abs(arc.startDeg - 30) < 1e-6)
        #expect(abs(arc.endDeg - 200) < 1e-6)
        #expect(arc.entities.count == 6)
    }

    @Test("with the option off every stroke is Continuous and neither report has an entry")
    func optionOff() throws {
        let result = try DrawingLoaderPDFTests.read(
            DrawingLoaderPDFDashedLineTests.page(Self.strokes(12)), options: Self.off)
        let drawing = result.drawing
        #expect(DrawingLoaderPDFTests.counts(drawing) == ["LINE": 2, "POLYLINE": 12])
        #expect(
            Self.lineTypes(of: drawing) == Array(repeating: PDF.continuousLineType, count: 12))
        #expect(drawing.lineTypes.map(\.name) == [PDF.continuousLineType, Self.statedName])
        #expect(result.recoveredDashedArcs.isEmpty)
        #expect(result.recoveredDashedLines.isEmpty)
    }

    @Test("three dashes are not a dashed arc, and four are")
    func tooFew() throws {
        let three = try DrawingLoaderPDFTests.read(
            DrawingLoaderPDFDashedLineTests.page(Self.strokes(3)))
        #expect(DrawingLoaderPDFTests.counts(three.drawing) == ["LINE": 2, "POLYLINE": 3])
        #expect(
            Self.lineTypes(of: three.drawing)
                == Array(repeating: PDF.continuousLineType, count: 3))
        #expect(three.recoveredDashedArcs.isEmpty)
        #expect(three.recoveredDashedLines.isEmpty)
        #expect(three.drawing.lineType(named: Self.recoveredName) == nil)
        // One dash more, and nothing else changed, is taken: the count is what kept the three.
        let four = try DrawingLoaderPDFTests.read(
            DrawingLoaderPDFDashedLineTests.page(Self.strokes(4)))
        #expect(Self.lineTypes(of: four.drawing) == Array(repeating: Self.recoveredName, count: 4))
        #expect(four.recoveredDashedArcs.count == 1)
    }

    @Test("no PDF of the fixtures has a circle or an arc recovered")
    func fixtures() throws {
        #expect(DrawingLoaderPDFDashedLineTests.fixturePDFs.count == 10)
        for url in DrawingLoaderPDFDashedLineTests.fixturePDFs {
            // Marking changes the line types of the listed entities alone, so none is no change.
            let result = try DrawingLoader.read(from: url)
            #expect(result.recoveredDashedArcs.isEmpty, "\(url.lastPathComponent)")
        }
    }

    @Test("a straight row of strokes is listed among the dashed lines, not the arcs")
    func straightRow() throws {
        let result = try DrawingLoaderPDFTests.read(
            DrawingLoaderPDFDashedLineTests.page(DrawingLoaderPDFDashedLineTests.strokes(8)))
        #expect(result.recoveredDashedLines.count == 1)
        #expect(result.recoveredDashedArcs.isEmpty)
    }

    @Test("a dashed line and a dashed circle on one page are each in their own list")
    func both() throws {
        let content = [DrawingLoaderPDFDashedLineTests.strokes(8), Self.strokes(12)]
            .joined(separator: "\n")
        let result = try DrawingLoaderPDFTests.read(DrawingLoaderPDFDashedLineTests.page(content))
        let drawing = result.drawing
        try #require(result.recoveredDashedLines.count == 1)
        try #require(result.recoveredDashedArcs.count == 1)
        let line = result.recoveredDashedLines[0].entities
        let arc = result.recoveredDashedArcs[0].entities
        #expect(line.count == 8)
        #expect(arc.count == 12)
        // No entity is in both, the arc's are the strokes of the circle and no others, and a
        // name the file does not state is on an entity of one list or the other.
        for index in drawing.entities.indices {
            #expect(!(line.contains(index) && arc.contains(index)))
            #expect(arc.contains(index) == Self.isOnCircle(drawing.entities[index]))
            let name = drawing.lineTypeName(ofEntityAt: index)
            let isStated = name == PDF.continuousLineType || name == Self.statedName
            #expect((line.contains(index) || arc.contains(index)) == !isStated)
        }
        // Each list is what the page with its row alone gives, where the row comes first.
        let alone = try DrawingLoaderPDFTests.read(
            DrawingLoaderPDFDashedLineTests.page(DrawingLoaderPDFDashedLineTests.strokes(8)))
        #expect(result.recoveredDashedLines == alone.recoveredDashedLines)
    }
}

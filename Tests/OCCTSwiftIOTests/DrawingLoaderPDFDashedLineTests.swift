import Foundation
import OCCTSwift
import Testing

@testable import OCCTSwiftIO

/// A dashed line that a PDF draws dash by dash, as short solid strokes with no dash pattern, read
/// through `DrawingLoader` (`Options.recoversPDFDashedLines`, on by default).
///
/// Each page is `PDFFixture`'s and carries no third party drawing. A row is strokes of 6 points
/// with 3 points between them along one height, each a path of its own (`m l S`), which is 2.117 mm
/// drawn and 1.058 mm skipped. OCCTSwiftPDF names the pattern to two significant figures, so the
/// line type is `PDF_2100_1100`. A solid line and a line stroked with a real dash pattern are on
/// the page too, to show that neither is touched.
@Suite("Drawing loader: PDF dashed lines drawn as strokes")
struct DrawingLoaderPDFDashedLineTests {

    /// One point is this many millimetres.
    static let mm = 25.4 / 72

    // A dash and the gap after it, in points.
    static let dash = 6.0
    static let gap = 3.0
    /// The name of that pattern, measured from the strokes: 2.1 mm and 1.1 mm.
    static let recoveredName = "PDF_2100_1100"
    /// The name of the pattern `[3 2] 0 d`, which the file states.
    static let statedName = "PDF_1058_706"

    // Heights on the page, in points.
    static let row = 300.0
    static let solidLine = 100.0
    static let statedLine = 150.0

    /// `count` strokes of `dash` points along the height `y`, from x = 100, with `gaps[i]` points
    /// after the i-th (the last of `gaps` is repeated), each a path of its own.
    static func strokes(_ count: Int, y: Double = row, gaps: [Double] = [gap]) -> String {
        var x = 100.0
        var out: [String] = []
        for index in 0..<count {
            out.append(PDFFixture.line((x, y), (x + dash, y)))
            x += dash + gaps[min(index, gaps.count - 1)]
        }
        return out.joined(separator: "\n")
    }

    /// A page with a solid line, a line with a stated dash pattern, and `row`.
    static func page(_ row: String) -> PDFFixture {
        PDFFixture(pages: [
            [
                PDFFixture.line((100, solidLine), (400, solidLine)),
                PDFFixture.dashed(
                    PDFFixture.line((100, statedLine), (400, statedLine)), on: 3, off: 2),
                row,
            ].joined(separator: "\n")
        ])
    }

    /// The line type of each entity of `drawing` that lies at the height `y`, in points.
    static func lineTypes(of drawing: DXF.Drawing, at y: Double) -> [String?] {
        drawing.entities.indices.compactMap { index -> String?? in
            guard case .line(let start, _, _, _) = drawing.entities[index],
                abs(start.y / mm - y) < 0.01
            else { return nil }
            return .some(drawing.lineTypeName(ofEntityAt: index))
        }
    }

    static let off = DrawingLoader.Options(recoversPDFDashedLines: false)

    @Test("a row of short solid strokes with equal gaps has the dashed line type on every stroke")
    func marked() throws {
        let fixture = Self.page(Self.strokes(8))
        let result = try DrawingLoaderPDFTests.read(fixture)
        let drawing = result.drawing
        // Every stroke is still an entity of its own: eight, and the two whole lines.
        #expect(DrawingLoaderPDFTests.counts(drawing) == ["LINE": 10])
        try #require(drawing.entityLineTypes.count == drawing.entities.count)
        #expect(
            Self.lineTypes(of: drawing, at: Self.row)
                == Array(repeating: Self.recoveredName, count: 8))
        // The lines the file states are as they were.
        #expect(Self.lineTypes(of: drawing, at: Self.solidLine) == [PDF.continuousLineType])
        #expect(Self.lineTypes(of: drawing, at: Self.statedLine) == [Self.statedName])

        // The record of the name, with the pattern in millimetres as a DXF's LTYPE has it.
        #expect(
            drawing.lineTypes.map(\.name)
                == [PDF.continuousLineType, Self.statedName, Self.recoveredName])
        let record = try #require(drawing.lineType(named: Self.recoveredName))
        try #require(record.pattern.count == 2)
        #expect(abs(record.pattern[0] - 2.1) < 1e-9)
        #expect(abs(record.pattern[1] + 1.1) < 1e-9)
        #expect(!record.isContinuous)

        // Nothing but line types differs from a read that leaves the strokes alone.
        let plain = try DrawingLoaderPDFTests.read(fixture, options: Self.off).drawing
        #expect(drawing.entities.map { "\($0)" } == plain.entities.map { "\($0)" })
        #expect(drawing.identities == plain.identities)
        #expect(drawing.identities.allSatisfy { !$0.locator.hasSuffix(":FITTED") })
    }

    @Test("each recovered line is listed, so a stated line type is told from an inferred one")
    func listed() throws {
        let result = try DrawingLoaderPDFTests.read(Self.page(Self.strokes(8)))
        let drawing = result.drawing
        try #require(result.recoveredDashedLines.count == 1)
        let line = result.recoveredDashedLines[0]
        #expect(line.lineType == Self.recoveredName)
        #expect(line.entities.count == 8)
        #expect(line.strokes.count == 8)
        #expect(line.dashes.count == 8)
        for length in line.dashes { #expect(abs(length - Self.dash * Self.mm) < 1e-6) }
        #expect(abs(line.gap - Self.gap * Self.mm) < 1e-6)
        #expect(abs(line.start.x - 100 * Self.mm) < 1e-6)
        #expect(abs(line.end.x - (100 + 8 * Self.dash + 7 * Self.gap) * Self.mm) < 1e-6)
        // The range is the row's entities and no others: the dashed line the file states is not
        // in it, though its line type is a `PDF_` name too.
        try #require(line.entities.upperBound <= drawing.entities.count)
        for index in drawing.entities.indices {
            guard case .line(let start, _, _, _) = drawing.entities[index] else { continue }
            let isRow = abs(start.y / Self.mm - Self.row) < 0.01
            #expect(line.entities.contains(index) == isRow)
            if isRow {
                #expect(drawing.identities[index] == line.strokes[index - line.entities.lowerBound])
            }
        }
    }

    @Test("with the option off every stroke is Continuous and no line is listed")
    func optionOff() throws {
        let result = try DrawingLoaderPDFTests.read(Self.page(Self.strokes(8)), options: Self.off)
        let drawing = result.drawing
        #expect(DrawingLoaderPDFTests.counts(drawing) == ["LINE": 10])
        #expect(
            Self.lineTypes(of: drawing, at: Self.row)
                == Array(repeating: PDF.continuousLineType, count: 8))
        #expect(drawing.lineTypes.map(\.name) == [PDF.continuousLineType, Self.statedName])
        #expect(result.recoveredDashedLines.isEmpty)
        // The option is on unless it is turned off.
        #expect(DrawingLoader.Options().recoversPDFDashedLines)
    }

    @Test("two strokes are not a dashed line, and three are")
    func tooFew() throws {
        let two = try DrawingLoaderPDFTests.read(Self.page(Self.strokes(2)))
        #expect(
            Self.lineTypes(of: two.drawing, at: Self.row)
                == Array(repeating: PDF.continuousLineType, count: 2))
        #expect(two.recoveredDashedLines.isEmpty)
        #expect(two.drawing.lineType(named: Self.recoveredName) == nil)
        // One stroke more, and nothing else changed, is taken: the count is what kept the two.
        let three = try DrawingLoaderPDFTests.read(Self.page(Self.strokes(3)))
        #expect(
            Self.lineTypes(of: three.drawing, at: Self.row)
                == Array(repeating: Self.recoveredName, count: 3))
    }

    @Test("strokes with unequal gaps between them stay Continuous")
    func unequalGaps() throws {
        // Eight strokes as in the row that is taken, but no two gaps the same: 2 to 5.5 points.
        let gaps = [2.0, 4.5, 3.0, 5.5, 2.5, 5.0, 3.5]
        let result = try DrawingLoaderPDFTests.read(Self.page(Self.strokes(8, gaps: gaps)))
        #expect(DrawingLoaderPDFTests.counts(result.drawing) == ["LINE": 10])
        #expect(
            Self.lineTypes(of: result.drawing, at: Self.row)
                == Array(repeating: PDF.continuousLineType, count: 8))
        #expect(result.recoveredDashedLines.isEmpty)
        #expect(
            result.drawing.lineTypes.map(\.name) == [PDF.continuousLineType, Self.statedName])
    }

    /// The PDFs this repository keeps: the bracket and the nine of `Fixtures/Pairs`.
    static var fixturePDFs: [URL] {
        [DrawingLoaderPDFTests.bracketPDF] + SyntheticPairEdgeTests.cases.map(\.pair.pdf)
    }

    @Test("no PDF of the fixtures has a line recovered, so none reads otherwise than it did")
    func fixtures() throws {
        #expect(Self.fixturePDFs.count == 10)
        for url in Self.fixturePDFs {
            // Marking changes the line types of the listed lines alone, so no line is no change.
            let result = try DrawingLoader.read(from: url)
            #expect(result.recoveredDashedLines.isEmpty, "\(url.lastPathComponent)")
        }
    }

    @Test("the edge of each marked stroke names an entity with the dashed line type")
    func edges() throws {
        let read = try DrawingLoaderPDFTests.read(Self.page(Self.strokes(8)))
        let result = DXFLoader.shapes(of: read.drawing)
        let drawing = try #require(result.drawing)
        let compound = try #require(result.shapes.first)
        let edges = compound.subShapes(ofType: .edge)
        // An edge for each stroke, and for the two whole lines: no stroke is joined to another.
        #expect(edges.count == 10)
        try #require(result.edgeSources.count == edges.count)

        var byType: [String: [Int]] = [:]
        for (edge, source) in zip(edges, result.edgeSources) {
            let name = drawing.effectiveLineType(ofEntityAt: source.entityIndex)
            let bounds = try #require(Edge(edge)?.bounds)
            byType[name, default: []].append(Int((bounds.min.y / Self.mm).rounded()))
            // An edge of the row is one dash long.
            if name == Self.recoveredName {
                #expect(abs(bounds.max.x - bounds.min.x - Self.dash * Self.mm) < 1e-6)
                #expect(
                    read.recoveredDashedLines.contains { $0.entities.contains(source.entityIndex) })
            }
        }
        #expect(
            byType == [
                PDF.continuousLineType: [Int(Self.solidLine)],
                Self.statedName: [Int(Self.statedLine)],
                Self.recoveredName: Array(repeating: Int(Self.row), count: 8),
            ])
        // With the option off the same edges come out, and those of the row are solid.
        let plain = DXFLoader.shapes(
            of: try DrawingLoaderPDFTests.read(Self.page(Self.strokes(8)), options: Self.off)
                .drawing)
        let plainDrawing = try #require(plain.drawing)
        #expect(plain.edgeSources.count == 10)
        #expect(
            plain.edgeSources.count {
                plainDrawing.effectiveLineType(ofEntityAt: $0.entityIndex)
                    == PDF.continuousLineType
            } == 9)
    }
}

import Foundation
import OCCTSwift
import Testing

@testable import OCCTSwiftIO

/// From a PDF page to the BRep edges of its dashed strokes (#143).
///
/// `ShapeLoader` has no PDF, so the drawing `DrawingLoader` reads is passed to
/// `DXFLoader.shapes(of:)`, and each edge's source names its entity, whose line type the drawing
/// has. The page is `PDFFixture`'s: a line and a circle stroked solid, and a line and a circle
/// stroked `[3 2] 0 d`, each at a height of its own.
@Suite("Edge sources of a PDF's drawing")
struct PDFEdgeSourceTests {

    /// One point is this many millimetres.
    static let mm = 25.4 / 72

    // Heights on the page, in points: a line's, and the lowest point of a circle of radius 40.
    static let solidLine = 100.0
    static let dashedLine = 150.0
    static let solidCircle = 200.0
    static let dashedCircle = 400.0

    static var page: String {
        [
            PDFFixture.line((100, solidLine), (400, solidLine)),
            PDFFixture.dashed(PDFFixture.line((100, dashedLine), (400, dashedLine)), on: 3, off: 2),
            PDFFixture.circle(center: (300, solidCircle + 40), radius: 40),
            PDFFixture.dashed(
                PDFFixture.circle(center: (600, dashedCircle + 40), radius: 40), on: 3, off: 2),
        ].joined(separator: "\n")
    }

    @Test("a caller picks the edges of dashed strokes out of a PDF page's compound")
    func dashedEdges() throws {
        let read = try DrawingLoaderPDFTests.read(PDFFixture(pages: [Self.page]))
        let result = DXFLoader.shapes(of: read.drawing)
        let drawing = try #require(result.drawing)
        let compound = try #require(result.shapes.first)
        let edges = compound.subShapes(ofType: .edge)
        #expect(edges.count == 4)
        #expect(result.edgeSources.count == edges.count)

        // What a caller writes.
        var dashed: [Shape] = []
        var solid: [Shape] = []
        for (edge, source) in zip(edges, result.edgeSources) {
            let name = drawing.effectiveLineType(ofEntityAt: source.entityIndex)
            if drawing.lineType(named: name)?.isContinuous ?? true {
                solid.append(edge)
            } else {
                #expect(name == "PDF_1058_706")
                dashed.append(edge)
            }
        }
        /// The lowest point of each edge, in whole points on the page.
        func heights(_ shapes: [Shape]) -> [Int] {
            shapes.compactMap { Edge($0)?.bounds }.map { Int(($0.min.y / Self.mm).rounded()) }
                .sorted()
        }
        #expect(heights(solid) == [Int(Self.solidLine), Int(Self.solidCircle)])
        #expect(heights(dashed) == [Int(Self.dashedLine), Int(Self.dashedCircle)])
        // A line and a circle each way: the circle is one edge, recovered from four curves.
        #expect(dashed.compactMap { Edge($0) }.count { $0.isCircle } == 1)
        #expect(solid.compactMap { Edge($0) }.count { $0.isCircle } == 1)
    }
}

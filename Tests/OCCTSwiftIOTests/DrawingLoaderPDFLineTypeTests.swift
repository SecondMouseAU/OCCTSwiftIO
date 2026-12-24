import Foundation
import Testing

@testable import OCCTSwiftIO

/// The line type `DrawingLoader` gives each entity of a PDF (#143, the entities only).
///
/// One hand-made page (`PDFFixture`, no third party drawing) has a line and a circle stroked
/// solid, and a line and a circle stroked with the dash pattern `[3 2] 0 d`. The drawing says
/// `Continuous` for the solid two and one `PDF_` name for the dashed two, in `entityLineTypes`,
/// index for index with `entities`, and `lineTypes` has the record of that name with the pattern
/// in millimetres on the sheet. The circles are there because a circle of a PDF is recovered from
/// its Bezier curves, which is another path through the reader than a line's. A text on the page
/// has no line type.
///
/// A second pattern, `[6 1.5] 0 d`, is set with no `q` and `Q` round it, stays on for the next
/// line and is taken off with `[] 0 d`, so two patterns have two names and a dash lasts until
/// the page changes it.
///
/// The BRep edges made of a PDF's drawing carry no line type; that half of #143 is not tested
/// here.
@Suite("Drawing loader: PDF line types")
struct DrawingLoaderPDFLineTypeTests {

    /// One point is this many millimetres.
    static let mm = 25.4 / 72

    // The dash pattern, in points: 3 drawn and 2 skipped, which is 1.058 mm and 0.706 mm.
    static let drawn = 3.0
    static let skipped = 2.0

    /// The name of that pattern: its two lengths in whole micrometres.
    static let dashedName = "PDF_1058_706"

    // The second pattern, in points: 6 drawn and 1.5 skipped, which is 2.117 mm and 0.529 mm.
    static let longDrawn = 6.0
    static let longSkipped = 1.5
    static let longName = "PDF_2117_529"

    // What is on the page, in points. No two are at the same height, so each is told by its y.
    static let solidLine = 100.0
    static let dashedLine = 150.0
    static let solidCircle = 250.0
    static let dashedCircle = 450.0
    // Two lines under the second pattern, and one after it is taken off.
    static let longLine = 550.0
    static let stillLongLine = 570.0
    static let solidAgainLine = 590.0

    static func page(isDashed: Bool = true) -> String {
        let line = PDFFixture.line((100, dashedLine), (400, dashedLine))
        let circle = PDFFixture.circle(center: (600, dashedCircle), radius: 60)
        return [
            PDFFixture.line((100, solidLine), (400, solidLine)),
            isDashed ? PDFFixture.dashed(line, on: drawn, off: skipped) : line,
            PDFFixture.circle(center: (300, solidCircle), radius: 60),
            isDashed ? PDFFixture.dashed(circle, on: drawn, off: skipped) : circle,
            PDFFixture.text("NOTE", 100, 500),
            isDashed ? "[\(longDrawn) \(longSkipped)] 0 d" : "",
            PDFFixture.line((100, longLine), (400, longLine)),
            PDFFixture.line((100, stillLongLine), (400, stillLongLine)),
            isDashed ? "[] 0 d" : "",
            PDFFixture.line((100, solidAgainLine), (400, solidAgainLine)),
        ].joined(separator: "\n")
    }

    /// The line type written on each entity of `drawing`, by what the entity is and its height on
    /// the page in points: `LINE 100` for the solid line.
    static func lineTypes(of drawing: DXF.Drawing) -> [String: String?] {
        var out: [String: String?] = [:]
        for (index, entity) in drawing.entities.enumerated() {
            let y: Double
            switch entity {
            case .line(let start, _, _, _): y = start.y
            case .circle(let center, _, _, _): y = center.y
            default: continue
            }
            let height = Int((y / mm).rounded())
            out["\(entity.typeName) \(height)"] = .some(drawing.lineTypeName(ofEntityAt: index))
        }
        return out
    }

    @Test("a solid stroke is Continuous and a dashed one has the name of its pattern")
    func namesOnEntities() throws {
        let drawing = try DrawingLoaderPDFTests.read(PDFFixture(pages: [Self.page()])).drawing
        #expect(DrawingLoaderPDFTests.counts(drawing) == ["LINE": 5, "CIRCLE": 2, "TEXT": 1])
        try #require(drawing.entityLineTypes.count == drawing.entities.count)
        #expect(
            Self.lineTypes(of: drawing) == [
                "LINE 100": PDF.continuousLineType,
                "LINE 150": Self.dashedName,
                "CIRCLE 250": PDF.continuousLineType,
                "CIRCLE 450": Self.dashedName,
                "LINE 550": Self.longName,
                "LINE 570": Self.longName,
                "LINE 590": PDF.continuousLineType,
            ])
        // A text is not stroked, so it has no line type of its own.
        for (index, entity) in drawing.entities.enumerated() where entity.typeName == "TEXT" {
            #expect(drawing.lineTypeName(ofEntityAt: index) == nil)
        }
        // The name is the one OCCTSwiftPDF makes of the pattern in millimetres, and `Continuous`
        // is spelt as a DXF's own table spells it.
        #expect(
            PDF.lineTypeName(ofDash: [Self.drawn * Self.mm, Self.skipped * Self.mm])
                == Self.dashedName)
        #expect(
            PDF.lineTypeName(ofDash: [Self.longDrawn * Self.mm, Self.longSkipped * Self.mm])
                == Self.longName)
        #expect(PDF.continuousLineType == "Continuous")
    }

    @Test("the drawing has a record for each line type its entities name")
    func records() throws {
        let drawing = try DrawingLoaderPDFTests.read(PDFFixture(pages: [Self.page()])).drawing
        #expect(
            drawing.lineTypes.map(\.name)
                == [PDF.continuousLineType, Self.dashedName, Self.longName])
        for case let name? in drawing.entityLineTypes {
            #expect(drawing.lineType(named: name) != nil, "no record for \(name)")
        }
        let solid = try #require(drawing.lineType(named: PDF.continuousLineType))
        #expect(solid.pattern.isEmpty)
        // A DXF pattern: the dash is positive and the gap negative, in millimetres.
        let dashed = try #require(drawing.lineType(named: Self.dashedName))
        try #require(dashed.pattern.count == 2)
        #expect(abs(dashed.pattern[0] - 1.058) < 1e-9)
        #expect(abs(dashed.pattern[1] + 0.706) < 1e-9)
        #expect(abs(dashed.patternLength - 1.764) < 1e-9)
        let long = try #require(drawing.lineType(named: Self.longName))
        try #require(long.pattern.count == 2)
        #expect(abs(long.pattern[0] - 2.117) < 1e-9)
        #expect(abs(long.pattern[1] + 0.529) < 1e-9)
    }

    @Test("with no dash on the page every stroke is Continuous and there is one record")
    func solidPage() throws {
        let fixture = PDFFixture(pages: [Self.page(isDashed: false)])
        let drawing = try DrawingLoaderPDFTests.read(fixture).drawing
        #expect(DrawingLoaderPDFTests.counts(drawing) == ["LINE": 5, "CIRCLE": 2, "TEXT": 1])
        try #require(drawing.entityLineTypes.count == drawing.entities.count)
        for (entity, name) in zip(drawing.entities, drawing.entityLineTypes) {
            #expect(name == (entity.typeName == "TEXT" ? nil : PDF.continuousLineType))
        }
        #expect(drawing.lineTypes.map(\.name) == [PDF.continuousLineType])
    }
}

import CoreGraphics
import CoreText
import Foundation
import Testing

@testable import OCCTSwiftIO

#if canImport(CryptoKit)
    import CryptoKit
#endif

/// `DrawingLoader` on vector PDF (#83).
///
/// `Fixtures/Drawing/bracket.pdf` and `bracket.dxf` are one made-up part, in millimetres: an outline
/// of four lines, a closed slot, an open polyline, a hole, two dashed centre lines and a label, each
/// on its layer. Every other PDF here is built by `PDFFixture` or by CoreGraphics.
@Suite("Drawing loader: PDF")
struct DrawingLoaderPDFTests {

    static var bracketPDF: URL {
        DrawingLoaderTests.fixtures.appendingPathComponent("Drawing/bracket.pdf")
    }
    static var bracketDXF: URL {
        DrawingLoaderTests.fixtures.appendingPathComponent("Drawing/bracket.dxf")
    }

    static func read(
        _ fixture: PDFFixture, options: DrawingLoader.Options = .init()
    ) throws -> DrawingResult {
        let url = try DrawingLoaderTests.temporaryFile("test.pdf", fixture.data())
        return try DrawingLoader.read(from: url, options: options)
    }

    static func counts(_ drawing: DXF.Drawing) -> [String: Int] {
        drawing.entities.reduce(into: [:]) { $0[$1.typeName, default: 0] += 1 }
    }

    /// The straight geometry and text of a drawing, to 0.001 mm, with the layer of each, in any
    /// order.
    static func straight(_ drawing: DXF.Drawing) -> [String] {
        func f(_ p: DXF.Point) -> String { String(format: "(%.3f %.3f)", p.x, p.y) }
        var out: [String] = []
        for entity in drawing.entities {
            switch entity {
            case .line(let a, let b, let layer, _):
                out.append("\(layer) line \([f(a), f(b)].sorted())")
            case .polyline(let vertices, let closed, let layer, _):
                out.append("\(layer) polyline \(closed) \(vertices.map { f($0.point) })")
            case .text(let at, let height, _, let string, let layer, _):
                out.append(
                    "\(layer) text \(string) \(f(at)) \(String(format: "%.3f", height))")
            default:
                break
            }
        }
        return out.sorted()
    }

    static func splines(_ drawing: DXF.Drawing) -> [DXF.Spline] {
        drawing.entities.compactMap {
            if case .spline(let spline) = $0 { return spline }
            return nil
        }
    }

    // MARK: format

    @Test("a PDF is told by its bytes, also one that would pass for a DXF")
    func sniffing() throws {
        let pdf = try Data(contentsOf: Self.bracketPDF)
        #expect(DrawingFormat.sniff(pdf) == .pdf)
        #expect(DrawingFormat.sniff(pdf, fileExtension: "dxf") == .pdf)
        // `%%EOF` and the word HEADER in the first 4096 bytes are all the DXF test asks for.
        let words = PDFFixture(pages: [PDFFixture.text("SECTION HEADER ENTITIES", 100, 100)]).data()
        #expect(DrawingFormat.sniff(words) == .pdf)
        #expect(DrawingFormat.sniff(Data("not a drawing".utf8), fileExtension: "PDF") == .pdf)
        // `%PDF-` with no version after it is not a header.
        #expect(DrawingFormat.sniff(Data("the %PDF- header".utf8)) == nil)
    }

    @Test("a PDF with bytes before its header is read, as readers allow")
    func leadingBytes() throws {
        let pdf = Data([0xEF, 0xBB, 0xBF, 0x0A]) + PDFFixture(pages: [Self.line]).data()
        #expect(DrawingFormat.sniff(pdf) == .pdf)
        let url = try DrawingLoaderTests.temporaryFile("wrapped", pdf)
        let result = try DrawingLoader.read(from: url)
        #expect(result.source.format == .pdf)
        #expect(result.source.version == "1.7")
        #expect(Self.counts(result.drawing) == ["LINE": 1])
        // The same behind words that pass for a DXF: the name `.pdf` decides.
        let words = PDFFixture(pages: [PDFFixture.text("SECTION HEADER ENTITIES", 100, 100)])
        let wrapped = Data("\n".utf8) + words.data()
        #expect(DrawingFormat.sniff(wrapped, fileExtension: "pdf") == .pdf)
    }

    @Test("a DXF that mentions a PDF header is still a DXF")
    func dxfMentioningPDF() throws {
        let dxf = Data("999\nfrom a %PDF-1.4 file\n".utf8) + (try Data(contentsOf: Self.bracketDXF))
        #expect(DrawingFormat.sniff(dxf) == .dxf)
        #expect(DrawingFormat.sniff(dxf, fileExtension: "dxf") == .dxf)
    }

    @Test("a DXF named .pdf is read as a DXF")
    func dxfNamedPDF() throws {
        let url = try DrawingLoaderTests.temporaryFile(
            "bracket.pdf", try Data(contentsOf: Self.bracketDXF))
        let result = try DrawingLoader.read(from: url)
        #expect(result.source.format == .dxf)
        #expect(result.source.page == nil)
        #expect(result.source.pageCount == nil)
    }

    // MARK: a vector page

    @Test("a vector PDF is read with its source record and says it is at the size of the sheet")
    func source() throws {
        let result = try DrawingLoader.read(from: Self.bracketPDF)
        #expect(result.source.fileName == "bracket.pdf")
        #expect(result.source.format == .pdf)
        #expect(result.source.version == "1.7")
        #expect(result.source.page == 1)
        #expect(result.source.pageCount == 1)
        #if canImport(CryptoKit)
            let expected = SHA256.hash(data: try Data(contentsOf: Self.bracketPDF))
                .map { String(format: "%02x", $0) }.joined()
            #expect(result.source.sha256 == expected)
        #endif
        #expect(result.drawing.insUnits == 4)
        #expect(result.drawing.identities.count == result.drawing.entities.count)
        #expect(Set(result.drawing.identities).count == result.drawing.entities.count)
        #expect(result.drawing.identities.allSatisfy { $0.id.hasPrefix("p1:op") })
        #expect(result.warnings.map(\.kind) == [.scaleNotStated])
        #expect(result.rebuiltDimensions.isEmpty)
        #expect(result.unexplainedDimensionValues.isEmpty)
        #expect(result.layerGroupScales.isEmpty)
        #expect(result.inferredScales.isEmpty)
        #expect(result.inferredScale == nil)
    }

    @Test("a vector PDF has the entities of the DXF of the same part")
    func pairedDXF() throws {
        let pdf = try DrawingLoader.read(from: Self.bracketPDF).drawing
        let dxf = try DrawingLoader.read(from: Self.bracketDXF).drawing
        #expect(Self.counts(dxf) == ["LINE": 6, "POLYLINE": 2, "CIRCLE": 1, "TEXT": 1])
        // A PDF has no circle: the hole is the four Bezier curves it was drawn with, and
        // OCCTSwiftPDF's recovery gives them back as the circle they are, so the two drawings
        // hold the same entities.
        #expect(Self.counts(pdf) == Self.counts(dxf))
        // The same places, to 0.001 mm, on the same layers.
        #expect(Self.straight(pdf) == Self.straight(dxf))

        func holes(_ drawing: DXF.Drawing) -> [(center: DXF.Point, radius: Double, layer: String)] {
            drawing.entities.compactMap {
                if case .circle(let center, let radius, let layer, _) = $0 {
                    return (center, radius, layer)
                }
                return nil
            }
        }
        let hole = try #require(holes(dxf).first)
        let found = try #require(holes(pdf).first)
        #expect(found.layer == hole.layer)
        #expect(hypot(found.center.x - hole.center.x, found.center.y - hole.center.y) < 0.001)
        // Four Bezier curves are a circle to 0.027% of its radius, and the fit takes the mean.
        #expect(abs(found.radius - hole.radius) < Self.bezierCircle * hole.radius)
        #expect(Self.splines(pdf).isEmpty)
    }

    @Test("a PDF that CoreGraphics writes of the same part has the same entities")
    func coreGraphicsWriter() throws {
        let url = try DrawingLoaderTests.temporaryFile("coregraphics.pdf", Data())
        var page = CGRect(x: 0, y: 0, width: 297 * 72 / 25.4, height: 210 * 72 / 25.4)
        let context = try #require(CGContext(url as CFURL, mediaBox: &page, nil))
        context.beginPDFPage(nil)
        context.scaleBy(x: 72 / 25.4, y: 72 / 25.4)
        context.setLineWidth(0.25)
        func stroke(_ points: [(Double, Double)]) {
            context.addLines(between: points.map { CGPoint(x: $0.0, y: $0.1) })
            context.strokePath()
        }
        stroke([(40, 40), (160, 40)])
        stroke([(160, 40), (160, 110)])
        stroke([(160, 110), (40, 110)])
        stroke([(40, 110), (40, 40)])
        context.stroke(CGRect(x: 60, y: 60, width: 30, height: 12))
        stroke([(100, 90), (120, 100), (140, 90)])
        context.strokeEllipse(in: CGRect(x: 122, y: 57, width: 16, height: 16))
        context.setLineDash(phase: 0, lengths: [4, 1])
        stroke([(117, 65), (143, 65)])
        stroke([(130, 52), (130, 78)])
        let font = CTFontCreateWithName("Helvetica" as CFString, 5, nil)
        let attributes = [kCTFontAttributeName: font] as CFDictionary
        let label = try #require(
            CFAttributedStringCreate(nil, "BRACKET" as CFString, attributes))
        context.textPosition = CGPoint(x: 40, y: 30)
        CTLineDraw(CTLineCreateWithAttributedString(label), context)
        context.endPDFPage()
        context.closePDF()

        let result = try DrawingLoader.read(from: url)
        #expect(Self.counts(result.drawing) == ["LINE": 6, "POLYLINE": 2, "CIRCLE": 1, "TEXT": 1])
        // CoreGraphics' PDF has no layers, so the layer names are left out of the comparison.
        func withoutLayers(_ drawing: DXF.Drawing) -> [String] {
            Self.straight(drawing).map { String($0.drop { $0 != " " }) }.sorted()
        }
        let dxf = try DrawingLoader.read(from: Self.bracketDXF).drawing
        #expect(withoutLayers(result.drawing) == withoutLayers(dxf))
    }

    // MARK: circles and arcs of curves

    /// One point is this many millimetres.
    private static let mm = 25.4 / 72

    /// How far, as a fraction of its radius, a circle of Bezier curves lies from the circle: the
    /// curves of a quarter turn are out by 0.027% at most.
    private static let bezierCircle = 3e-4

    @Test("a circle drawn as four Bezier curves is one CIRCLE, not four splines")
    func circleOfCurves() throws {
        let result = try Self.read(
            PDFFixture(pages: [PDFFixture.circle(center: (300, 300), radius: 40)]))
        #expect(Self.counts(result.drawing) == ["CIRCLE": 1])
        guard case .circle(let center, let radius, _, _)? = result.drawing.entities.first else {
            Issue.record("no circle")
            return
        }
        #expect(abs(center.x - 300 * Self.mm) < 0.001)
        #expect(abs(center.y - 300 * Self.mm) < 0.001)
        #expect(abs(radius - 40 * Self.mm) < Self.bezierCircle * 40 * Self.mm)
        // OCCTSwiftPDF marks what it recovered: a fit, not a circle the page drew.
        #expect(!result.drawing.identities.isEmpty)
        #expect(result.drawing.identities.allSatisfy { $0.id.hasSuffix(":FITTED") })
        #expect(result.warnings.map(\.kind) == [.scaleNotStated])
    }

    @Test("half a circle of two Bezier curves is one ARC")
    func arcOfCurves() throws {
        let result = try Self.read(
            PDFFixture(pages: [PDFFixture.halfCircle(center: (300, 300), radius: 40)]))
        #expect(Self.counts(result.drawing) == ["ARC": 1])
        guard
            case .arc(let center, let radius, let start, let end, _, _)? =
                result.drawing.entities.first
        else {
            Issue.record("no arc")
            return
        }
        #expect(abs(center.x - 300 * Self.mm) < 0.001)
        #expect(abs(center.y - 300 * Self.mm) < 0.001)
        #expect(abs(radius - 40 * Self.mm) < Self.bezierCircle * 40 * Self.mm)
        // The upper half, counter-clockwise from 0 to 180 degrees.
        #expect(abs(start) < 0.01 || abs(start - 360) < 0.01)
        #expect(abs(end - 180) < 0.01)
    }

    @Test("a curve that is no part of a circle stays a spline")
    func curveStaysSpline() throws {
        let result = try Self.read(
            PDFFixture(pages: [PDFFixture.sCurve(from: (100, 300), to: (400, 300))]))
        #expect(Self.counts(result.drawing) == ["SPLINE": 1])
        #expect(!result.drawing.identities.isEmpty)
        #expect(result.drawing.identities.allSatisfy { !$0.id.hasSuffix(":FITTED") })
    }

    // MARK: scans

    static let scans: [(String, String)] = [
        ("a bitmap over the page", PDFFixture.image()),
        (
            "a bitmap with an invisible OCR text layer",
            PDFFixture.image() + "\n"
                + PDFFixture.text("R 25", 100, 100, invisible: true)
        ),
        ("a bitmap in the content stream", PDFFixture.inlineImage),
        (
            "a bitmap over the page and a few lines",
            PDFFixture.image() + "\n" + PDFFixture.line((10, 10), (800, 10))
        ),
        (
            "a bitmap over a white page fill",
            "1 g 0 0 842 595 re f\n" + PDFFixture.image()
        ),
        ("a bitmap over 40% of an empty page", PDFFixture.image(width: 842, height: 238)),
        (
            "a bitmap over 40% of the page with an invisible OCR text layer",
            PDFFixture.image(width: 842, height: 238) + "\n"
                + PDFFixture.text("R 25", 100, 100, invisible: true)
        ),
        (
            "a bitmap with many filled segments and an invisible OCR text layer",
            PDFFixture.image() + "\n"
                + String(repeating: "1 g 10 10 5 5 re f\n", count: 60)
                + PDFFixture.text("R 25", 100, 100, invisible: true)
        ),
        ("a small bitmap and nothing else", PDFFixture.image(width: 100, height: 100)),
    ]

    @Test("a scanned page is refused, and the error says it is scanned", arguments: scans)
    func scanned(name: String, content: String) throws {
        let url = try DrawingLoaderTests.temporaryFile(
            "scan.pdf", PDFFixture(pages: [content]).data())
        do {
            let result = try DrawingLoader.read(from: url)
            Issue.record("\(name) was read: \(result.drawing.entities.count) entities")
        } catch let error as DrawingLoader.LoadError {
            guard case .scannedPDF(let fileName, let page, let pageCount) = error else {
                Issue.record("\(name): \(error)")
                return
            }
            #expect(fileName == "scan.pdf")
            #expect(page == 1)
            #expect(pageCount == 1)
            #expect("\(error)".contains("scanned"))
        }
    }

    @Test("a page with a picture beside its linework is read, with a warning")
    func mixed() throws {
        let content =
            PDFFixture.image(width: 842, height: 238) + "\n"
            + PDFFixture.line((100, 400), (500, 400))
        let result = try Self.read(PDFFixture(pages: [content]))
        #expect(Self.counts(result.drawing) == ["LINE": 1])
        let mixed = try #require(result.warnings.first { $0.kind == .mixedPage })
        #expect(mixed.count == 1)
        #expect(mixed.message.contains("40%"))
        let image = try #require(result.warnings.first { $0.type == "IMAGE" })
        #expect(image.kind == .skippedEntities)
        #expect(image.count == 1)
    }

    @Test("a mixed page whose only entity is text that shows, or a line, is read")
    func mixedWithVisibleContent() throws {
        let picture = PDFFixture.image(width: 842, height: 238)
        let label = try Self.read(
            PDFFixture(pages: [picture + "\n" + PDFFixture.text("R 25", 100, 400)]))
        #expect(Self.counts(label.drawing) == ["TEXT": 1])
        #expect(label.warnings.contains { $0.kind == .mixedPage })
        // A line beside an invisible text layer: the line is a drawing, and the text comes too.
        let searchable = try Self.read(
            PDFFixture(pages: [
                picture + "\n" + Self.line + "\n"
                    + PDFFixture.text("R 25", 100, 100, invisible: true)
            ]))
        #expect(Self.counts(searchable.drawing) == ["LINE": 1, "TEXT": 1])
    }

    @Test("a picture in a corner of a drawing is not a mixed page")
    func logo() throws {
        let content =
            PDFFixture.image(width: 100, height: 50) + "\n"
            + PDFFixture.line((100, 400), (500, 400))
        let result = try Self.read(PDFFixture(pages: [content]))
        #expect(Self.counts(result.drawing) == ["LINE": 1])
        #expect(!result.warnings.contains { $0.kind == .mixedPage })
        #expect(result.warnings.contains { $0.type == "IMAGE" })
    }

    @Test("a blank page is an empty drawing, not a scan")
    func blank() throws {
        let result = try Self.read(PDFFixture(pages: [""]))
        #expect(result.drawing.entities.isEmpty)
        #expect(result.warnings.map(\.kind) == [.emptyDrawing, .scaleNotStated])
    }

    @Test("fills, shadings and a page border are warned of")
    func notDrawn() throws {
        let content = [
            "100 100 50 50 re f", "q 100 0 0 100 300 300 cm /Sh1 sh Q", "0 0 842 595 re S",
            PDFFixture.line((100, 400), (500, 400)),
        ].joined(separator: "\n")
        let result = try Self.read(PDFFixture(pages: [content]))
        #expect(Self.counts(result.drawing) == ["LINE": 1])
        let skipped = result.warnings.filter { $0.kind == .skippedEntities }
        #expect(
            Dictionary(uniqueKeysWithValues: skipped.map { ($0.type ?? "", $0.count) })
                == ["FILL": 1, "PAGE BORDER": 1, "SHADING": 1])
    }

    @Test("a layer the PDF turns off is an off layer, with its entities read")
    func layersOff() throws {
        let content = [
            "/OC /oc0 BDC", PDFFixture.line((100, 100), (500, 100)), "EMC",
            "/OC /oc1 BDC", PDFFixture.line((100, 200), (500, 200)), "EMC",
        ].joined(separator: "\n")
        let result = try Self.read(
            PDFFixture(pages: [content], layers: [("SHOWN", false), ("WATERMARK", true)]))
        #expect(Self.counts(result.drawing) == ["LINE": 2])
        let off = Dictionary(
            uniqueKeysWithValues: result.drawing.layers.map { ($0.name, $0.isOff) })
        #expect(off == ["0": false, "SHOWN": false, "WATERMARK": true])
    }

    @Test("a default configuration with BaseState OFF turns off every group its ON list leaves out")
    func baseStateOff() throws {
        // OCCTSwiftPDF 0.3.0 reads `/BaseState /OFF`; 0.2.0 read only the `/OFF` list, which this
        // configuration does not have, so it gave no layer off.
        let content = [
            "/OC /oc0 BDC", PDFFixture.line((100, 100), (500, 100)), "EMC",
            "/OC /oc1 BDC", PDFFixture.line((100, 200), (500, 200)), "EMC",
        ].joined(separator: "\n")
        let result = try Self.read(
            PDFFixture(
                pages: [content], layers: [("SHOWN", false), ("HIDDEN", true)],
                baseStateOff: true))
        #expect(Self.counts(result.drawing) == ["LINE": 2])
        let off = Dictionary(
            uniqueKeysWithValues: result.drawing.layers.map { ($0.name, $0.isOff) })
        #expect(off == ["0": false, "SHOWN": false, "HIDDEN": true])
    }

    @Test("a group named 0 that is off leaves content in no group on")
    func offGroupNamedZero() throws {
        // OCCTSwiftPDF 0.2.0 reads a group named `0` as layer `0_2`, and keeps `0` for content in
        // no group, so only `0_2` is off.
        let grouped = ["/OC /oc0 BDC", PDFFixture.line((100, 100), (500, 100)), "EMC"]
        let layers = [(name: "0", isOff: true)]
        func offByName(_ result: DrawingResult) -> [String: Bool] {
            Dictionary(uniqueKeysWithValues: result.drawing.layers.map { ($0.name, $0.isOff) })
        }
        func lineLayers(_ result: DrawingResult) -> [String] {
            result.drawing.entities.compactMap { entity in
                if case .line(_, _, let layer, _) = entity { layer } else { nil }
            }.sorted()
        }
        let alone = try Self.read(
            PDFFixture(pages: [grouped.joined(separator: "\n")], layers: layers))
        #expect(offByName(alone) == ["0": false, "0_2": true])
        #expect(lineLayers(alone) == ["0_2"])
        let both = grouped + [PDFFixture.line((100, 200), (500, 200))]
        let shared = try Self.read(
            PDFFixture(pages: [both.joined(separator: "\n")], layers: layers))
        #expect(Self.counts(shared.drawing) == ["LINE": 2])
        #expect(offByName(shared) == ["0": false, "0_2": true])
        #expect(lineLayers(shared) == ["0", "0_2"])
    }

    // MARK: pages

    static let line = PDFFixture.line((100, 400), (500, 400))

    @Test("the first page that is not empty is read, and the others are counted")
    func firstPage() throws {
        let logo = PDFFixture.image(width: 100, height: 100)
        let fixture = PDFFixture(pages: ["", logo, Self.line, Self.line])
        let result = try Self.read(fixture)
        #expect(result.source.page == 3)
        #expect(result.source.pageCount == 4)
        #expect(Self.counts(result.drawing) == ["LINE": 1])
        #expect(result.drawing.identities.allSatisfy { $0.id.hasPrefix("p3:") })
        let others = try #require(result.warnings.first { $0.kind == .pagesNotRead })
        #expect(others.count == 3)
    }

    @Test("content is found past several empty pages", arguments: [2, 3, 5, 6, 9])
    func pastEmptyPages(number: Int) throws {
        let blanks = Array(repeating: "", count: number - 1)
        let result = try Self.read(PDFFixture(pages: blanks + [Self.line]))
        #expect(result.source.page == number)
        #expect(result.source.pageCount == number)
        #expect(Self.counts(result.drawing) == ["LINE": 1])
    }

    @Test("the page asked for is read")
    func chosenPage() throws {
        let two = Self.line + "\n" + PDFFixture.line((100, 300), (500, 300))
        let fixture = PDFFixture(pages: [Self.line, two, ""])
        let second = try Self.read(fixture, options: .init(pdfPage: 2))
        #expect(second.source.page == 2)
        #expect(second.source.pageCount == 3)
        #expect(Self.counts(second.drawing) == ["LINE": 2])
        let third = try Self.read(fixture, options: .init(pdfPage: 3))
        #expect(third.source.page == 3)
        #expect(third.drawing.entities.isEmpty)
    }

    @Test("a page that is not there is an error", arguments: [-1, 0, 3, Int.max])
    func missingPage(number: Int) throws {
        let url = try DrawingLoaderTests.temporaryFile(
            "two.pdf", PDFFixture(pages: [Self.line, Self.line]).data())
        do {
            _ = try DrawingLoader.read(from: url, options: .init(pdfPage: number))
            Issue.record("page \(number) was read")
        } catch let error as DrawingLoader.LoadError {
            guard case .pageNotFound(_, let page, let pageCount) = error else {
                Issue.record("\(error)")
                return
            }
            #expect(page == number)
            #expect(pageCount == 2)
        }
    }

    @Test("a scanned first page is refused unless another page is asked for")
    func scannedCover() throws {
        let url = try DrawingLoaderTests.temporaryFile(
            "cover.pdf", PDFFixture(pages: [PDFFixture.image(), Self.line]).data())
        do {
            _ = try DrawingLoader.read(from: url)
            Issue.record("the scanned cover was read")
        } catch let error as DrawingLoader.LoadError {
            #expect("\(error)".contains("page 1 of 2 is a scanned"))
            #expect("\(error)".contains("Options.pdfPage"))
        }
        let second = try DrawingLoader.read(from: url, options: .init(pdfPage: 2))
        #expect(Self.counts(second.drawing) == ["LINE": 1])
    }

    @Test("a PDF whose only content is a picture on a later page is refused")
    func laterPicture() throws {
        let url = try DrawingLoaderTests.temporaryFile(
            "later.pdf",
            PDFFixture(pages: ["", PDFFixture.image(width: 100, height: 100)]).data())
        do {
            _ = try DrawingLoader.read(from: url)
            Issue.record("the picture was read")
        } catch let error as DrawingLoader.LoadError {
            guard case .scannedPDF(_, let page, _) = error else {
                Issue.record("\(error)")
                return
            }
            #expect(page == 2)
        }
    }

    // MARK: options and errors

    @Test("no dimension is rebuilt from a PDF, whatever the options say")
    func noDimensionRecovery() throws {
        // Three loose dimensions at 1:50, in millimetres on the sheet.
        let millimetres = 72 / 25.4
        func mm(_ x: Double, _ y: Double) -> (Double, Double) {
            (x * millimetres, y * millimetres)
        }
        var content = [PDFFixture.line(mm(20, 50), mm(85, 50))]
        for x in [20.0, 40, 70, 85] { content.append(PDFFixture.line(mm(x, 60), mm(x, 48))) }
        for (value, x) in [("1000", 27.0), ("1500", 52), ("750", 75.25)] {
            let at = mm(x, 50.5)
            content.append(PDFFixture.text(value, at.0, at.1, height: 2.5 * millimetres))
        }
        let result = try Self.read(
            PDFFixture(pages: [content.joined(separator: "\n")]),
            options: .init(
                expandBlocks: false, skipPaperSpace: true, recoversDimensions: true))
        // The pieces are there: SwiftDXF's rebuild finds dimensions in the drawing as read.
        #expect(!result.drawing.rebuildingDimensions(.init()).dimensions.isEmpty)
        #expect(Self.counts(result.drawing) == ["LINE": 5, "TEXT": 3])
        #expect(result.rebuiltDimensions.isEmpty)
        #expect(result.inferredScales.isEmpty)
        #expect(result.inferredScale == nil)
    }

    @Test("a file that cannot be opened as a PDF throws PDF.Error")
    func notAPDF() throws {
        let url = try DrawingLoaderTests.temporaryFile("broken.pdf", Data("not a PDF".utf8))
        #expect(throws: PDF.Error.cannotOpen) { try DrawingLoader.read(from: url) }
    }

    @Test("a PDF locked with a password throws PDF.Error")
    func locked() throws {
        let url = try DrawingLoaderTests.temporaryFile("locked.pdf", Data())
        var page = CGRect(x: 0, y: 0, width: 200, height: 200)
        let passwords =
            [kCGPDFContextUserPassword: "user", kCGPDFContextOwnerPassword: "owner"]
            as CFDictionary
        let context = try #require(CGContext(url as CFURL, mediaBox: &page, passwords))
        context.beginPDFPage(nil)
        context.stroke(CGRect(x: 10, y: 10, width: 100, height: 100))
        context.endPDFPage()
        context.closePDF()
        #expect(throws: PDF.Error.cannotOpen) { try DrawingLoader.read(from: url) }
    }
}

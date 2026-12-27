// DrawingLoader+PDF.swift
// OCCTSwiftIO
//
// A vector PDF read as one drawing (#83): which page, the refusal of a scanned sheet, and the
// warnings of what a PDF page leaves out. The reading of the page, and the recovery of its circles
// and arcs from the curves they were drawn with, are OCCTSwiftPDF's. The rules are in
// `docs/reference/DrawingLoader.md`.

import Foundation
// Re-export so `import OCCTSwiftIO` brings the `PDF` namespace into scope: `DrawingLoader` throws
// `PDF.Error`, which a caller has to be able to name to catch it.
@_exported import OCCTSwiftPDF

extension DrawingLoader {

    /// One page of a PDF, as a drawing and what the drawing itself cannot say.
    struct PDFRead {
        var drawing: DXF.Drawing
        /// The version in the file's header, such as `1.7`.
        var version: String
        /// The page that was read, from 1.
        var page: Int
        var pageCount: Int
        var warnings: [DrawingWarning]
        /// The dashed lines recovered from short solid strokes; empty when none was asked for.
        var dashedLines: [PDF.DashedLine] = []
        /// The dashed circles and arcs recovered from short solid strokes, under the same option.
        var dashedArcs: [PDF.DashedArc] = []
        /// The whole dashed ellipses recovered from short solid strokes, under the same option.
        var dashedEllipses: [PDF.DashedEllipse] = []
        /// The runs of dashes that were given a line type and no shape, under the same option.
        var dashedStrokes: [PDF.DashedStrokes] = []
    }

    /// Where a PDF's header, `%PDF-` and a version digit, is: readers accept one anywhere in the
    /// first 1024 bytes. `nil` when there is none.
    static func pdfHeader(in data: Data) -> Range<Data.Index>? {
        guard let found = data.prefix(1024).range(of: Data("%PDF-".utf8)),
            data[found.upperBound...].first.map(isDigit) == true
        else { return nil }
        return found
    }

    /// The version in a PDF's header, `1.7` for `%PDF-1.7`; empty when it has none.
    static func pdfVersion(_ data: Data) -> String {
        guard let header = pdfHeader(in: data) else { return "" }
        let version = data[header.upperBound...].prefix { $0 == UInt8(ascii: ".") || isDigit($0) }
        return String(decoding: version, as: UTF8.self)
    }

    private static func isDigit(_ byte: UInt8) -> Bool {
        (UInt8(ascii: "0")...UInt8(ascii: "9")).contains(byte)
    }

    /// Reads one page of the PDF at `url`, whose bytes are `data`.
    ///
    /// `dashedLines` is what is done with a dashed line, circle, arc or ellipse the page draws
    /// dash by dash, as short solid strokes: `DrawingLoader` asks for `.marked` unless
    /// ``Options/recoversPDFDashedLines`` is off.
    ///
    /// - Throws: ``LoadError/scannedPDF(fileName:page:pageCount:)``,
    ///   ``LoadError/pageNotFound(fileName:page:pageCount:)`` or ``PDF/Error``.
    static func readPDF(
        at url: URL, data: Data, page requested: Int?, dashedLines: PDF.DashRecovery
    ) throws -> PDFRead {
        let (document, found) = try pdfPage(at: url, requested: requested)
        guard let page = found else {
            throw LoadError.pageNotFound(
                fileName: url.lastPathComponent, page: requested ?? 1,
                pageCount: document.pageCount)
        }
        // The page as OCCTSwiftPDF recovers it: a circle, an arc or an ellipse it finds in a run of
        // curves, or of short lines, is a `.circle`, an `.arc` or an `.ellipse`, and a smooth run
        // that is none of them is one `.spline` (the identity's locator of each ends in
        // `:FITTED`). The rest is `drawing()`'s. Default options, so a change to them there is
        // taken here, but for one: the dashed lines, circles and arcs a writer drew as short
        // solid strokes, which OCCTSwiftPDF leaves alone by default and `DrawingLoader` asks to
        // have marked. Marking leaves every entity and identity as it is and changes line types
        // only. The circles and arcs are OCCTSwiftPDF's `DashRecovery.arcs`, on within the mode,
        // and so is `DashRecovery.zeroLengthStrokes` (0.8.0): a stroke of no length that follows
        // a run of dashes is marked with it and is in its report's range. So is
        // `DashRecovery.ellipses` (0.9.0): dashes all the way round one ellipse are reported as
        // one dashed ellipse, and stay the strokes they are. A run that was refused as a circular
        // arc because an ellipse fits it better is marked too, and is reported with no shape
        // (`dashedStrokes`, 0.11.0). The least number of chords of an
        // arc is a default taken as it is (`minimumLineSegments`, 7 from 0.10.0, 8 before); from
        // 0.10.1 the arcs of eight chords or more are found first, and a run of seven after.
        // From 0.12.0 a closed stroke of chords on a coarse grid is asked whole whether it is
        // one circle, before that search cuts it; there is no option for it. From 0.13.0 two
        // strokes of chords that each draw half a circle are joined into one circle. From
        // 0.14.0 a whole turn of chords is a circle where its vertices are those of a circle
        // stepped round by one angle and rounded to the grid, wherever its centre falls on it;
        // a run the search finds all the way round is asked that only where its circle has
        // 1.41 grid steps or more of circumference to a chord. From 0.15.0 a closed stroke of
        // 7 to 14 chords is asked it too, where its first vertex is written twice and its
        // chord on the fitted circle is 1.5 to 3 grid steps, which is how a driver cuts one.
        // From 0.17.0 a closed stroke of Bezier curves that the tolerances cut into arcs is
        // asked whole whether it is one circle, on a grid of any step and at any size
        // (`closedCurveCircles`, on by default and left so: a rounded shape of curves near a
        // circle can pass for one, OCCTSwiftPDF#125).
        // From 0.18.0 a whole turn of chords on a coarse grid whose chord is over 3 grid steps
        // is a polygon and stays its chords (`gridMaximumChord`, an older option, left at its
        // default). From 0.19.0 a whole circle of curves whose start a driver rounded to the
        // page's grid, so that the stroke ends half a device unit from it, is a circle and
        // not an arc just short of the turn (`gridGapCircles`, on by default and left so).
        // From 0.20.0 the same driver's circle in a box of one device unit, whose start is a
        // whole radius off the circle, is a circle of half a unit (0.042 or 0.021 mm, under
        // `minimumRadius`, which that rule sets aside at its default) and not an arc and a
        // spline, or one spline, under the same option. From 0.22.0 a circle drawn as two half
        // strokes that meet exactly, one with a `c` piece of one grid step at each end, is a
        // circle and not a spline of one step and an arc a step short of the turn
        // (`bridgedCircles`, on by default and left so), and the grid of a page whose y the
        // file's three decimals split into two remainders a thousandth apart is found.
        let fitted = page.fittedDrawing(PDF.ArcFitting(dashedLines: dashedLines))
        var drawing = fitted.drawing
        guard !isScan(page, drawing: drawing) else {
            throw LoadError.scannedPDF(
                fileName: url.lastPathComponent, page: page.number, pageCount: document.pageCount)
        }
        // OCCTSwiftPDF gives each group a layer of its own, and `0` only to content in no group, so
        // the names `layersOff` holds are the drawing's layer names as they are.
        let off = Set(document.layersOff)
        for index in drawing.layers.indices where off.contains(drawing.layers[index].name) {
            drawing.layers[index].isOff = true
        }
        return PDFRead(
            drawing: drawing, version: pdfVersion(data), page: page.number,
            pageCount: document.pageCount,
            warnings: pdfWarnings(for: page, pageCount: document.pageCount),
            dashedLines: fitted.dashedLines, dashedArcs: fitted.dashedArcs,
            dashedEllipses: fitted.dashedEllipses, dashedStrokes: fitted.dashedStrokes)
    }

    /// The document, and the page to read from it: `requested`, else the first page that is not
    /// empty, else the first with an image, else the first. `nil` when there is no such page.
    private static func pdfPage(
        at url: URL, requested: Int?
    ) throws -> (PDF.Document, PDF.Page?) {
        // One read gives the page and the page count, and interprets no other page. A number that
        // is no page of the file (zero, negative or past the end) gives a document with no pages.
        if let requested {
            let document = try PDF.read(contentsOf: url, pages: [requested])
            return (document, document.pages.first { $0.number == requested })
        }
        // Past empty pages in doubling steps, so a few of them do not cost the whole document.
        var limit = 1
        var document: PDF.Document
        repeat {
            document = try PDF.read(contentsOf: url, maximumPages: limit)
            if let page = document.pages.first(where: { $0.kind != .empty }) {
                return (document, page)
            }
            limit *= 2
        } while limit / 2 < document.pageCount
        return (document, document.pages.first { !$0.images.isEmpty } ?? document.pages.first)
    }

    /// Whether the page is a picture of a drawing, so there is no vector drawing to read.
    ///
    /// A `.raster` page is one even when it has a few lines or an OCR text layer. A `.mixed` or
    /// `.empty` page is one only when its images are all there is to show: the invisible text of
    /// an OCR layer is not seen, and is no drawing.
    static func isScan(_ page: PDF.Page, drawing: DXF.Drawing) -> Bool {
        switch page.kind {
        case .raster: true
        case .mixed:
            drawing.entities.allSatisfy { $0.typeName == "TEXT" }
                && page.texts.allSatisfy { $0.isInvisible || ($0.text ?? "").isEmpty }
        case .empty: !page.images.isEmpty
        case .vector: false
        }
    }

    /// What a read of one PDF page leaves out or assumes, beyond what the drawing's own `skipped`
    /// says.
    static func pdfWarnings(for page: PDF.Page, pageCount: Int) -> [DrawingWarning] {
        var out: [DrawingWarning] = []
        if page.shadings > 0 {
            out.append(
                DrawingWarning(
                    kind: .skippedEntities, type: "SHADING", count: page.shadings,
                    message: "\(page.shadings) SHADING entities were not read"))
        }
        if page.kind == .mixed {
            let percent = Int((page.imageCoverage * 100).rounded())
            out.append(
                DrawingWarning(
                    kind: .mixedPage, count: page.images.count,
                    message: "page \(page.number) has images and vector content: the images cover "
                        + "\(percent)% of it and are not read"))
        }
        if pageCount > 1 {
            out.append(
                DrawingWarning(
                    kind: .pagesNotRead, count: pageCount - 1,
                    message: "only page \(page.number) of \(pageCount) was read"))
        }
        out.append(
            DrawingWarning(
                kind: .scaleNotStated,
                message: "no drawing scale is read from a PDF: lengths are millimetres on the "
                    + "sheet, not at full size"))
        return out
    }
}

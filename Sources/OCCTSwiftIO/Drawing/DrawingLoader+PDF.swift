// DrawingLoader+PDF.swift
// OCCTSwiftIO
//
// A vector PDF read as one drawing (#83): which page, the refusal of a scanned sheet, and the
// warnings of what a PDF page leaves out. The reading of the page is OCCTSwiftPDF's. The rules are
// in `docs/reference/DrawingLoader.md`.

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
    /// - Throws: ``LoadError/scannedPDF(fileName:page:pageCount:)``,
    ///   ``LoadError/pageNotFound(fileName:page:pageCount:)`` or ``PDF/Error``.
    static func readPDF(at url: URL, data: Data, page requested: Int?) throws -> PDFRead {
        let (document, found) = try pdfPage(at: url, requested: requested)
        guard let page = found else {
            throw LoadError.pageNotFound(
                fileName: url.lastPathComponent, page: requested ?? 1,
                pageCount: document.pageCount)
        }
        var drawing = page.drawing()
        guard !isScan(page, drawing: drawing) else {
            throw LoadError.scannedPDF(
                fileName: url.lastPathComponent, page: page.number, pageCount: document.pageCount)
        }
        let off = offLayers(document, page)
        for index in drawing.layers.indices where off.contains(drawing.layers[index].name) {
            drawing.layers[index].isOff = true
        }
        return PDFRead(
            drawing: drawing, version: pdfVersion(data), page: page.number,
            pageCount: document.pageCount,
            warnings: pdfWarnings(for: page, pageCount: document.pageCount))
    }

    /// The layers of the drawing of `page` that the PDF's default view turns off.
    ///
    /// OCCTSwiftPDF puts content that is in no optional content group on layer `0`, which a group
    /// can also be named, so `0` is not off when the page draws something that is in no group.
    private static func offLayers(_ document: PDF.Document, _ page: PDF.Page) -> Set<String> {
        var off = Set(document.layersOff)
        if page.paths.contains(where: { $0.layer == nil && $0.paint != .fill })
            || page.texts.contains(where: { $0.layer == nil })
        {
            off.remove("0")
        }
        return off
    }

    /// The document, and the page to read from it: `requested`, else the first page that is not
    /// empty, else the first with an image, else the first. `nil` when there is no such page.
    private static func pdfPage(
        at url: URL, requested: Int?
    ) throws -> (PDF.Document, PDF.Page?) {
        // `PDF.read` reads from page 1 on and has no read of one page alone, so ask for no more
        // pages than are needed. Asked for none, it gives the page count.
        if let requested {
            var document = try PDF.read(contentsOf: url, maximumPages: 0)
            guard (1...max(document.pageCount, 1)).contains(requested) else {
                return (document, nil)
            }
            document = try PDF.read(contentsOf: url, maximumPages: requested)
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

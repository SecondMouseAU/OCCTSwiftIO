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

    /// The bytes a PDF file starts with.
    static let pdfHeader = Data("%PDF-".utf8)

    /// The version in a PDF's header, `1.7` for `%PDF-1.7`; empty when it has none.
    static func pdfVersion(_ data: Data) -> String {
        // Readers accept a header anywhere in the first 1024 bytes.
        guard let header = data.prefix(1024).range(of: pdfHeader) else { return "" }
        let version = data[header.upperBound...].prefix {
            $0 == UInt8(ascii: ".") || (UInt8(ascii: "0")...UInt8(ascii: "9")).contains($0)
        }
        return String(decoding: version, as: UTF8.self)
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
        // A layer the PDF's default view turns off, as a DXF says it of a layer.
        for index in drawing.layers.indices
        where document.layersOff.contains(drawing.layers[index].name) {
            drawing.layers[index].isOff = true
        }
        return PDFRead(
            drawing: drawing, version: pdfVersion(data), page: page.number,
            pageCount: document.pageCount,
            warnings: pdfWarnings(for: page, pageCount: document.pageCount))
    }

    /// The document, and the page to read from it: `requested`, else the first page that is not
    /// empty, else the first with an image, else the first. `nil` when there is no such page.
    private static func pdfPage(
        at url: URL, requested: Int?
    ) throws -> (PDF.Document, PDF.Page?) {
        // `PDF.read` reads from page 1 on, so ask for no more pages than are needed.
        var document = try PDF.read(contentsOf: url, maximumPages: max(requested ?? 1, 0))
        if let requested {
            return (document, document.pages.first { $0.number == requested })
        }
        if document.pageCount > 1, document.pages.allSatisfy({ $0.kind == .empty }) {
            document = try PDF.read(contentsOf: url)
        }
        let page =
            document.pages.first { $0.kind != .empty }
            ?? document.pages.first { !$0.images.isEmpty }
            ?? document.pages.first
        return (document, page)
    }

    /// Whether the page is a picture of a drawing, so there is no vector drawing to read.
    ///
    /// A `.raster` page is one even when it has a few lines or an OCR text layer. A `.mixed` or
    /// `.empty` page is one only when its images are all there is to show.
    static func isScan(_ page: PDF.Page, drawing: DXF.Drawing) -> Bool {
        switch page.kind {
        case .raster: true
        case .mixed: drawing.entities.isEmpty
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

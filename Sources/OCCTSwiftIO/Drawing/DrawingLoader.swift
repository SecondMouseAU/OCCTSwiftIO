// DrawingLoader.swift
// OCCTSwiftIO
//
// One entry point for 2D drawing import. DXF is read directly, DWG by SwiftDWG, JWW through
// SwiftJWW's DXF writer at full size and a page of a vector PDF by OCCTSwiftPDF, and all four come
// back as the same `DXF.Drawing`, so a consumer neither picks a reader nor branches on the file
// extension.

import Foundation
import SwiftJWW

#if canImport(CryptoKit)
    import CryptoKit
#endif

public enum DrawingLoader {

    /// Settings for ``read(from:options:)``.
    public struct Options: Sendable {
        /// Flatten block references into the entities, hatches and leaders.
        ///
        /// The references are recorded in each identity's `via`. On by default. A PDF has no
        /// blocks: its Form XObjects are always flattened, and recorded in `via` too.
        public var expandBlocks: Bool
        /// Leave paper-space entities out, as a model-space read does.
        public var skipPaperSpace: Bool
        /// Recover the dimensions a DXF or a DWG keeps as loose pieces, and the scale they imply.
        ///
        /// Off by default, because it is an inference. SwiftDXF's `rebuildingDimensions` pairs
        /// each value text with the dimension line, circle or arc beside it, and finds for each
        /// layer group the scale at which the values agree with the drawn lengths. Each dimension
        /// it rebuilds is added to the drawing as a `.dimension` and listed in
        /// ``DrawingResult/rebuiltDimensions``; the scale of each group, with how many values
        /// support it and how many do not, is in ``DrawingResult/inferredScales``; each value it
        /// could not explain is in ``DrawingResult/unexplainedDimensionValues``, and the warnings
        /// count them by layer and reason.
        /// The drawing's lengths are **not** multiplied by the scale. A JWW ignores this option:
        /// SwiftJWW rebuilds its dimensions from Jw_cad's own flags, and its scale is a stated one.
        /// A PDF ignores it too: no dimension is rebuilt and no scale inferred from a PDF.
        public var recoversDimensions: Bool
        /// How the drawing writes numbers, which the recovery needs to read a comma in a value.
        ///
        /// `.commaSeparatesThousands` for a Jw_cad export (`10,439` is 10439),
        /// `.commaIsDecimalMark` (`0,125` is 0.125) or `.plain`. `nil`, the default, lets the
        /// geometry choose, which is right while the scale is not in doubt and a guess where it
        /// is. Used only when ``recoversDimensions`` is on.
        public var dimensionNumbers: DXF.DimensionText.NumberConvention?
        /// The page of a PDF to read, from 1.
        ///
        /// `nil`, the default, reads the first page that is not empty. The other formats have no
        /// pages and ignore it.
        public var pdfPage: Int?
        /// Give a dashed line, circle, arc or whole ellipse that a PDF draws dash by dash the line
        /// type of its pattern.
        ///
        /// Some writers (the Acrobat printer drivers most of all) draw each dash of a hidden line
        /// as a short solid stroke of its own, with no dash pattern, so every dash reads as
        /// `Continuous`. On by default: a row of such strokes that OCCTSwiftPDF takes for one
        /// dashed line, circle or arc (`PDF.DashRecovery`, its `marked` mode with its default
        /// bounds) keeps every stroke as the entity it is, with the identity it has, and has the
        /// `PDF_` name of the measured pattern as the line type of each, with a record in
        /// `drawing.lineTypes`. Nothing is added, removed or moved. A stroke of no length
        /// that follows the row, which a writer draws for the end of a dashed entity, is part of
        /// it and has its line type (OCCTSwiftPDF 0.8.0). Each line is listed in
        /// ``DrawingResult/recoveredDashedLines``, each circle or arc in
        /// ``DrawingResult/recoveredDashedArcs`` and each whole ellipse in
        /// ``DrawingResult/recoveredDashedEllipses`` (OCCTSwiftPDF 0.9.0), and each run of
        /// dashes that was marked and given no shape in
        /// ``DrawingResult/recoveredDashedStrokes`` (OCCTSwiftPDF 0.11.0), which is how a line
        /// type the file states is told from one inferred here.
        ///
        /// It is an inference, and it can be wrong both ways: a row of separate short lines can
        /// be taken for a dashed line, or short strokes round a circle for a dashed arc, and the
        /// dashes of an arc of an ellipse or of a spline are not taken as one curve at all.
        /// `false` gives the line types as the file has them. The other formats have no such
        /// strokes and ignore it.
        public var recoversPDFDashedLines: Bool

        public init(
            expandBlocks: Bool = true, skipPaperSpace: Bool = false,
            recoversDimensions: Bool = false,
            dimensionNumbers: DXF.DimensionText.NumberConvention? = nil,
            pdfPage: Int? = nil, recoversPDFDashedLines: Bool = true
        ) {
            self.expandBlocks = expandBlocks
            self.skipPaperSpace = skipPaperSpace
            self.recoversDimensions = recoversDimensions
            self.dimensionNumbers = dimensionNumbers
            self.pdfPage = pdfPage
            self.recoversPDFDashedLines = recoversPDFDashedLines
        }
    }

    /// Why ``read(from:options:)`` would not read a file.
    ///
    /// A case is added in a minor release, so switch over it with a `default`.
    public enum LoadError: Error, CustomStringConvertible {
        /// The file is not a DXF, DWG, JWW or PDF.
        case unrecognizedFormat(fileName: String)
        /// The page of a PDF is a scanned or bitmap image, with no vector drawing to read.
        case scannedPDF(fileName: String, page: Int, pageCount: Int)
        /// A PDF has no page of that number that can be read.
        case pageNotFound(fileName: String, page: Int, pageCount: Int)

        public var description: String {
            switch self {
            case .unrecognizedFormat(let name):
                return "\(name) is not a DXF, DWG, JWW or PDF file"
            case .scannedPDF(let name, let page, let pageCount):
                let other = pageCount > 1 ? " (Options.pdfPage chooses another page)" : ""
                return "\(name) page \(page) of \(pageCount) is a scanned (bitmap) image: no "
                    + "vector drawing is read from a picture of one\(other)"
            case .pageNotFound(let name, let page, let pageCount):
                return "\(name) has no readable page \(page): its page count is \(pageCount)"
            }
        }
    }

    /// Read a DXF, DWG, JWW or vector PDF file into one drawing model.
    ///
    /// The format comes from the file's bytes, not its extension.
    ///
    /// A JWW comes back at full size: each element is multiplied by the scale of its layer group,
    /// which ``DrawingResult/layerGroupScales`` states. The dimensions SwiftJWW rebuilds from
    /// loose lines, arrow points and value texts are `.dimension` entities, listed in
    /// ``DrawingResult/rebuiltDimensions``, and the values it could not explain are in
    /// ``DrawingResult/unexplainedDimensionValues``.
    ///
    /// A PDF gives one page (``Options/pdfPage``, else the first that is not empty), in millimetres
    /// on the sheet: it is **not** at full size, which a ``DrawingWarning/Kind/scaleNotStated``
    /// warning says. A scanned page is refused. A dashed line, circle, arc or whole ellipse drawn
    /// dash by dash has its strokes marked with the line type of its pattern
    /// (``Options/recoversPDFDashedLines``, on by default), and is listed in
    /// ``DrawingResult/recoveredDashedLines``, ``DrawingResult/recoveredDashedArcs`` or
    /// ``DrawingResult/recoveredDashedEllipses``. Dashes that were marked and given no shape
    /// are listed in ``DrawingResult/recoveredDashedStrokes``.
    ///
    /// A DXF or a DWG is read as it is stored, at the size it was drawn at, with the dimensions it
    /// holds as dimensions. With ``Options/recoversDimensions`` on, the dimensions it keeps as loose
    /// pieces are recovered too, marked in ``DrawingResult/rebuiltDimensions``, and the scale they
    /// imply is offered in ``DrawingResult/inferredScales`` and not applied.
    ///
    /// - Throws: ``LoadError`` for a file that is none of the four, for a scanned PDF page and for
    ///   a PDF page that is not there; ``DWG/Error`` for a DWG that cannot be read (a release that
    ///   is not read, damage to its structure, or, for a file named `.dwg`, bytes that are not a
    ///   DWG); ``PDF/Error`` for a PDF that cannot be opened (damaged, or locked with a password);
    ///   and the reader's own error for a DXF or a JWW. SwiftDWG runs in this process; what that
    ///   does and does not promise for a corrupt file is in `docs/reference/DWGLoader.md`.
    public static func read(from url: URL, options: Options = .init()) throws -> DrawingResult {
        let data = try Data(contentsOf: url)
        let fileName = url.lastPathComponent
        guard let format = DrawingFormat.sniff(data, fileExtension: url.pathExtension) else {
            throw LoadError.unrecognizedFormat(fileName: fileName)
        }
        let readOptions = DXF.ReadOptions(
            expandBlocks: options.expandBlocks, skipPaperSpace: options.skipPaperSpace)

        let drawing: DXF.Drawing
        var source = DrawingSource(
            fileName: fileName, sha256: FileDigest.sha256Hex(data), format: format, version: "")
        var jww: JWWRead?
        var pdf: PDFRead?

        switch format {
        case .dxf:
            drawing = try DXF.read(data: data, options: readOptions)
            source.version = drawing.version
        case .dwg:
            let dwg = try DWGLoader.read(data: data, options: readOptions)
            drawing = dwg.drawing
            source.version = dwg.version
            source.readerVersion = DWG.readerVersion
        case .jww:
            let read = try readJWW(data, options: readOptions)
            drawing = read.drawing
            source.version = read.version
            jww = read
        case .pdf:
            let read = try readPDF(
                at: url, data: data, page: options.pdfPage,
                dashedLines: options.recoversPDFDashedLines ? .marked : .off)
            drawing = read.drawing
            source.version = read.version
            source.page = read.page
            source.pageCount = read.pageCount
            pdf = read
        }

        let warnings = self.warnings(
            for: drawing, expandedBlocks: options.expandBlocks,
            leftOutPaperSpace: options.skipPaperSpace)
        var result = DrawingResult(
            drawing: drawing, source: source,
            warnings: warnings + (jww?.warnings ?? []) + (pdf?.warnings ?? []),
            rebuiltDimensions: jww?.rebuiltDimensions ?? [],
            unexplainedDimensionValues: jww?.unexplainedDimensionValues ?? [],
            layerGroupScales: jww?.layerGroupScales ?? [],
            recoveredDashedLines: pdf?.dashedLines ?? [],
            recoveredDashedArcs: pdf?.dashedArcs ?? [],
            recoveredDashedEllipses: pdf?.dashedEllipses ?? [],
            recoveredDashedStrokes: pdf?.dashedStrokes ?? [])

        // A JWW's dimensions are SwiftJWW's, from its flags, and none are rebuilt from a PDF: only
        // a DXF or a DWG is inferred.
        if options.recoversDimensions, format == .dxf || format == .dwg {
            let recovery = recoverDimensions(in: drawing, numbers: options.dimensionNumbers)
            result.drawing = recovery.drawing
            result.rebuiltDimensions = recovery.rebuiltDimensions
            result.unexplainedDimensionValues = recovery.unexplainedDimensionValues
            result.inferredScales = recovery.inferredScales
            result.inferredScale = recovery.inferredScale
            result.warnings += recovery.warnings
        }
        return result
    }

    /// The warnings a drawing carries: what was skipped, could not be read, or assumed.
    ///
    /// `leftOutPaperSpace` is whether paper-space entities were asked to be left out.
    static func warnings(
        for drawing: DXF.Drawing, expandedBlocks: Bool, leftOutPaperSpace: Bool = false
    ) -> [DrawingWarning] {
        var out = skippedWarnings(for: drawing)
        out += unreadableWarnings(
            for: drawing, expandedBlocks: expandedBlocks, leftOutPaperSpace: leftOutPaperSpace)
        out += paperSpaceWarnings(for: drawing)
        for warning in drawing.warnings {
            switch warning {
            case .missingBlock(let name, let count):
                out.append(
                    DrawingWarning(
                        kind: .missingBlock, type: name, count: count, message: warning.description)
                )
            case .blockCycle(let name):
                out.append(
                    DrawingWarning(kind: .blockCycle, type: name, message: warning.description))
            case .blockNestingTooDeep(let name):
                out.append(
                    DrawingWarning(
                        kind: .blockNestingTooDeep, type: name, message: warning.description))
            case .notTransformed(let type, let count):
                out.append(
                    DrawingWarning(
                        kind: .notTransformed, type: type, count: count,
                        message: warning.description))
            case .unsupportedExtrusion(let count):
                out.append(
                    DrawingWarning(
                        kind: .unsupportedExtrusion, count: count, message: warning.description))
            case .extrusionNotApplied(let type, let count):
                out.append(
                    DrawingWarning(
                        kind: .extrusionNotApplied, type: type, count: count,
                        message: warning.description))
            case .expansionTruncated:
                out.append(
                    DrawingWarning(kind: .expansionTruncated, message: warning.description))
            }
        }
        if drawing.insUnits == nil || drawing.insUnits == 0 {
            out.append(
                DrawingWarning(
                    kind: .unitsNotDeclared, message: "the file declares no length unit"))
        }
        if drawing.entities.isEmpty {
            out.append(
                DrawingWarning(kind: .emptyDrawing, message: emptyDrawingMessage))
        }
        return out
    }
}

/// SHA-256 of file bytes.
enum FileDigest {
    static func sha256Hex(_ data: Data) -> String {
        #if canImport(CryptoKit)
            return SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
        #else
            return ""
        #endif
    }
}

/// `JWW.looksLikeJWW`, behind a name this module owns.
enum JWWSniffer {
    static func looksLikeJWW(_ data: Data) -> Bool { JWW.looksLikeJWW(data) }
}

/// `DXF.looksLikeDXF`, behind a name this module owns.
enum DXFSniffer {
    static func looksLikeDXF(_ data: Data) -> Bool { DXF.looksLikeDXF(data) }
}

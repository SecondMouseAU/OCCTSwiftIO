// DrawingLoader.swift
// OCCTSwiftIO
//
// One entry point for 2D drawing import. DXF is read directly, DWG by SwiftDWG, and JWW through
// SwiftJWW's DXF writer at full size, and all three come back as the same `DXF.Drawing`, so a
// consumer neither picks a reader nor branches on the file extension.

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
        /// The references are recorded in each identity's `via`. On by default.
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
        /// could not explain is in ``DrawingResult/unexplainedDimensionValues`` with a warning.
        /// The drawing's lengths are **not** multiplied by the scale. A JWW ignores this option:
        /// SwiftJWW rebuilds its dimensions from Jw_cad's own flags, and its scale is a stated one.
        public var recoversDimensions: Bool
        /// How the drawing writes numbers, which the recovery needs to read a comma in a value.
        ///
        /// `.commaSeparatesThousands` for a Jw_cad export (`10,439` is 10439),
        /// `.commaIsDecimalMark` (`0,125` is 0.125) or `.plain`. `nil`, the default, lets the
        /// geometry choose, which is right while the scale is not in doubt and a guess where it
        /// is. Used only when ``recoversDimensions`` is on.
        public var dimensionNumbers: DXF.DimensionText.NumberConvention?

        public init(
            expandBlocks: Bool = true, skipPaperSpace: Bool = false,
            recoversDimensions: Bool = false,
            dimensionNumbers: DXF.DimensionText.NumberConvention? = nil
        ) {
            self.expandBlocks = expandBlocks
            self.skipPaperSpace = skipPaperSpace
            self.recoversDimensions = recoversDimensions
            self.dimensionNumbers = dimensionNumbers
        }
    }

    public enum LoadError: Error, CustomStringConvertible {
        /// The file is not a DXF, DWG or JWW.
        case unrecognizedFormat(fileName: String)

        public var description: String {
            switch self {
            case .unrecognizedFormat(let name):
                return "\(name) is not a DXF, DWG or JWW file"
            }
        }
    }

    /// Read a DXF, DWG or JWW file into one drawing model.
    ///
    /// The format comes from the file's bytes, not its extension.
    ///
    /// A JWW comes back at full size: each element is multiplied by the scale of its layer group,
    /// which ``DrawingResult/layerGroupScales`` states. The dimensions SwiftJWW rebuilds from
    /// loose lines, arrow points and value texts are `.dimension` entities, listed in
    /// ``DrawingResult/rebuiltDimensions``, and the values it could not explain are in
    /// ``DrawingResult/unexplainedDimensionValues``.
    ///
    /// A DXF or a DWG is read as it is stored, at the size it was drawn at, with the dimensions it
    /// holds as dimensions. With ``Options/recoversDimensions`` on, the dimensions it keeps as loose
    /// pieces are recovered too, marked in ``DrawingResult/rebuiltDimensions``, and the scale they
    /// imply is offered in ``DrawingResult/inferredScales`` and not applied.
    ///
    /// - Throws: ``LoadError`` for a file that is none of the three, ``DWG/Error`` for a DWG that
    ///   cannot be read (a release that is not read, damage to its structure, or, for a file named
    ///   `.dwg`, bytes that are not a DWG), and the reader's own error for a DXF or a JWW. SwiftDWG
    ///   runs in this process; what that does and does not promise for a corrupt file is in
    ///   `docs/reference/DWGLoader.md`.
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

        switch format {
        case .dxf:
            drawing = try DXF.read(data: data, options: readOptions)
            source.version = drawing.version
        case .dwg:
            let dwg = try DWGLoader.read(data: data, options: readOptions)
            drawing = dwg.drawing
            source.version = dwg.version
        case .jww:
            let read = try readJWW(data, options: readOptions)
            drawing = read.drawing
            source.version = read.version
            jww = read
        }

        let warnings = self.warnings(
            for: drawing, expandedBlocks: options.expandBlocks, layersKnown: format != .dwg,
            leftOutPaperSpace: options.skipPaperSpace)
        var result = DrawingResult(
            drawing: drawing, source: source, warnings: warnings + (jww?.warnings ?? []),
            rebuiltDimensions: jww?.rebuiltDimensions ?? [],
            unexplainedDimensionValues: jww?.unexplainedDimensionValues ?? [],
            layerGroupScales: jww?.layerGroupScales ?? [])

        // A JWW's dimensions are SwiftJWW's, from its flags; only a DXF or a DWG is inferred.
        if options.recoversDimensions, format != .jww {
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
    /// `layersKnown` is `false` for a format that counts skipped entities without their layer.
    /// `leftOutPaperSpace` is whether paper-space entities were asked to be left out.
    static func warnings(
        for drawing: DXF.Drawing, expandedBlocks: Bool, layersKnown: Bool = true,
        leftOutPaperSpace: Bool = false
    ) -> [DrawingWarning] {
        var out = skippedWarnings(for: drawing, layersKnown: layersKnown)
        out += unreadableWarnings(
            for: drawing, expandedBlocks: expandedBlocks, leftOutPaperSpace: leftOutPaperSpace)
        for (type, count) in drawing.paperSpace.sorted(by: { $0.key < $1.key })
        where !type.hasPrefix(unreadablePrefix) {
            out.append(
                DrawingWarning(
                    kind: .paperSpaceEntities, type: type, count: count,
                    message: "\(count) \(type) entities are in paper space"))
        }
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

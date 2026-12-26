// DWGLoader.swift
// OCCTSwiftIO
//
// Reads DWG (AutoCAD's native drawing format) into the same SwiftDXF entity model `DXFLoader`
// produces. The reading is SwiftDWG's: a Swift reader that runs in process, so no tool has to be
// built or found and every platform this package supports can read a DWG.
//
// Each read of the entities records what was read and by what: the source's SHA-256 and DWG version
// code, so a drawing can be traced back to the bytes it came from, and SwiftDWG's release, so a
// changed result can be traced to a changed reader. A read for shapes returns no such record.

import Foundation
// Re-export so `import OCCTSwiftIO` brings the `DWG` namespace into scope: `DWGLoader` and
// `DrawingLoader` throw `DWG.Error`, which a caller has to be able to name to catch it.
@_exported import SwiftDWG
import SwiftDXF

public enum DWGLoader {

    /// One DWG read: the drawing, and the record of how it was obtained.
    public struct Conversion: Sendable {
        /// The drawing, in the same entity model `DXFLoader.readEntities` returns.
        public let drawing: DXF.Drawing
        /// SHA-256 of the source file, lowercase hex.
        public let sourceSHA256: String
        /// The source's DWG version code from its first six bytes, such as `AC1032`.
        public let sourceVersion: String
        /// The release of SwiftDWG that read the file (`DWG.readerVersion`), such as `0.3.0`, the
        /// same as ``DrawingSource/readerVersion`` for a DWG.
        public let readerVersion: String
        /// Anything about the result a caller should not miss, one line each: what the reader
        /// could not read, and an empty result.
        public let warnings: [String]
    }

    /// Read a DWG file into the SwiftDXF entity model, with the record of the read.
    ///
    /// - Throws: ``DWG/Error`` when the file is not a DWG, is of a release that is not read, or is
    ///   damaged in its structure. An entity or table record that cannot be read does not throw:
    ///   it is left out and reported in ``Conversion/warnings``. The reader runs in this process;
    ///   what that does and does not promise for a corrupt file is in
    ///   `docs/reference/DWGLoader.md`.
    public static func readEntities(
        from url: URL, options: DXF.ReadOptions = .init()
    ) throws -> Conversion {
        let source = try Data(contentsOf: url)
        let parsed = try read(data: source, options: options)
        return Conversion(
            drawing: parsed.drawing, sourceSHA256: FileDigest.sha256Hex(source),
            sourceVersion: parsed.version, readerVersion: DWG.readerVersion,
            warnings: warningLines(for: parsed.drawing, options: options))
    }

    /// A DWG file as one compound of OCCT edges, the way ``DXFLoader`` gives a DXF.
    ///
    /// This is `ShapeLoader`'s path for ``CADFileFormat/dwg``. Lines, arcs, circles, ellipses,
    /// polylines and splines become edges in the z = 0 plane; text, dimensions, hatches, leaders,
    /// tolerance frames, solid fills, wipeouts and 3D faces have no edges. Block references are
    /// expanded, as ``DrawingLoader`` expands them, so the geometry in a block is in the compound;
    /// what the reader could not read, and what could not be expanded, is in
    /// ``ShapeLoadResult/warnings``, the same warnings ``DrawingLoader`` gives (#70), and then a
    /// `.noEdges` warning for each type and layer of entity that was read and has no edge, and a
    /// `.degenerate` or `.notBuilt` one for geometry that made none, and a `.fitted` one for an
    /// ellipse or spline built as a fit, and a `.tangentsNotUsed` one for a spline of fit points
    /// built without its stored end tangents. Use ``readEntities(from:options:)`` or ``DrawingLoader``
    /// for the entities.
    ///
    /// - Throws: ``DWG/Error``, as ``readEntities(from:options:)`` does.
    static func load(from url: URL) throws -> ShapeLoadResult {
        let parsed = try read(data: Data(contentsOf: url), options: DXFLoader.shapeReadOptions)
        return DXFLoader.shapes(of: parsed.drawing)
    }

    /// The lines of ``Conversion/warnings`` for a drawing read with `options`.
    static func warningLines(for drawing: DXF.Drawing, options: DXF.ReadOptions) -> [String] {
        var lines = DrawingLoader.unreadableWarnings(
            for: drawing, expandedBlocks: options.expandBlocks,
            leftOutPaperSpace: options.skipPaperSpace
        ).map(\.message)
        if drawing.entities.isEmpty { lines.append(DrawingLoader.emptyDrawingMessage) }
        return lines
    }

    /// The drawing in a DWG's bytes, and the version code the file starts with.
    static func read(
        data: Data, options: DXF.ReadOptions
    ) throws -> (drawing: DXF.Drawing, version: String) {
        let drawing = try DWG.read(data: data, options: options)
        return (drawing, String(decoding: data.prefix(6), as: UTF8.self))
    }
}

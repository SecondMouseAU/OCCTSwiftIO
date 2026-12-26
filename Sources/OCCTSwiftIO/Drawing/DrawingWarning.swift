// DrawingWarning.swift
// OCCTSwiftIO
//
// What a read dropped or assumed, as data a consumer can show and never has to guess.

import Foundation

/// One thing about a drawing read that a consumer should not miss.
public struct DrawingWarning: Sendable, Equatable, CustomStringConvertible {
    /// What the warning is about.
    ///
    /// A case is added in a minor release, so switch over it with a `default`: a `switch` without
    /// one stops compiling when a case is added. The first added since v2.0.0 is
    /// ``dimensionSymbolDisagrees``, in v2.3.0; ``mixedPage`` and ``pagesNotRead`` came with PDF,
    /// ``undecodedText`` in v2.7.0, and ``fitted`` in v2.9.0.
    public enum Kind: String, Sendable, Equatable {
        /// Entities of a type with no entity form were not read, by type and layer.
        case skippedEntities
        /// Entities flagged as paper space were read, or left out when asked.
        case paperSpaceEntities
        /// A block reference names a block the file does not define.
        case missingBlock
        /// A block contains itself.
        case blockCycle
        /// Block nesting went past the limit.
        case blockNestingTooDeep
        /// Entities a non-uniform scale could not carry exactly were dropped.
        case notTransformed
        /// References with an extrusion not along z were expanded flat.
        case unsupportedExtrusion
        /// Entities of a type, with an extrusion not along z, were read as if it were.
        case extrusionNotApplied
        /// Block expansion stopped at its size limit, so some references are not expanded.
        case expansionTruncated
        /// The file declares no length unit.
        case unitsNotDeclared
        /// Nothing was read.
        case emptyDrawing
        /// The reader found something in the file that it could not read, so it is not in the
        /// drawing: an entity, a table record or a block, by type.
        ///
        /// Of a DWG only. ``type`` is the DXF type name (`LINE`, `POLYLINE`, `LAYER`,
        /// `BLOCK_RECORD`), or `OBJECT` for one whose type is itself unreadable. An entity of a
        /// block that was expanded counts once for each reference.
        case unreadable
        /// A JWW layer group in use states no scale, so it was read at drawn size; or the drawing
        /// is a PDF page, from which no drawing scale is read, so it is at the size of the sheet.
        case scaleNotStated
        /// The layer groups have different scales; ``count`` is how many different ones.
        ///
        /// For a JWW, the groups in use are each read at their own scale. For a DXF or a DWG read
        /// with ``DrawingLoader/Options/recoversDimensions``, the groups' inferred scales disagree:
        /// none is averaged, and the drawing is not scaled by any.
        case mixedScales
        /// A dimension value that is not a dimension in the drawing: a JWW's, one per value, or,
        /// of a DXF or a DWG read with ``DrawingLoader/Options/recoversDimensions``, a text that
        /// looks like one and that no dimension explains.
        ///
        /// A DXF or a DWG has one per ``DrawingWarning/layer`` and reason, ``DrawingWarning/count``
        /// the number of values, which ``DrawingResult/unexplainedDimensionValues`` lists.
        case unexplainedDimensionValue
        /// A diameter or radius symbol in a recovered dimension's value that its geometry does not
        /// bear out, or a radius symbol on a straight dimension. The dimension is the kind the
        /// geometry gives. A DXF or a DWG read with ``DrawingLoader/Options/recoversDimensions``.
        case dimensionSymbolDisagrees
        /// Entities were read but no edge comes of them, so they are not in the compound
        /// `ShapeLoader` returns: `TEXT`, `DIMENSION`, `HATCH`, `LEADER`, `TOLERANCE`, `SOLID`,
        /// `WIPEOUT` or `3DFACE`, by type and layer.
        ///
        /// `ShapeLoader` only: `DrawingLoader` returns the entities themselves.
        case noEdges
        /// Geometry with no size makes no edge: a line with equal end points, a circle or arc with
        /// no positive radius, a polyline with no vertices or a segment between equal points, an
        /// ellipse with no major axis or sweep, a spline that is one point, by type and layer.
        /// `ShapeLoader` only; ``count`` is entities, or segments for a polyline.
        case degenerate
        /// Geometry with a size made no edge, because OCCT would not make one (a line with an
        /// infinite coordinate), by type and layer. Without a type, edges were made and OCCT could
        /// not join them into a compound. What it counts is not in the compound. `ShapeLoader`
        /// only.
        case notBuilt
        /// An ellipse or a spline that OCCT would not build as the curve itself is in the compound
        /// as lines and circular arcs fitted to it, by type and layer; ``count`` is entities.
        /// `ShapeLoader` only.
        case fitted
        /// A spline of fit points stores an end tangent that was not used, so it is in the
        /// compound as the curve through its fit points alone, by layer; ``count`` is entities.
        /// `ShapeLoader` only.
        case tangentsNotUsed
        /// A PDF page has images and vector content together; ``count`` is how many images, which
        /// are not read. The share of the page they cover is in the message.
        case mixedPage
        /// A PDF has more pages than the one read; ``count`` is how many were not read.
        case pagesNotRead
        /// Strings of a JWW hold bytes that are not CP932, and were read with `U+FFFD` where such a
        /// byte stood; ``count`` is how many strings.
        ///
        /// Every string SwiftJWW decodes counts, a layer or group name among them, which does not
        /// reach the drawing.
        case undecodedText
    }

    public var kind: Kind
    /// The entity type, for the kinds that concern one.
    public var type: String?
    /// The layer, for ``Kind/skippedEntities``, ``Kind/unexplainedDimensionValue``,
    /// ``Kind/dimensionSymbolDisagrees`` and the kinds of the shapes path (``Kind/noEdges``,
    /// ``Kind/degenerate``, ``Kind/notBuilt``, ``Kind/fitted``), or the prefix of a layer group's
    /// layer names, for ``Kind/scaleNotStated``; `nil` when the format does not say.
    ///
    /// A JWW's solid fills are counted without their layer, so it is `nil` for them. A DWG's skipped
    /// entities have the layer SwiftDWG read, or `0` where it could not read one. The entities of
    /// the shapes path's kinds were read, so each has its layer.
    public var layer: String?
    /// How many, in the unit the kind counts: entities, except that the shapes path's
    /// ``Kind/degenerate`` and ``Kind/notBuilt`` count a polyline's segments and a fit's pieces.
    /// ``Kind/fitted`` counts entities: an ellipse or spline built as a fit is one.
    public var count: Int
    public var message: String

    public init(
        kind: Kind, type: String? = nil, layer: String? = nil, count: Int = 1, message: String
    ) {
        self.kind = kind
        self.type = type
        self.layer = layer
        self.count = count
        self.message = message
    }

    public var description: String { message }
}

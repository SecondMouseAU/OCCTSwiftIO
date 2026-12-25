// DrawingResult.swift
// OCCTSwiftIO
//
// What `DrawingLoader.read(from:)` returns, whatever the file format.

import Foundation
@_exported import SwiftDXF

/// A drawing read from any supported format, with where it came from and what was left out.
public struct DrawingResult: Sendable {
    /// The drawing, in one entity model for every format: entities with layers, units and
    /// extents (hatches and leaders are entities), plus block references and the layer and line type
    /// tables.
    ///
    /// `drawing.identities[i]` identifies `drawing.entities[i]`.
    public var drawing: DXF.Drawing
    public var source: DrawingSource
    /// What was skipped by type and layer, could not be read, or was assumed.
    public var warnings: [DrawingWarning]
    /// The dimensions the reader rebuilt from loose pieces, rather than read as dimensions stored
    /// in the file, each with the pieces it was built from.
    ///
    /// A `.dimension` entity whose identity is not here was stored in the file as a dimension.
    /// A JWW always has them; for a DXF or a DWG they are there only when
    /// ``DrawingLoader/Options/recoversDimensions`` was on and loose pieces were found.
    public var rebuiltDimensions: [RebuiltDimension]
    /// The dimension values that are not a `.dimension` in the drawing.
    ///
    /// For a JWW, a value is a top-level text marked with Jw_cad's dimension flags, or the value of
    /// a dimension record that stores no measured points. For a DXF or a DWG read with
    /// ``DrawingLoader/Options/recoversDimensions``, it is a text that looks like a dimension's
    /// value, beside a dimension line or on a layer where one was rebuilt, that no dimension
    /// explains. Each stays in the drawing as a loose text, and is warned of with
    /// ``DrawingWarning/Kind/unexplainedDimensionValue``: a JWW's each in a warning of its own, a
    /// DXF's or a DWG's counted in one for its layer and reason.
    public var unexplainedDimensionValues: [UnexplainedDimensionValue]
    /// The scale of each JWW layer group that holds part of the drawing.
    ///
    /// The reader has multiplied each one out, so the drawing is at full size. Empty for a DXF or
    /// a DWG, whose scale is inferred (``inferredScales``) and not applied, and for a PDF.
    public var layerGroupScales: [LayerGroupScale]
    /// The scale each layer group of a DXF or a DWG appears to have been drawn at, inferred from
    /// the values of its dimensions, with how many values support it and how many do not.
    ///
    /// Only for a DXF or a DWG read with ``DrawingLoader/Options/recoversDimensions``; empty
    /// otherwise, and for a JWW, which states its scales (``layerGroupScales``). It is an
    /// inference, and **the drawing is not scaled by it**: the lengths in ``drawing`` are as drawn,
    /// so a drawing at 1:80 has them at one eightieth. The groups are never averaged: when they
    /// disagree each keeps its own, and there is a ``DrawingWarning/Kind/mixedScales`` warning.
    /// A group is the `0` of a Jw_cad layer `0-E`, and otherwise the layer's name.
    public var inferredScales: [DXF.DimensionRebuild.ScaleEstimate]

    /// The one scale the drawing appears to have been drawn at, as a multiplier (80 for 1:80);
    /// `nil` when no layer group has one and when the groups disagree.
    ///
    /// The groups agree when SwiftDXF finds no disagreement, which it allows up to 1%; then it is
    /// the scale of the group with the most supporting values (the first of equals). Multiply a
    /// length of ``drawing`` by it to read the length at full size. It is an inference and is
    /// offered, not applied. Set together with ``inferredScales``; `nil` for a JWW.
    public var inferredScale: Double?

    /// The dashed lines of a PDF that were recovered from short solid strokes, in the order of
    /// their entities.
    ///
    /// Some writers draw each dash of a dashed line as a solid stroke of its own. With
    /// ``DrawingLoader/Options/recoversPDFDashedLines``, which is on by default, each row of them
    /// that OCCTSwiftPDF takes for one dashed line is here: `entities` is the range of its
    /// strokes in `drawing.entities`, `lineType` the name written on each of them in
    /// `drawing.entityLineTypes`, and `dashes`, `gap` and `measured` what was measured. An entity
    /// in a range, here, in ``recoveredDashedArcs``, in ``recoveredDashedEllipses`` or in
    /// ``recoveredDashedStrokes``, was stroked solid, and its line type is an inference. One
    /// with a `PDF_` line type that is in no range of the four was stroked with that dash
    /// pattern in the file (OCCTSwiftPDF 0.11.0; until then dashes that pass for an arc of a
    /// circle and fit an ellipse better were marked and in no list). Empty for the other
    /// formats, and for a PDF read with the option off.
    ///
    /// A stroke of no length that follows the row (a move and a line to one point, which a
    /// writer draws where a dash is cut to nothing and where the line ends) is in the range and
    /// has the line type too (OCCTSwiftPDF 0.8.0). So `strokes` can be longer than `dashes`,
    /// `end` can lie on that point, past the last dash, and a name can have a `0` in it
    /// (`PDF_2100_1100_0_1100`, a dash of no length). The entity is a `.line` whose ends are one
    /// point; the shapes path makes no edge of it.
    public var recoveredDashedLines: [PDF.DashedLine]

    /// The dashed circles and arcs of a PDF that were recovered from short solid strokes, in the
    /// order of their entities.
    ///
    /// The same option governs them (``DrawingLoader/Options/recoversPDFDashedLines``), and each
    /// is to a circle or an arc what an entry of ``recoveredDashedLines`` is to a line:
    /// `entities` is the range of its strokes in `drawing.entities`, `lineType` the name written
    /// on each of them, and `center`, `radius`, `shape`, `startDeg` and `endDeg` the circle
    /// OCCTSwiftPDF fitted to the row. The strokes stay the lines and polylines they are: no
    /// `CIRCLE` or `ARC` is put in their place. A `PDF_` line type is an inference where its
    /// entity is in a range here, in ``recoveredDashedLines``, in
    /// ``recoveredDashedEllipses`` or in ``recoveredDashedStrokes``, so read all four. Empty
    /// for the other formats, and for a PDF read with the option off.
    ///
    /// A stroke of no length that follows the row is in the range, as for a line (OCCTSwiftPDF
    /// 0.8.0), and the end of the arc can lie on it, past the last dash: `endDeg`, or
    /// `startDeg` for an arc that was drawn clockwise, since the two are given counter-clockwise.
    public var recoveredDashedArcs: [PDF.DashedArc]

    /// The whole dashed ellipses of a PDF that were recovered from short solid strokes, in the
    /// order of their entities.
    ///
    /// The same option governs them (``DrawingLoader/Options/recoversPDFDashedLines``), and each
    /// is to an ellipse what an entry of ``recoveredDashedArcs`` is to a circle (OCCTSwiftPDF
    /// 0.9.0): `entities` is the range of its strokes in `drawing.entities`, `lineType` the one
    /// name written on each of them, and `center`, `majorAxis`, `semiMajor` and `semiMinor` the
    /// ellipse OCCTSwiftPDF fitted to the row, with `spacing` saying what the dashes and gaps
    /// were measured along. The strokes stay the lines and polylines they are: no `ELLIPSE` is
    /// put in their place, so the shapes path builds no ellipse edge of one, and this list is
    /// what says which strokes are one ellipse. An ellipse is never in
    /// ``recoveredDashedArcs`` or ``recoveredDashedLines`` as well. Empty for the other formats,
    /// and for a PDF read with the option off.
    ///
    /// Only dashes that go all the way round one ellipse are listed. Dashes along an arc of an
    /// ellipse are not, and where they would pass for an arc of a circle that an ellipse fits
    /// better, they are an entry of ``recoveredDashedStrokes``: the strokes have the dashed
    /// line type and nothing names the curve. Every ellipse OCCTSwiftPDF measured the rules on
    /// is from one family of sheets through one writer.
    public var recoveredDashedEllipses: [PDF.DashedEllipse]

    /// The runs of dashes of a PDF that were recovered from short solid strokes and given a
    /// line type and no shape, in the order of their entities.
    ///
    /// The same option governs them (``DrawingLoader/Options/recoversPDFDashedLines``). Each is
    /// a run of strokes that OCCTSwiftPDF took for one run of dashes without saying what curve
    /// they lie on (OCCTSwiftPDF 0.11.0), which may be a piece of an ellipse, or dashes that
    /// run from one curve on to the next: `entities` is the range of its strokes in
    /// `drawing.entities`, `lineType` the name written on each of them, `strokes` their
    /// identities, and `dashes`, `gap` and `measured` what was measured. `reason` says why no
    /// shape is given. The one reason there is today is `ellipseFitsBetter`: one circle passes
    /// within the tolerance of every stroke and an ellipse fits them markedly better, so the
    /// run is no entry of ``recoveredDashedArcs``, and an arc of an ellipse is not recovered.
    /// `circleCenter`, `circleRadius` and `circleResidual` are the circle that was refused,
    /// which the dashes and the gap are measured along. It is not the shape of the run, and
    /// nothing here builds a curve of it: the strokes stay the lines and polylines they are,
    /// and the shapes path makes straight edges of them.
    ///
    /// With this list every entity whose line type the option changes is in exactly one range
    /// of ``recoveredDashedLines``, ``recoveredDashedArcs``, ``recoveredDashedEllipses`` or
    /// this list, so a `PDF_` line type on an entity in none of the four is one the file
    /// states. Empty for the other formats, and for a PDF read with the option off.
    public var recoveredDashedStrokes: [PDF.DashedStrokes]

    public init(
        drawing: DXF.Drawing, source: DrawingSource, warnings: [DrawingWarning],
        rebuiltDimensions: [RebuiltDimension] = [],
        unexplainedDimensionValues: [UnexplainedDimensionValue] = [],
        layerGroupScales: [LayerGroupScale] = [],
        inferredScales: [DXF.DimensionRebuild.ScaleEstimate] = [], inferredScale: Double? = nil,
        recoveredDashedLines: [PDF.DashedLine] = [],
        recoveredDashedArcs: [PDF.DashedArc] = [],
        recoveredDashedEllipses: [PDF.DashedEllipse] = [],
        recoveredDashedStrokes: [PDF.DashedStrokes] = []
    ) {
        self.drawing = drawing
        self.source = source
        self.warnings = warnings
        self.rebuiltDimensions = rebuiltDimensions
        self.unexplainedDimensionValues = unexplainedDimensionValues
        self.layerGroupScales = layerGroupScales
        self.inferredScales = inferredScales
        self.inferredScale = inferredScale
        self.recoveredDashedLines = recoveredDashedLines
        self.recoveredDashedArcs = recoveredDashedArcs
        self.recoveredDashedEllipses = recoveredDashedEllipses
        self.recoveredDashedStrokes = recoveredDashedStrokes
    }
}

extension DrawingResult {
    /// A dimension the reader built from loose pieces, not one stored in the file as a dimension.
    public struct RebuiltDimension: Sendable, Equatable {
        /// The identity of the `.dimension` entity in ``DrawingResult/drawing``.
        public var identity: DXF.Identity
        /// The loose pieces the dimension was built from, in file order.
        ///
        /// A piece can belong to more than one dimension: a chain of dimensions shares one
        /// dimension line, and neighbours share an arrow point and an extension line.
        ///
        /// For a JWW only: each piece has the role SwiftJWW's recovery gave it. A dimension
        /// recovered from a DXF or a DWG has none here, because its pieces are entities of the
        /// drawing and not elements of a JWW file: it names them in ``pieceIdentities`` and gives
        /// the role of each in ``pieceKinds``.
        public var pieces: [Piece]
        /// The identities of the entities of ``DrawingResult/drawing`` the dimension was built
        /// from, as SwiftDXF's rebuild names them: the value text first, then copies of it, then
        /// the dimension line pieces, extension lines and end marks in the order of the drawing,
        /// or the line and then the circle or arc of a diameter or radius.
        ///
        /// For a DXF or a DWG only; ``pieceKinds`` says what each is. A JWW's pieces are in
        /// ``pieces``, where they are not entities of the drawing.
        public var pieceIdentities: [DXF.Identity]
        /// What each of ``pieceIdentities`` is to the dimension.
        ///
        /// `pieceKinds[i]` is the kind of `pieceIdentities[i]`. For a DXF or a DWG only; empty for a
        /// JWW. The role is SwiftDXF's (`DXF.Dimension.Rebuilt.roles`, from SwiftDXF 0.7.0), mapped one
        /// to one, and nothing here works one out. It is empty when SwiftDXF gave no roles or not
        /// one for each piece, so check that the counts agree before pairing the two.
        ///
        /// The names are SwiftJWW's (an end mark is `arrowPoint`, a circle or arc `circle`), but
        /// **SwiftDXF's rules are not SwiftJWW's**, so the two routes need not give the same kind
        /// to the same piece: SwiftDXF's extension line touches or crosses the dimension line at
        /// an end at about 17 degrees or more, and a short line across it is an end mark, where
        /// SwiftJWW's ends on an arrow point at any angle but parallel. The order differs too (a
        /// JWW's ``pieces`` are in file order, these are the value text, its copies, then the
        /// drawing's order): compare by kind and identity, not by position. A dimension has no
        /// fixed number of `arrowPoint`s, not two as a JWW's: an end mark is one entity or several,
        /// and there can be none, when extension lines alone mark the ends. There are no
        /// ``Piece/points``, ``Piece/layer`` or ``Piece/elementIndex`` for a DXF piece: read the
        /// entity the identity names.
        public var pieceKinds: [Piece.Kind]

        public init(
            identity: DXF.Identity, pieces: [Piece] = [], pieceIdentities: [DXF.Identity] = [],
            pieceKinds: [Piece.Kind] = []
        ) {
            self.identity = identity
            self.pieces = pieces
            self.pieceIdentities = pieceIdentities
            self.pieceKinds = pieceKinds
        }

        /// One loose element of the file that a rebuilt dimension was built from.
        public struct Piece: Sendable, Equatable {
            /// What the piece is in the dimension.
            ///
            /// A case is added in a minor release, as ``DrawingWarning/Kind``'s is, so switch over
            /// it with a `default`: a `switch` without one stops compiling when a case is added.
            /// The first added since the type came with v2.0.0 is ``circle``, in v2.4.0.
            public enum Kind: String, Sendable, Equatable {
                /// The text that states the value, such as `1,930`.
                case valueText
                /// Another copy of the value text, stored at the same place.
                case valueTextCopy
                /// One of the two points the dimension measures between.
                ///
                /// From a DXF or a DWG, an end mark: a `POINT`, a dot, an arrowhead or a tick, of
                /// one entity or several, so a dimension can have any number of them, or none when
                /// extension lines alone mark its ends.
                case arrowPoint
                /// A line parallel to the dimension, which can run past the arrow points.
                case dimensionLine
                /// A line at an angle to the dimension, which ends on an arrow point.
                ///
                /// From a DXF or a DWG it is SwiftDXF's rule, not this one: see ``RebuiltDimension/pieceKinds``.
                case extensionLine
                /// The circle or arc a diameter or radius measures: a `CIRCLE` or an `ARC`.
                ///
                /// Only from a DXF or a DWG, since SwiftJWW rebuilds linear dimensions only.
                case circle
            }

            public var kind: Kind
            /// Where the piece is, at full size: both ends of a line, the one point of an arrow
            /// point, and the insertion point of a value text.
            public var points: [DXF.Point]
            /// The layer it is on, such as `0-E`.
            public var layer: String
            /// The index of the element in the JWW file's top-level elements.
            public var elementIndex: Int

            public init(kind: Kind, points: [DXF.Point], layer: String, elementIndex: Int) {
                self.kind = kind
                self.points = points
                self.layer = layer
                self.elementIndex = elementIndex
            }
        }
    }

    /// A dimension value that is not a `.dimension` in the drawing, kept as a loose text.
    public struct UnexplainedDimensionValue: Sendable, Equatable {
        /// The value as written, such as `1,930` or `R5`.
        public var text: String
        /// Where the text is: at full size for a JWW, as drawn for a DXF or a DWG.
        public var position: DXF.Point
        /// The layer it is on, such as `0-E`.
        public var layer: String

        public init(text: String, position: DXF.Point, layer: String) {
            self.text = text
            self.position = position
            self.layer = layer
        }
    }

    /// The scale a JWW layer group was drawn at.
    public struct LayerGroupScale: Sendable, Equatable {
        /// The group number, 0 to 15.
        public var group: Int
        /// The scale denominator the group's lengths were multiplied by.
        ///
        /// It is 80 for a group drawn at 1:80, and 1 for a group that states no usable scale,
        /// which has a ``DrawingWarning/Kind/scaleNotStated`` warning.
        public var scale: Double

        public init(group: Int, scale: Double) {
            self.group = group
            self.scale = scale
        }

        /// The start of the names of the group's layers, such as `0-`.
        ///
        /// A JWW layer is named `<group>-<layer>` in hexadecimal, so the layers of group 0 are
        /// `0-0` to `0-F`. The members of an expanded block keep their own layers but take the
        /// scale of the group of the reference that places them.
        public var layerNamePrefix: String { String(group, radix: 16, uppercase: true) + "-" }
    }
}

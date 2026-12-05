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
    /// explains. Each stays in the drawing as a loose text, and has a
    /// ``DrawingWarning/Kind/unexplainedDimensionValue`` warning.
    public var unexplainedDimensionValues: [UnexplainedDimensionValue]
    /// The scale of each JWW layer group that holds part of the drawing.
    ///
    /// The reader has multiplied each one out, so the drawing is at full size. Empty for a DXF or
    /// a DWG, whose scale is inferred (``inferredScales``) and not applied.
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

    public init(
        drawing: DXF.Drawing, source: DrawingSource, warnings: [DrawingWarning],
        rebuiltDimensions: [RebuiltDimension] = [],
        unexplainedDimensionValues: [UnexplainedDimensionValue] = [],
        layerGroupScales: [LayerGroupScale] = [],
        inferredScales: [DXF.DimensionRebuild.ScaleEstimate] = [], inferredScale: Double? = nil
    ) {
        self.drawing = drawing
        self.source = source
        self.warnings = warnings
        self.rebuiltDimensions = rebuiltDimensions
        self.unexplainedDimensionValues = unexplainedDimensionValues
        self.layerGroupScales = layerGroupScales
        self.inferredScales = inferredScales
        self.inferredScale = inferredScale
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
        /// recovered from a DXF or a DWG has none, and names its pieces in ``pieceIdentities``.
        public var pieces: [Piece]
        /// The identities of the entities of ``DrawingResult/drawing`` the dimension was built
        /// from, as SwiftDXF's rebuild names them: the value text first, then the dimension line
        /// pieces, extension lines and end marks, or the circle or arc.
        ///
        /// For a DXF or a DWG only, and without roles: SwiftDXF does not say which of the lines is
        /// the dimension line and which an extension line, and this package does not decide it. A
        /// JWW's pieces are in ``pieces``, where they are not entities of the drawing.
        public var pieceIdentities: [DXF.Identity]

        public init(
            identity: DXF.Identity, pieces: [Piece] = [], pieceIdentities: [DXF.Identity] = []
        ) {
            self.identity = identity
            self.pieces = pieces
            self.pieceIdentities = pieceIdentities
        }

        /// One loose element of the file that a rebuilt dimension was built from.
        public struct Piece: Sendable, Equatable {
            /// What the piece is in the dimension.
            public enum Kind: String, Sendable, Equatable {
                /// The text that states the value, such as `1,930`.
                case valueText
                /// Another copy of the value text, stored at the same place.
                case valueTextCopy
                /// One of the two points the dimension measures between.
                case arrowPoint
                /// A line parallel to the dimension, which can run past the arrow points.
                case dimensionLine
                /// A line at an angle to the dimension, which ends on an arrow point.
                case extensionLine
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

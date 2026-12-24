// DrawingEdgeSource.swift
// OCCTSwiftIO
//
// Which entity of a drawing an edge of its compound came from (#143), so that a caller of the
// shapes path can ask the drawing for the edge's layer, identity and line type. The account of it
// is in `docs/reference/ShapeLoader.md`.

import OCCTSwift

/// The entity of a drawing that one edge of its compound was made from.
public struct DrawingEdgeSource: Hashable, Sendable {
    /// The index of the entity in the `entities` of ``ShapeLoadResult/drawing``.
    public var entityIndex: Int

    /// Which of the entity's edges this is, from 0.
    ///
    /// For a polyline, the index of the segment, which starts at the vertex of that index. For an
    /// ellipse or a spline in the compound as fitted lines and arcs, the place of the piece along
    /// the curve. For a spline closed by a line, 1 is that line. Otherwise 0.
    public var piece: Int

    /// The layer of the entity, as the drawing has it.
    public var layer: String

    public init(entityIndex: Int, piece: Int = 0, layer: String = "0") {
        self.entityIndex = entityIndex
        self.piece = piece
        self.layer = layer
    }
}

/// The sources of the edges `DXFLoader.shapes(of:)` keeps, in the order it keeps them.
struct EdgeSourceList {
    /// The entity being turned into edges.
    var entityIndex = 0
    private(set) var edges: [DrawingEdgeSource] = []

    /// Records `shape` as coming from the current entity, when it is an edge: the vertex of a
    /// `POINT` is in the compound and is not one.
    mutating func add(_ shape: Shape, piece: Int, layer: String) {
        guard shape.shapeType == .edge else { return }
        edges.append(DrawingEdgeSource(entityIndex: entityIndex, piece: piece, layer: layer))
    }
}

// DXFLoader.swift
// OCCTSwiftIO
//
// Loads DXF (AutoCAD Drawing Interchange Format), a 2D vector drawing, into OCCT geometry. Like JWW,
// DXF is not a B-Rep solid or a mesh; it's lines, arcs/circles, ellipses, points and text in a plane.
// We map the drawable curve entities to OCCT edges (in the Z=0 plane) and return them as one compound
// `Shape`. A spline is a B-spline edge and an ellipse an ellipse edge (`DXFLoader+Curves.swift`); a
// spline that is exactly a line or a circle is that, and one OCCT will not build as its own curve
// is fitted to lines and circular arcs within a tolerance and counted. Text is not converted to
// geometry (it would need font outlines), and nor are dimensions, hatches, leaders, tolerance
// frames, solid fills, wipeouts or 3D faces: each is counted in a `.noEdges` warning. Geometry with
// no size, and geometry OCCT makes no edge of, is counted in a `.degenerate` or `.notBuilt`
// warning, a curve built as a fit in a `.fitted` one, and a fit-point spline built without the
// end tangents it stores in a `.tangentsNotUsed` one. Block references are expanded, and what
// the read left out is returned as `DrawingWarning`s.
// Reading is delegated to SwiftDXF, which is validated bit-exact against the ezdxf reference reader.

import Foundation
import OCCTSwift
// Re-export so `import OCCTSwiftIO` brings the DXF entity model (DXF.Drawing / DXF.Entity, with TEXT
// strings, per-entity layers, $INSUNITS and extents) into scope: that entity model is the primary
// deliverable; the OCCT `Shape` compound below is the optional convenience.
@_exported import SwiftDXF

public enum DXFLoader {

    /// Read a DXF file into the neutral SwiftDXF entity model (geometry + TEXT + layers + header).
    ///
    /// This is the entity-level surface; use ``load(from:)`` (or `ShapeLoader`) for the OCCT
    /// compound.
    public static func readEntities(
        from url: URL, options: DXF.ReadOptions = .init()
    ) throws -> DXF.Drawing {
        try DXF.read(contentsOf: url, options: options)
    }

    /// How `ShapeLoader` reads a DXF, a DWG or a JWW: with block references expanded, as
    /// `DrawingLoader` does, so the geometry in a block is in the compound and the two loaders
    /// agree on what a drawing holds (#70).
    ///
    /// The visible attributes of a reference, and the constant ones of its block, come through as
    /// `TEXT` as well, so that the `.noEdges` warning counts them: SwiftDXF 0.6 keeps an attribute
    /// off the entities otherwise, and a drawing's drawn text would be counted short.
    static let shapeReadOptions = DXF.ReadOptions(expandBlocks: true, expandAttributes: true)

    static func load(from url: URL) throws -> ShapeLoadResult {
        shapes(of: try DXF.read(contentsOf: url, options: shapeReadOptions))
    }

    /// One compound of curve edges for a drawing, whichever format it was read from, and the
    /// warnings of the read.
    ///
    /// Shared by the DXF, DWG and JWW loaders: all three come back as the same `DXF.Drawing`.
    /// `drawing` is expected to have its block references expanded, as `DrawingLoader` reads one
    /// by default and the loaders here do (`shapeReadOptions`): a block left on its reference
    /// makes no edge, and what could not be read inside its definition is not warned of. The
    /// warnings are
    /// `DrawingLoader`'s for such a read, and then a `.noEdges` warning for each type and layer of
    /// entity that was read and has no edges here, and a `.degenerate` or `.notBuilt` one for
    /// each drawable entity, segment or piece that made none, and a `.fitted` one for each ellipse
    /// or spline built as fitted lines and arcs because OCCT would not build its curve, and a
    /// `.tangentsNotUsed` one for each spline of fit points built without its stored end tangents.
    ///
    /// The result holds `drawing` and, for each edge of the compound, the entity it came from
    /// (``ShapeLoadResult/edgeSources``). This is also how a drawing `DrawingLoader` read, a
    /// PDF's among them, becomes edges.
    public static func shapes(of drawing: DXF.Drawing) -> ShapeLoadResult {
        shapes(of: drawing, curves: DXFLoader.trueEdges(of:tolerance:))
    }

    /// ``shapes(of:)`` with the maker of the edges of an ellipse or a spline given: a test gives
    /// it one that fails.
    static func shapes(of drawing: DXF.Drawing, curves: CurveMaker) -> ShapeLoadResult {
        var shapes: [Shape] = []
        var sources = EdgeSourceList()
        var noEdges = NoEdgeTally()
        var dropped = DroppedTally()

        let deg = Double.pi / 180
        let tolerance = fitTolerance(of: drawing)

        /// Keeps `edge`, or counts that it could not be made.
        func keep(
            _ edge: Shape?, type: String, layer: String, unit: DroppedTally.Unit = .entities,
            piece: Int = 0
        ) {
            if let edge {
                shapes.append(edge)
                sources.add(edge, piece: piece, layer: layer)
            } else {
                dropped.add(.notBuilt, type: type, layer: layer, unit: unit)
            }
        }

        /// Keeps the edges of an ellipse or a spline: its own curve, or where OCCT will not build
        /// that, the lines and arcs it is fitted to, counted so that the approximation is told.
        func keepCurve(of entity: DXF.Entity, type: String, layer: String) {
            switch curves(entity, tolerance) {
            case .edges(let edges):
                shapes.append(contentsOf: edges)
                for (piece, edge) in edges.enumerated() {
                    sources.add(edge, piece: piece, layer: layer)
                }
            case .edgesWithoutTangents(let edges):
                shapes.append(contentsOf: edges)
                for (piece, edge) in edges.enumerated() {
                    sources.add(edge, piece: piece, layer: layer)
                }
                dropped.add(.tangentsNotUsed, type: type, layer: layer)
            case .noSize:
                dropped.add(.noSize, type: type, layer: layer)
            case .notBuilt:
                // Lines and circular arcs within `tolerance`, the fit SwiftDXF's contour layer
                // makes (#75). A JWW's elliptical arcs come here too, as SwiftJWW writes them as
                // ELLIPSE.
                let pieces = entity.fitted(tolerance: tolerance)?.pieces ?? []
                if pieces.isEmpty {
                    dropped.add(.noFit, type: type, layer: layer)
                    return
                }
                // Fitted only if a piece of the fit made an edge: an entity none of whose pieces
                // OCCT builds is not in the compound, and its pieces are counted as not built.
                let before = shapes.count
                for (index, piece) in pieces.enumerated() {
                    keep(
                        edge(for: piece.segment), type: type, layer: layer, unit: .pieces,
                        piece: index)
                }
                if shapes.count > before {
                    dropped.add(.fitted, type: type, layer: layer)
                }
            }
        }

        for (index, entity) in drawing.entities.enumerated() {
            sources.entityIndex = index
            switch entity {
            case .line(let a, let b, let layer, _):
                if samePlace(a, b) {
                    dropped.add(.noLength, type: "LINE", layer: layer)
                } else {
                    keep(PlanarEdge.line(from: a, to: b), type: "LINE", layer: layer)
                }

            case .circle(let c, let r, let layer, _):
                if r > 0 {
                    keep(
                        PlanarEdge.arc(center: c, radius: r, from: 0, to: 2 * .pi),
                        type: "CIRCLE", layer: layer)
                } else {
                    dropped.add(.noRadius, type: "CIRCLE", layer: layer)
                }

            case .arc(let c, let r, let startDeg, let endDeg, let layer, _):
                guard r > 0 else {
                    dropped.add(.noRadius, type: "ARC", layer: layer)
                    continue
                }
                // DXF arcs sweep CCW from start to end (degrees); unwrap so the end exceeds the start.
                let p1 = startDeg * deg
                var p2 = endDeg * deg
                if p2 <= p1 { p2 += 2 * .pi }
                keep(
                    PlanarEdge.arc(center: c, radius: r, from: p1, to: p2),
                    type: "ARC", layer: layer)

            case .point(let p, let layer, _):
                keep(PlanarEdge.vertex(at: p), type: "POINT", layer: layer)

            case .polyline(let verts, let closed, let layer, _):
                guard verts.count >= 2 else {
                    if let v = verts.first {
                        keep(PlanarEdge.vertex(at: v.point), type: "POLYLINE", layer: layer)
                    } else {
                        dropped.add(.noVertices, type: "POLYLINE", layer: layer)
                    }
                    continue
                }
                let n = verts.count
                let segs = closed ? n : n - 1
                for i in 0..<segs {
                    let a = verts[i]
                    let b = verts[(i + 1) % n]
                    if samePlace(a.point, b.point) {
                        // A closed polyline that repeats its first vertex is ordinary, as it is to
                        // SwiftDXF, so its closing segment is not counted.
                        if !(closed && i == n - 1) {
                            dropped.add(.noLength, type: "POLYLINE", layer: layer, unit: .segments)
                        }
                        continue
                    }
                    let edge =
                        abs(a.bulge) < 1e-12
                        ? PlanarEdge.line(from: a.point, to: b.point)
                        : bulgeArc(a.point, b.point, bulge: a.bulge)
                    keep(edge, type: "POLYLINE", layer: layer, unit: .segments, piece: i)
                }

            case .ellipse(_, _, _, _, _, let layer, _):
                keepCurve(of: entity, type: "ELLIPSE", layer: layer)

            case .spline(let spline):
                keepCurve(of: entity, type: "SPLINE", layer: spline.layer)

            case .text, .dimension, .hatch, .leader, .tolerance, .solid, .wipeout, .face3D:
                // Annotation (text, dimension, leader, tolerance frame), fill (hatch, solid), mask
                // (wipeout) and 3D face: no drawable curve of their own here. Counted, not dropped
                // without a word.
                noEdges.add(entity)
            }
        }

        let compound = joined(shapes, counting: &dropped)
        let warnings =
            DrawingLoader.warnings(for: drawing, expandedBlocks: true)
            + noEdges.warnings + dropped.warnings
        guard let compound else {
            return ShapeLoadResult(shapesWithColors: [], warnings: warnings, drawing: drawing)
        }
        return ShapeLoadResult(
            shapesWithColors: [(shape: compound, color: nil)], warnings: warnings,
            drawing: drawing, edgeSources: sources.edges)
    }

    /// Whether two points are the same in the plane the shapes path works in: z is not used.
    private static func samePlace(_ a: DXF.Point, _ b: DXF.Point) -> Bool {
        a.x == b.x && a.y == b.y
    }

    /// The compound of `shapes`, or `nil`, with the edges that were made counted as lost.
    ///
    /// `join` is `Shape.compound`; a test gives it one that fails.
    static func joined(
        _ shapes: [Shape], counting dropped: inout DroppedTally,
        join: ([Shape]) -> Shape? = { Shape.compound($0) }
    ) -> Shape? {
        let compound = join(shapes)
        if compound == nil { dropped.addUnjoined(shapes.count) }
        return compound
    }

    /// The circular-arc edge for a bulged polyline segment, through the contour layer's segment
    /// geometry (`bulge = tan(sweep / 4)`, positive counter-clockwise).
    private static func bulgeArc(_ a: DXF.Point, _ b: DXF.Point, bulge: Double) -> Shape? {
        let segment = DXF.Contour.Segment(
            start: DXF.Point2(a.x, a.y), end: DXF.Point2(b.x, b.y), bulge: bulge)
        return edge(for: segment)
    }

    /// The fit tolerance: one ten-thousandth of the drawing's diagonal.
    ///
    /// Relative to the drawing so it holds in any unit; the shapes path works in the drawing's own.
    private static func fitTolerance(of drawing: DXF.Drawing) -> Double {
        guard let b = drawing.bounds else { return 1e-6 }
        let diagonal =
            ((b.max.x - b.min.x) * (b.max.x - b.min.x)
            + (b.max.y - b.min.y) * (b.max.y - b.min.y)).squareRoot()
        return max(diagonal * 1e-4, 1e-9)
    }
}

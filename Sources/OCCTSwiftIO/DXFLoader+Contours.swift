// DXFLoader+Contours.swift
// OCCTSwiftIO
//
// Planar faces with holes from a DXF drawing. Chaining, nesting, unit conversion and the fitting of
// ellipses and splines are SwiftDXF's (`Drawing.contours`, OCCT-free); this file turns its segments
// into OCCT edges, wires and faces. An ellipse or a spline whose fit is found on a loop is an edge
// of its own there (#136): `DXFLoader+ContourCurves.swift` finds it and
// `DXFLoader+ContourBoundary.swift` builds the wire.

import Foundation
import OCCTSwift
import SwiftDXF

extension DXFLoader {

    /// Read a DXF file and build a planar face per closed region, holes subtracted.
    public static func loadContours(
        from url: URL, options: DXF.Contour.Options = .init()
    ) throws -> DXFContourResult {
        contourFaces(of: try DXF.read(contentsOf: url), options: options)
    }

    /// Build a planar face per closed region of an already-read drawing.
    public static func contourFaces(
        of drawing: DXF.Drawing, options: DXF.Contour.Options = .init()
    ) -> DXFContourResult {
        contourFaces(of: drawing, options: options, curves: DXFLoader.trueEdges(of:))
    }

    /// ``contourFaces(of:options:)``, given what makes the edges of an ellipse or a spline.
    static func contourFaces(
        of drawing: DXF.Drawing, options: DXF.Contour.Options, curves: ContourCurveMaker
    ) -> DXFContourResult {
        let contours = drawing.contours(options)
        let found = ContourCurves(drawing: drawing, contours: contours, options: options)
        var faces: [DXFContourFace] = []
        var unbuilt: [DXF.Contour.Shape] = []
        // Largest outer area first, ties in SwiftDXF's order, whatever order it returns.
        let ordered = contours.shapes.enumerated().sorted {
            ($0.element.outer.area, $1.offset) > ($1.element.outer.area, $0.offset)
        }
        for (index, shape) in ordered {
            let built = face(for: shape, at: index, of: drawing, found: found, curves: curves)
            if let built {
                faces.append(built)
            } else {
                unbuilt.append(shape)
            }
        }
        return DXFContourResult(
            faces: faces, unbuilt: unbuilt, openChains: contours.openChains,
            warnings: contours.warnings, unit: contours.unit, unitScale: contours.unitScale,
            maxFitDeviation: contours.maxFitDeviation)
    }

    /// The OCCT edge for one contour segment: a line, or a true circular arc.
    ///
    /// Arcs are built counter-clockwise between their two end angles whatever the segment's own
    /// direction; the wire assembly takes care of orientation.
    static func edge(for segment: DXF.Contour.Segment) -> Shape? {
        guard segment.isArc, let center = segment.center, let radius = segment.radius,
            let startAngle = segment.startAngle
        else {
            return PlanarEdge.line(from: segment.start, to: segment.end)
        }
        let endAngle = startAngle + segment.sweep
        return PlanarEdge.arc(
            center: center, radius: radius, from: min(startAngle, endAngle),
            to: max(startAngle, endAngle))
    }

    /// The edge of a segment, going the way the segment does.
    ///
    /// ``edge(for:)`` builds an arc counter-clockwise; one that bulges clockwise is turned about.
    /// A wire goes the way of its first edge, so a loop that starts with such an arc went
    /// clockwise before this.
    static func directedEdge(for segment: DXF.Contour.Segment) -> Edge? {
        guard let shape = edge(for: segment) else { return nil }
        guard segment.isArc, segment.bulge < 0 else { return Edge(shape) }
        return shape.reversed.flatMap { Edge($0) }
    }

    /// The wire of a loop's lines and arcs, its ellipses and splines as SwiftDXF fitted them.
    static func wire(for loop: DXF.Contour.Loop) -> Wire? {
        var edges: [Edge] = []
        for segment in loop.segments {
            guard let edge = directedEdge(for: segment) else { return nil }
            edges.append(edge)
        }
        return Wire.wireFromEdges(edges)
    }

    /// The face of `shape`, the one at `index` of the contours of `drawing`.
    ///
    /// The face has its ellipses and splines as edges where every loop and the face build so and
    /// the face is valid; else it is the face of the fit, as it was before #136, and says so.
    private static func face(
        for shape: DXF.Contour.Shape, at index: Int, of drawing: DXF.Drawing,
        found: ContourCurves, curves: ContourCurveMaker
    ) -> DXFContourFace? {
        typealias Fitted = DXFContourFace.FittedCurve
        func fitted(_ entityIndex: Int, _ reason: Fitted.Reason) -> Fitted {
            Fitted(
                entity: drawing.identity(ofEntityAt: entityIndex), entityIndex: entityIndex,
                reason: reason)
        }
        var boundaries: [LoopBoundary] = []
        var kept: [Fitted] = []
        for (l, loop) in shape.loops.enumerated() {
            let key = LoopKey(shape: index, loop: l)
            guard
                let boundary = boundary(
                    of: loop, runs: found.runs[key] ?? [], reach: found.reach, curves: curves)
            else { return nil }
            boundaries.append(boundary)
            kept += boundary.refused.map { fitted($0.run.entityIndex, $0.reason) }
        }
        let placed = boundaries.flatMap(\.placed)
        // An entity that the boundary has two stretches of is named once.
        var named = Set<Int>()
        let identities = placed.filter { named.insert($0.entityIndex).inserted }
            .map { drawing.identity(ofEntityAt: $0.entityIndex) }
        let wires = boundaries.map(\.wire)
        let face = Shape.face(outer: wires[0], holes: Array(wires.dropFirst()))
        if let face, placed.isEmpty || face.isValid {
            return DXFContourFace(
                face: face, outerWire: wires[0], holeWires: Array(wires.dropFirst()),
                contour: shape,
                trueCurves: identities,
                fittedCurves: kept)
        }
        guard !placed.isEmpty else { return nil }
        // The face of the fit, which is what there was before the curves were placed. It is the
        // face when it is valid and the one with the curves is not: a drawing whose region is
        // not valid either way (an outline that crosses itself) keeps its curves.
        var fits: [Wire] = []
        for loop in shape.loops {
            guard let wire = wire(for: loop) else { return nil }
            fits.append(wire)
        }
        let fit = Shape.face(outer: fits[0], holes: Array(fits.dropFirst()))
        if let face, !(fit?.isValid ?? false) {
            return DXFContourFace(
                face: face, outerWire: wires[0], holeWires: Array(wires.dropFirst()),
                contour: shape,
                trueCurves: identities,
                fittedCurves: kept)
        }
        guard let fit else { return nil }
        kept += placed.map { fitted($0.entityIndex, .boundaryNotBuilt) }
        return DXFContourFace(
            face: fit, outerWire: fits[0], holeWires: Array(fits.dropFirst()), contour: shape,
            trueCurves: [], fittedCurves: kept)
    }
}

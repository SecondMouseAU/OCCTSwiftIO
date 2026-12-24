// DXFContourResult.swift
// OCCTSwiftIO
//
// The OCCT-side result of `DXFLoader.loadContours`: one planar face per SwiftDXF contour shape,
// plus the SwiftDXF diagnostics passed through as data.

import Foundation
import OCCTSwift
import SwiftDXF

/// A planar face built from one SwiftDXF contour shape (an outer loop and its holes).
public struct DXFContourFace: @unchecked Sendable {
    /// The face in the Z=0 plane, holes subtracted.
    public let face: Shape
    /// The outer boundary, counter-clockwise seen from +Z.
    public let outerWire: Wire
    /// The hole boundaries, one per hole of ``contour``.
    public let holeWires: [Wire]
    /// The SwiftDXF shape this face was built from (segments, layers, analytic area).
    ///
    /// Its ellipses and splines are fitted to lines and arcs, also where the face has the curve.
    public let contour: DXF.Contour.Shape
    /// The ellipses and splines of the drawing that are edges of this face as the curves they are.
    public let trueCurves: [DXF.Identity]
    /// The ellipses and splines found on this face's boundary as fitted lines and arcs.
    public let fittedCurves: [FittedCurve]

    /// Analytic area of ``contour`` in square millimetres: outer area minus the holes.
    ///
    /// The area of the fit, which `face.surfaceArea` differs from where the face has the curve.
    public var area: Double { contour.area }
}

extension DXFContourFace {
    /// An ellipse or a spline that bounds a face as SwiftDXF's fit to lines and arcs.
    public struct FittedCurve: Hashable, Sendable {
        /// Why a curve on a face's boundary is not an edge of its own.
        public enum Reason: Hashable, Sendable {
            /// The boundary has a stretch of the curve, which could not be cut out of it.
            case partNotCut
            /// OCCT would not build the curve, or built one that does not end where the fit does.
            case curveNotBuilt
            /// The curve ends further from the curve next to it than OCCT joins two edges over.
            case endsApart
            /// The wire or the face was not built, or was not valid, with the curve as an edge.
            case boundaryNotBuilt
        }

        /// The entity, as ``DXF/Drawing/identity(ofEntityAt:)`` names it.
        public let entity: DXF.Identity
        /// The entity's position in the drawing's `entities`.
        public let entityIndex: Int
        public let reason: Reason
    }
}

/// The outcome of ``DXFLoader/loadContours(from:options:)``.
///
/// Geometry is in millimetres, in the Z=0 plane. `warnings`, `openChains` and the unit fields are
/// SwiftDXF's own results, passed through unchanged.
public struct DXFContourResult: @unchecked Sendable {
    /// One face per contour shape, largest outer area first.
    public var faces: [DXFContourFace]
    /// Contour shapes OCCT could not turn into a face.
    ///
    /// Empty in normal use.
    public var unbuilt: [DXF.Contour.Shape]
    /// Segments that never closed into a loop.
    public var openChains: [DXF.Contour.Chain]
    /// What SwiftDXF dropped, assumed or approximated.
    public var warnings: [DXF.Contour.Warning]
    /// The unit the drawing was read in.
    public var unit: DXF.Contour.LengthUnit
    /// Millimetres per drawing unit applied to every coordinate.
    public var unitScale: Double
    /// Largest distance between a fitted line or arc and the ellipse or spline it replaces.
    ///
    /// SwiftDXF's figure for its fit: it bounds each face's `contour` and ``fittedCurves``, and
    /// says nothing of an edge that is the curve itself.
    public var maxFitDeviation: Double

    /// The ellipses and splines that bound a face as fitted lines and arcs, over every face.
    public var fittedCurves: [DXFContourFace.FittedCurve] { faces.flatMap(\.fittedCurves) }

    /// The faces as a ``ShapeLoadResult`` (one shape per face, no color), for `ShapeLoader` consumers.
    public var shapeLoadResult: ShapeLoadResult {
        ShapeLoadResult(shapesWithColors: faces.map { (shape: $0.face, color: nil) })
    }
}

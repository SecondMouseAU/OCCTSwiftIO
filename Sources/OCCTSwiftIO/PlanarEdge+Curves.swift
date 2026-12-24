// PlanarEdge+Curves.swift
// OCCTSwiftIO
//
// The curved edges the shapes path builds of an ellipse and a spline: an OCCT ellipse (or arc of
// one) and a B-spline, in the Z = 0 plane, in place of the lines and circular arcs they were fitted
// to before (#75). What a drawing's entity says about them (which knots, which parameter range) is
// decided in `DXFLoader+Curves.swift`; this file only turns numbers into edges.

import OCCTSwift
import SwiftDXF
import simd

extension PlanarEdge {

    /// An ellipse about `center`, or an arc of it, counter-clockwise seen from +Z from
    /// `startParameter` to `endParameter` (radians; a span of 2 pi is the whole ellipse).
    ///
    /// `majorAxis` is the vector from the centre to the end of the major axis, which gives its
    /// direction and the major radius; `ratio` is the minor radius over the major, above 0 and at
    /// most 1. The ellipse is the points `center + majorAxis cos t + minorAxis sin t` for `t` in
    /// the range, where `minorAxis` is `majorAxis` turned a quarter turn counter-clockwise and
    /// scaled by `ratio`. A ratio of 1 is a circle, built as one, whose angles run from the
    /// major axis. `nil` where OCCT cannot make the edge.
    static func ellipse(
        center: some PlanarPoint, majorAxis: some PlanarPoint, ratio: Double,
        from startParameter: Double, to endParameter: Double
    ) -> Shape? {
        let radius = (majorAxis.x * majorAxis.x + majorAxis.y * majorAxis.y).squareRoot()
        guard radius > 0, ratio > 0, ratio <= 1 else { return nil }
        if abs(ratio - 1) <= 1e-12 {
            let tilt = atan2(majorAxis.y, majorAxis.x)
            return arc(
                center: center, radius: radius, from: tilt + startParameter,
                to: tilt + endParameter)
        }
        // GC_MakeEllipse(S1, S2, Center) takes its major axis along Center S1 and its normal from
        // Center S1 x Center S2, so a point a quarter turn counter-clockwise gives +Z. OCCT's own
        // `edgeFromEllipseArc(center:normal:...)` has no argument for the direction of the major
        // axis, which would leave the edge to be rotated about its centre.
        let c = lifted(center)
        let along = SIMD3(majorAxis.x, majorAxis.y, 0)
        let across = SIMD3(-majorAxis.y, majorAxis.x, 0) * ratio
        guard
            let curve = Curve3D.ellipseThreePoints(s1: c + along, s2: c + across, center: c)
        else { return nil }
        return Shape.edgeFromCurve(curve, u1: startParameter, u2: endParameter)
    }

    /// A B-spline curve in the Z = 0 plane: `poles` its control points, `weights` theirs when it
    /// is rational, `knots` the whole knot vector (`poles.count + degree + 1` values, equal ones
    /// together), `degree` its degree.
    ///
    /// The curve runs over its own parameter range, from `knots[degree]` to `knots[poles.count]`,
    /// whether the knot vector is clamped or not, as a DXF spline's does. `nil` where OCCT refuses
    /// the data.
    static func bsplineCurve(
        poles: [some PlanarPoint], weights: [Double]?, knots: [Double], degree: Int
    ) -> Curve3D? {
        var distinct: [Double] = []
        var multiplicities: [Int32] = []
        for knot in knots {
            if let last = distinct.last, last == knot {
                multiplicities[multiplicities.count - 1] += 1
            } else {
                distinct.append(knot)
                multiplicities.append(1)
            }
        }
        return Curve3D.bspline(
            poles: poles.map { lifted($0) }, weights: weights, knots: distinct,
            multiplicities: multiplicities, degree: degree)
    }

    /// A B-spline curve that passes through `points` in order, closed on itself when `closed`.
    ///
    /// OCCT's interpolation asks for consecutive points more than 1e-6 apart, and a closed curve
    /// must not repeat its first point at the end. `nil` where OCCT cannot interpolate.
    static func interpolatedCurve(through points: [some PlanarPoint], closed: Bool) -> Curve3D? {
        Curve3D.interpolate(points: points.map { lifted($0) }, closed: closed, tolerance: 1e-6)
    }

    /// The edge of `curve` over its whole parameter range.
    static func edge(of curve: Curve3D) -> Shape? {
        Shape.edgeFromCurve(curve)
    }

    /// The edge of `curve` between two of its parameters.
    static func edge(of curve: Curve3D, from start: Double, to end: Double) -> Shape? {
        Shape.edgeFromCurve(curve, u1: start, u2: end)
    }
}

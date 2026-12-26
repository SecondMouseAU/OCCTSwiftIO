// PlanarEdge+FitCurve.swift
// OCCTSwiftIO
//
// The cubic B-spline through a spline's fit points with a given derivative at an end (#137): the
// curve AutoCAD writes as control points for a fit-point spline that stores end tangents. OCCT's
// own interpolation replaces the length of a tangent with an estimate of its own, so the control
// points are solved here. The measurements are in `docs/reference/ShapeLoader.md`.

import OCCTSwift
import SwiftDXF
import simd

extension PlanarEdge {

    /// A cubic B-spline in the Z = 0 plane through `points` at `parameters`, with one knot at
    /// each parameter and the first and last four times.
    ///
    /// An end has the derivative given for it, over the parameters, and a zero second derivative
    /// where none is given. `parameters` rise strictly, one for each point, and there are two
    /// points or more. `nil` where the control points cannot be solved or OCCT refuses them.
    static func fitCurve(
        through points: [SIMD2<Double>], at parameters: [Double],
        startDerivative: SIMD2<Double>?, endDerivative: SIMD2<Double>?
    ) -> Curve3D? {
        // Solved from the first point, so that the size of the coordinates costs no digits.
        let origin = points.first ?? .zero
        let points = points.map { $0 - origin }
        let n = points.count
        guard n >= 2, parameters.count == n,
            zip(parameters, parameters.dropFirst()).allSatisfy({ $0 < $1 }),
            let first = parameters.first, let last = parameters.last
        else { return nil }
        let knots = [first, first, first] + parameters + [last, last, last]
        // Poles 0 and n + 1 are the end points. Poles 1...n are the unknowns of n equations, each
        // of the pole before, the pole itself and the pole after: the start's end condition, the
        // curve at each inner point, the end's end condition.
        var lower = [Double](repeating: 0, count: n)
        var diagonal = [Double](repeating: 0, count: n)
        var upper = [Double](repeating: 0, count: n)
        var right = [SIMD2<Double>](repeating: .zero, count: n)

        if let startDerivative {
            diagonal[0] = 1
            right[0] = points[0] + startDerivative * ((knots[4] - knots[1]) / 3)
        } else {
            let (near, far) = (knots[4] - knots[1], knots[5] - knots[2])
            diagonal[0] = -1 / near - 1 / far
            upper[0] = 1 / far
            right[0] = -points[0] / near
        }
        for i in 1..<max(n - 1, 1) {
            // The three cubic basis functions that are not zero at the knot of point i.
            let k = i + 3
            let before =
                (knots[k + 1] - knots[k]) * (knots[k + 1] - knots[k])
                / ((knots[k + 1] - knots[k - 2]) * (knots[k + 1] - knots[k - 1]))
            let after =
                (knots[k] - knots[k - 1]) * (knots[k] - knots[k - 1])
                / ((knots[k + 2] - knots[k - 1]) * (knots[k + 1] - knots[k - 1]))
            lower[i] = before
            diagonal[i] = 1 - before - after
            upper[i] = after
            right[i] = points[i]
        }
        let m = n + 2
        if let endDerivative {
            diagonal[n - 1] = 1
            right[n - 1] = points[n - 1] - endDerivative * ((knots[m + 2] - knots[m - 1]) / 3)
        } else {
            let (near, far) = (knots[m + 2] - knots[m - 1], knots[m + 1] - knots[m - 2])
            diagonal[n - 1] = -1 / near - 1 / far
            lower[n - 1] = 1 / far
            right[n - 1] = -points[n - 1] / near
        }
        guard
            let inner = solved(
                lower: lower, diagonal: diagonal, upper: upper, right: right)
        else { return nil }
        let poles = ([points[0]] + inner + [points[n - 1]]).map { $0 + origin }
        guard poles.allSatisfy({ $0.x.isFinite && $0.y.isFinite }) else { return nil }
        return bsplineCurve(
            poles: poles.map { DXF.Point2($0.x, $0.y) }, weights: nil, knots: knots, degree: 3)
    }

    /// The unknowns of a system whose row `i` is `lower[i]`, `diagonal[i]` and `upper[i]` times
    /// unknowns `i - 1`, `i` and `i + 1`, `nil` where a pivot is zero or not a number.
    private static func solved(
        lower: [Double], diagonal: [Double], upper: [Double], right: [SIMD2<Double>]
    ) -> [SIMD2<Double>]? {
        let n = diagonal.count
        var pivots = diagonal
        var values = right
        for i in 0..<n {
            if i > 0 {
                let factor = lower[i] / pivots[i - 1]
                pivots[i] -= factor * upper[i - 1]
                values[i] -= values[i - 1] * factor
            }
            guard pivots[i].isFinite, abs(pivots[i]) > 1e-300 else { return nil }
        }
        var out = values
        for i in stride(from: n - 1, through: 0, by: -1) {
            if i < n - 1 { out[i] -= out[i + 1] * upper[i] }
            out[i] /= pivots[i]
        }
        return out
    }
}

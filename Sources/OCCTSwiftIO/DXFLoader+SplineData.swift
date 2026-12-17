// DXFLoader+SplineData.swift
// OCCTSwiftIO
//
// A DXF spline's control data as SwiftDXF evaluates it, so that the B-spline OCCT is given is the
// curve `DXF.Spline.point(at:)` draws.

import Foundation
import OCCTSwift
import SwiftDXF

extension DXFLoader {

    /// The degree, knots, control points and weights SwiftDXF's `Spline.point(at:)` evaluates,
    /// after it repairs what can be repaired.
    ///
    /// SwiftDXF keeps its repaired curve internal, so the rules are written out again here, and
    /// ``agrees(with:edge:)`` checks the edge built from them against `point(at:)` itself: a rule
    /// that drifted from SwiftDXF's shows there, and the shapes path falls back to the fit. The
    /// rules: the degree is held to `1...(n - 1)`; a knot vector that is not `n + degree + 1`
    /// finite, non-decreasing values with a domain is replaced by a clamped uniform one; weights
    /// that are not one positive finite value for each control point are all 1. The knots stay
    /// unclamped when the file has them so, as AutoCAD writes a periodic spline: its curve is the
    /// parameter range `knots[degree]...knots[n]`, which is closed when its control points wrap.
    struct SplineData {
        var degree: Int
        var knots: [Double]
        var points: [DXF.Point]
        var weights: [Double]

        /// `nil` when there are fewer than two control points, or one has no finite x and y.
        init?(_ spline: DXF.Spline) {
            let n = spline.controlPoints.count
            guard n >= 2, spline.controlPoints.allSatisfy({ $0.x.isFinite && $0.y.isFinite })
            else { return nil }
            let p = min(max(spline.degree, 1), n - 1)
            var u = spline.knots
            let valid =
                u.count == n + p + 1 && u.allSatisfy(\.isFinite)
                && zip(u, u.dropFirst()).allSatisfy { $0 <= $1 } && u[p] < u[n]
            if !valid {
                u = (0...(n + p)).map { Double(min(max($0 - p, 0), n - p)) }
            }
            let w = spline.weights
            degree = p
            knots = u
            points = spline.controlPoints
            weights =
                w.count == n && w.allSatisfy { $0.isFinite && $0 > 0 }
                ? w : [Double](repeating: 1, count: n)
        }

        /// Whether `curve`, built from this data, is `spline` as SwiftDXF evaluates it: the same
        /// parameter range, and the same x and y at the ends and in the middle of the knot spans,
        /// to a billionth of the control polygon's extent.
        ///
        /// The curve is evaluated in one batch: a call for each point made a spline-heavy
        /// drawing take three times as long to read.
        func agrees(with spline: DXF.Spline, curve: Curve3D) -> Bool {
            let range = curve.domain
            guard let domain = spline.parameterDomain,
                abs(range.lowerBound - domain.lowerBound) <= 1e-9 * (1 + abs(domain.lowerBound)),
                abs(range.upperBound - domain.upperBound) <= 1e-9 * (1 + abs(domain.upperBound))
            else { return false }
            let xs = points.map(\.x)
            let ys = points.map(\.y)
            guard let loX = xs.min(), let hiX = xs.max(), let loY = ys.min(), let hiY = ys.max()
            else { return false }
            let tolerance = 1e-9 * max(hypot(hiX - loX, hiY - loY), 1e-12)

            // The ends, and the middle of each span between distinct knots inside the domain; a
            // spline of many spans is checked at every few of them, 32 points at most. A rule
            // that differs from SwiftDXF's (a knot, a weight, the range) is wrong across the
            // curve, so a few points find it, and each of SwiftDXF's own evaluations costs.
            let inside = knots.filter { $0 >= domain.lowerBound && $0 <= domain.upperBound }
            var distinct: [Double] = []
            for knot in inside where distinct.last.map({ knot > $0 }) ?? true {
                distinct.append(knot)
            }
            var parameters = [domain.lowerBound]
            for (a, b) in zip(distinct, distinct.dropFirst()) {
                parameters.append((a + b) / 2)
            }
            let step = max(1, parameters.count / 31)
            var checked = stride(from: 0, to: parameters.count, by: step).map { parameters[$0] }
            checked.append(domain.upperBound)
            let got = curve.evaluateGrid(checked)
            guard got.count == checked.count else { return false }
            for (t, point) in zip(checked, got) {
                guard let want = spline.point(at: t),
                    hypot(point.x - want.x, point.y - want.y) <= tolerance
                else { return false }
            }
            return true
        }
    }
}

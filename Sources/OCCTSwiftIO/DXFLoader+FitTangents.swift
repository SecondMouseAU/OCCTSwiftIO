// DXFLoader+FitTangents.swift
// OCCTSwiftIO
//
// The end tangents a fit-point spline stores, and the curve they give (#137): which knots the
// spline states, what derivative a stored tangent is over them, and the checks the solved curve
// must pass. The rules and what they were measured against are in `docs/reference/ShapeLoader.md`.

import Foundation
import OCCTSwift
import SwiftDXF
import simd

extension DXFLoader {

    /// The end tangents of an open spline of fit points alone, in the plane.
    struct FitTangents {
        /// The stored vector at the start, without its z, `nil` where it is zero in the plane.
        var start: SIMD2<Double>?
        var end: SIMD2<Double>?
        /// The bits of group 70 that say how the knots were made.
        var knotBits: Int

        /// Chord-length knots, the default (group 70).
        static let chord = 32
        /// Square-root knots (group 70), not verified against AutoCAD and so not built.
        static let squareRoot = 64
        /// Uniform knots (group 70).
        static let uniform = 128
        /// The next bit, taken to be custom knots, which fit points alone do not give.
        static let custom = 256

        /// `nil` for a spline with control points, a closed one, and one with no tangent in the
        /// plane.
        init?(_ spline: DXF.Spline) {
            guard spline.controlPoints.isEmpty, !spline.isClosed else { return nil }
            start = Self.planar(spline.startTangent)
            end = Self.planar(spline.endTangent)
            guard start != nil || end != nil else { return nil }
            knotBits = spline.flags & (Self.chord | Self.squareRoot | Self.uniform | Self.custom)
        }

        private static func planar(_ tangent: DXF.Point?) -> SIMD2<Double>? {
            guard let tangent, tangent.x.isFinite, tangent.y.isFinite,
                tangent.x != 0 || tangent.y != 0
            else { return nil }
            return SIMD2(tangent.x, tangent.y)
        }

        /// Whether a spline that is the line from `first` to `last` without these tangents is
        /// still that line with them: each points along it, and over uniform knots, where its
        /// length counts, is no longer than three times the line, so that the curve stays on it.
        ///
        /// False for knots that are not built, so that such a spline is counted.
        func keepLine(from first: some PlanarPoint, to last: some PlanarPoint) -> Bool {
            let chord = SIMD2(last.x - first.x, last.y - first.y)
            let length = simd_length(chord)
            guard length > 0, [0, Self.chord, Self.uniform].contains(knotBits) else {
                return false
            }
            return [start, end].compactMap { $0 }.allSatisfy { tangent in
                if knotBits == Self.uniform, !(simd_length(tangent) <= 3 * length) { return false }
                // The longest component is scaled to 1 first, so that a very long or very short
                // vector has a length.
                let unit = simd_normalize(tangent / simd_reduce_max(simd_abs(tangent)))
                let along = chord / length
                return abs(unit.x * along.y - unit.y * along.x) <= 1e-9 && simd_dot(unit, along) > 0
            }
        }

        /// The cubic through `points` (distinct, in order) with these tangents, `nil` where the
        /// knots the spline states are not built or the curve fails a check.
        ///
        /// Over chord-length knots a tangent is its direction, of length 1. Over uniform knots,
        /// built for two points, it is the stored vector.
        func curve(through points: [DXF.Point]) -> Curve3D? {
            let places = points.map { SIMD2($0.x, $0.y) }
            var parameters: [Double] = [0]
            var derivatives = (start: start, end: end)
            switch knotBits {
            case 0, Self.chord:
                for (a, b) in zip(places, places.dropFirst()) {
                    parameters.append((parameters.last ?? 0) + simd_distance(a, b))
                }
                derivatives.start = start.map {
                    simd_normalize($0 / simd_reduce_max(simd_abs($0)))
                }
                derivatives.end = end.map { simd_normalize($0 / simd_reduce_max(simd_abs($0))) }
            case Self.uniform where places.count == 2:
                parameters.append(1)
            default:
                return nil
            }
            guard
                let curve = PlanarEdge.fitCurve(
                    through: places, at: parameters, startDerivative: derivatives.start,
                    endDerivative: derivatives.end),
                Self.passes(curve, through: places, at: parameters),
                Self.has(curve, derivative: derivatives.start, at: curve.domain.lowerBound),
                Self.has(curve, derivative: derivatives.end, at: curve.domain.upperBound)
            else { return nil }
            return curve
        }

        /// Whether `curve` is at each point at its parameter, within the 1e-6 OCCT keeps points
        /// apart by.
        private static func passes(
            _ curve: Curve3D, through points: [SIMD2<Double>], at parameters: [Double]
        ) -> Bool {
            zip(points, parameters).allSatisfy { point, parameter in
                let found = curve.point(at: parameter)
                return hypot(found.x - point.x, found.y - point.y) <= 1e-6
            }
        }

        /// Whether `curve` has the derivative asked for at `parameter`; none asked is true.
        private static func has(
            _ curve: Curve3D, derivative: SIMD2<Double>?, at parameter: Double
        ) -> Bool {
            guard let derivative else { return true }
            let found = curve.d1(at: parameter).tangent
            return hypot(found.x - derivative.x, found.y - derivative.y)
                <= 1e-6 * max(1, simd_length(derivative))
        }
    }
}

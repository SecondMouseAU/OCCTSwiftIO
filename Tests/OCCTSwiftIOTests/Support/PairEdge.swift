import Foundation
import OCCTSwift
import simd

/// One edge of a drawing's compound, with the kind of its curve and the numbers that place it.
///
/// The kind is OCCT's own (`Edge.curveType`), so a test that reads it asks what a consumer of the
/// compound is given. `scale` multiplies every position and length, which is how the edges of a
/// PDF are put on the sheet of its DXF.
struct PairEdge {
    enum Kind: String, CaseIterable, Sendable {
        case line, circle, arc, ellipse, ellipticalArc, spline, other
    }

    let edge: Edge
    let scale: Double
    let kind: Kind
    let length: Double
    let start: SIMD2<Double>
    let end: SIMD2<Double>
    /// The centre of a circle, an arc, an ellipse or an elliptical arc.
    let centre: SIMD2<Double>?
    /// The radius of a circle or an arc.
    let radius: Double?
    /// The semi-major axis of an ellipse or an elliptical arc, from its centre.
    let major: SIMD2<Double>?
    /// The length of the semi-minor axis of an ellipse or an elliptical arc.
    let minor: Double?
    private let first: Double
    private let last: Double
    private let low: SIMD2<Double>
    private let high: SIMD2<Double>

    /// The edge as OCCT types it, or `nil` for an edge with no curve.
    init?(_ edge: Edge, scale: Double = 1) {
        guard let range = edge.parameterBounds, let box = edge.bounds,
            let a = edge.point(at: range.first), let b = edge.point(at: range.last)
        else { return nil }
        self.edge = edge
        self.scale = scale
        first = range.first
        last = range.last
        length = edge.length * scale
        start = SIMD2(a.x, a.y) * scale
        end = SIMD2(b.x, b.y) * scale
        low = SIMD2(box.min.x, box.min.y) * scale
        high = SIMD2(box.max.x, box.max.y) * scale
        let whole = abs(range.last - range.first - 2 * .pi) < 1e-6

        var centre: SIMD2<Double>?
        var radius: Double?
        var major: SIMD2<Double>?
        var minor: Double?
        switch edge.curveType {
        case .line:
            kind = .line
        case .circle:
            // A circle's parameter is its angle, so a range of a whole turn is a whole circle.
            kind = whole ? .circle : .arc
            if let circle = edge.circleProperties {
                centre = SIMD2(circle.center.x, circle.center.y) * scale
                radius = circle.radius * scale
            }
        case .ellipse:
            kind = whole ? .ellipse : .ellipticalArc
            if let frame = Self.ellipseFrame(of: edge, from: range.first, to: range.last) {
                centre = frame.centre * scale
                major = frame.major * scale
                minor = simd_length(frame.minor) * scale
            }
        case .bsplineCurve:
            kind = .spline
        default:
            kind = .other
        }
        self.centre = centre
        self.radius = radius
        self.major = major
        self.minor = minor
    }

    /// The centre and the two semi-axes of an elliptical edge, in the edge's own units.
    ///
    /// OCCT's ellipse is `centre + major cos u + minor sin u`, so three points at known parameters
    /// give the three vectors. A fourth point is the check that the parameter is that angle. The
    /// parameters are inside the range, because the two ends of a whole ellipse are one point.
    private static func ellipseFrame(
        of edge: Edge, from first: Double, to last: Double
    ) -> (centre: SIMD2<Double>, major: SIMD2<Double>, minor: SIMD2<Double>)? {
        let u = [0.1, 0.35, 0.6, 0.85].map { first + (last - first) * $0 }
        let points = u.compactMap { edge.point(at: $0).map { SIMD2($0.x, $0.y) } }
        guard points.count == 4 else { return nil }
        let rows = [0, 1, 3].map { SIMD3(1, cos(u[$0]), sin(u[$0])) }
        let matrix = simd_double3x3(rows: rows)
        guard abs(matrix.determinant) > 1e-12 else { return nil }
        let inverse = matrix.inverse
        let xs = inverse * SIMD3(points[0].x, points[1].x, points[3].x)
        let ys = inverse * SIMD3(points[0].y, points[1].y, points[3].y)
        let centre = SIMD2(xs.x, ys.x)
        let major = SIMD2(xs.y, ys.y)
        let minor = SIMD2(xs.z, ys.z)
        let check = centre + major * cos(u[2]) + minor * sin(u[2])
        guard simd_length(check - points[2]) < 1e-6 else { return nil }
        return (centre, major, minor)
    }

    /// `count` points along the edge, evenly spaced in its parameter, ends left out.
    func samples(_ count: Int) -> [SIMD2<Double>] {
        (0..<count).compactMap { index in
            let t = first + (last - first) * (Double(index) + 0.5) / Double(count)
            return edge.point(at: t).map { SIMD2($0.x, $0.y) * scale }
        }
    }

    /// The two ends of the edge and `count` points between them, or `nil` where OCCT gives no
    /// point for one of them: the places a check of the whole edge asks about.
    func probes(_ count: Int) -> [SIMD2<Double>]? {
        let inner = samples(count)
        return inner.count == count ? [start] + inner + [end] : nil
    }

    /// The distance from `point` to the edge, or infinity where it is farther than `limit` from the
    /// edge's box (which saves the projection) or cannot be projected.
    func distance(to point: SIMD2<Double>, limit: Double) -> Double {
        if point.x < low.x - limit || point.y < low.y - limit || point.x > high.x + limit
            || point.y > high.y + limit
        {
            return .infinity
        }
        let local = point / scale
        guard let projection = edge.project(point: SIMD3(local.x, local.y, 0)) else {
            return .infinity
        }
        return projection.distance * scale
    }

    /// Whether `other` lies on the same circle or the same ellipse as this edge: the centres within
    /// `centre`, and the radius or each semi-axis within `size`.
    ///
    /// A line or a spline has no such carrier, so the answer for those is whether the kinds agree.
    func hasCarrier(of other: PairEdge, centre limit: Double, size: Double) -> Bool {
        switch (kind, other.kind) {
        case (.line, .line), (.spline, .spline):
            return true
        case (.circle, .circle), (.circle, .arc), (.arc, .circle), (.arc, .arc):
            guard let centre, let radius, let theirCentre = other.centre,
                let theirRadius = other.radius
            else { return false }
            return simd_length(centre - theirCentre) <= limit && abs(radius - theirRadius) <= size
        case (.ellipse, .ellipse), (.ellipse, .ellipticalArc), (.ellipticalArc, .ellipse),
            (.ellipticalArc, .ellipticalArc):
            guard let centre, let major, let minor, let theirCentre = other.centre,
                let theirMajor = other.major, let theirMinor = other.minor
            else { return false }
            // An axis is the same turned half way round.
            let axisGap = min(simd_length(major - theirMajor), simd_length(major + theirMajor))
            return simd_length(centre - theirCentre) <= limit && axisGap <= size
                && abs(minor - theirMinor) <= size
        default:
            return false
        }
    }

    /// The same, with one tolerance for the centre and the sizes.
    func hasCarrier(of other: PairEdge, within tolerance: Double) -> Bool {
        hasCarrier(of: other, centre: tolerance, size: tolerance)
    }

    /// The radius of a circle or the semi-major length of an ellipse: the size a relative
    /// tolerance is taken of.
    var size: Double? { radius ?? major.map { simd_length($0) } }
}

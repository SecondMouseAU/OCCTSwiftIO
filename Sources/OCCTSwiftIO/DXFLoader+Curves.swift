// DXFLoader+Curves.swift
// OCCTSwiftIO
//
// The edges of an ellipse and of a spline on the shapes path: an ellipse (or elliptical arc) edge
// and a B-spline edge of the entity's own curve, where it is one, in place of the lines and
// circular arcs SwiftDXF fits to it (#75). A spline that is exactly a line or one circle is still
// that line or circle; where OCCT will not build the curve, `DXFLoader.shapes(of:)` falls back to
// the fit and counts it.

import Foundation
import OCCTSwift
import SwiftDXF

extension DXFLoader {

    /// What making the edges of an ellipse or a spline came to.
    enum CurveEdges {
        /// The edges of the curve: one, or a spline's and the line that closes it.
        case edges([Shape])
        /// The edges of a fit-point spline built without the end tangents it stores.
        case edgesWithoutTangents([Shape])
        /// The entity has no size (no major axis, no sweep, one point), so it has no edge.
        case noSize
        /// The curve could not be built, though it has a size.
        case notBuilt
    }

    /// Makes the edges of an ellipse or a spline of the drawing, given the fit tolerance.
    ///
    /// `DXFLoader.shapes(of:)` takes one so that a test can give it one that fails, as it takes
    /// the `join` of ``joined(_:counting:join:)``.
    typealias CurveMaker = (_ entity: DXF.Entity, _ tolerance: Double) -> CurveEdges

    /// The edges of `entity`, an ellipse or a spline, as the curve it is.
    ///
    /// - An ellipse is an ellipse edge, whole or an arc, with the major axis it has. A circle
    ///   drawn as one is a circle edge.
    /// - A spline with control points is a B-spline edge of those control points, knots, degree
    ///   and weights, as SwiftDXF evaluates it (``SplineData``). A spline of fit points alone is
    ///   a B-spline through them, with the end tangents it stores where it is open
    ///   (``FitTangents``).
    /// - A spline that SwiftDXF's fit says is exactly a line or a circular arc is that, as
    ///   #75 had it, and a circle's two half-turn arcs are one circle.
    /// - A spline flagged closed whose curve does not end where it began is closed by a line, as
    ///   SwiftDXF closes it when it flattens or fits it.
    ///
    /// Any other entity is `.notBuilt`: the caller does not ask for one.
    static func trueEdges(of entity: DXF.Entity, tolerance: Double) -> CurveEdges {
        trueEdges(of: entity, fit: entity.fitted(tolerance: tolerance))
    }

    /// The edges of `entity` as ``trueEdges(of:tolerance:)`` makes them, given its fit.
    ///
    /// The contour path has the fit already. `fit` is an autoclosure because an ellipse needs
    /// none, and the shapes path has not made one.
    static func trueEdges(
        of entity: DXF.Entity, fit: @autoclosure () -> DXF.CurveFit?
    ) -> CurveEdges {
        switch entity {
        case .ellipse(let center, let major, let ratio, let start, let end, _, _):
            return ellipseEdges(
                center: center, major: major, ratio: ratio, start: start, end: end)
        case .spline(let spline):
            return splineEdges(spline, fit: fit())
        default:
            return .notBuilt
        }
    }

    // MARK: Ellipses

    /// The edge of an ellipse or an elliptical arc, from the parameter range SwiftDXF reads and
    /// fits it over.
    private static func ellipseEdges(
        center: DXF.Point, major: DXF.Point, ratio: Double, start: Double, end: Double
    ) -> CurveEdges {
        guard
            [center.x, center.y, major.x, major.y, ratio, start, end].allSatisfy(\.isFinite),
            (major.x * major.x + major.y * major.y).squareRoot() > 1e-12, ratio > 0
        else { return .noSize }
        var axis = DXF.Point(major.x, major.y, 0)
        var minorOverMajor = ratio
        var first = start
        var last = end
        if ratio > 1 {
            // A swapped major axis, which some writers emit and SwiftDXF's reader normalises: the
            // same curve with the axis turned a quarter turn, as the one it is, and the range
            // moved with it.
            axis = DXF.Point(-major.y * ratio, major.x * ratio, 0)
            minorOverMajor = 1 / ratio
            first -= .pi / 2
            last -= .pi / 2
        }
        // A range of 2 pi or more, or of none, is the whole ellipse; otherwise the arc runs
        // counter-clockwise from the start to the end, through parameter 0 when the end is the
        // smaller. SwiftDXF's own rule, so the arc is the one it fits.
        let turn = 2 * Double.pi
        let raw = last - first
        var sweep = raw >= turn - 1e-9 ? turn : raw.truncatingRemainder(dividingBy: turn)
        if sweep <= 0 { sweep = raw < 0 ? sweep + turn : turn }
        guard sweep >= 1e-9 else { return .noSize }
        var begin = first.truncatingRemainder(dividingBy: turn)
        if begin < 0 { begin += turn }
        guard
            let edge = PlanarEdge.ellipse(
                center: center, majorAxis: axis, ratio: minorOverMajor, from: begin,
                to: begin + sweep)
        else { return .notBuilt }
        return .edges([edge])
    }

    // MARK: Splines

    private static func splineEdges(_ spline: DXF.Spline, fit: DXF.CurveFit?) -> CurveEdges {
        // SwiftDXF's fit is the judge of size and of a line or a circle: it gives no pieces for a
        // spline of no size and `isExact` for one that is a line or a circle.
        guard let fit, !fit.pieces.isEmpty else { return .noSize }
        // A stored tangent that is not along the line bends a spline SwiftDXF's fit, which does
        // not use it, calls a line.
        let tangents = FitTangents(spline)
        var staysExact = true
        if let tangents, let first = spline.fitPoints.first, let last = spline.fitPoints.last {
            staysExact = tangents.keepLine(from: first, to: last)
        }
        if fit.isExact, staysExact, let exact = exactEdge(of: fit.pieces) {
            return .edges([exact])
        }
        if !spline.controlPoints.isEmpty, let data = SplineData(spline) {
            return bsplineEdges(spline, data).map { .edges($0) } ?? .notBuilt
        }
        guard let built = interpolatedEdges(spline, tangents: tangents) else { return .notBuilt }
        return built.usesTangents ? .edges(built.edges) : .edgesWithoutTangents(built.edges)
    }

    /// The B-spline edge of a spline's control data, and the line that closes it where it is
    /// flagged closed and does not close itself. `nil` where OCCT will not build it or builds
    /// something other than what SwiftDXF evaluates.
    private static func bsplineEdges(_ spline: DXF.Spline, _ data: SplineData) -> [Shape]? {
        let uniform = data.weights.allSatisfy { $0 == data.weights[0] }
        guard
            let curve = PlanarEdge.bsplineCurve(
                poles: data.points, weights: uniform ? nil : data.weights, knots: data.knots,
                degree: data.degree),
            data.agrees(with: spline, curve: curve), let edge = PlanarEdge.edge(of: curve)
        else { return nil }
        guard spline.isClosed else { return [edge] }
        let (start, end) = (curve.startPoint, curve.endPoint)
        // OCCT treats points nearer than 1e-7 (its Precision::Confusion) as one, and makes no edge
        // between them. The bound is OCCT's own and stays absolute, not the drawing's fit
        // tolerance: a closing line over a smaller gap is what makes the ends meet exactly, and
        // the shapes path only collects its edges in a compound, without joining their ends, so a
        // larger bound would leave a closed spline open by up to that much.
        guard hypot(end.x - start.x, end.y - start.y) > 1e-7 else { return [edge] }
        guard
            let closing = PlanarEdge.line(
                from: DXF.Point(end.x, end.y, 0), to: DXF.Point(start.x, start.y, 0))
        else { return nil }
        return [edge, closing]
    }

    /// The edge of a spline that has fit points and no control points: a B-spline through them.
    ///
    /// With `tangents`, it is the cubic they give (``FitTangents/curve(through:)``); where that
    /// is not built, and with none, it is OCCT's interpolation, and two points are a line.
    /// `usesTangents` is false only where `tangents` were given and not used. `nil` where OCCT
    /// cannot interpolate the points.
    private static func interpolatedEdges(
        _ spline: DXF.Spline, tangents: FitTangents?
    ) -> (edges: [Shape], usesTangents: Bool)? {
        var points: [DXF.Point] = []
        for point in spline.fitPoints where point.x.isFinite && point.y.isFinite {
            // OCCT asks for points more than 1e-6 apart, an absolute limit of its own.
            if let last = points.last, hypot(point.x - last.x, point.y - last.y) <= 1e-6 {
                continue
            }
            points.append(point)
        }
        // A closed spline does not repeat its first point at the end.
        if spline.isClosed, points.count > 2, let first = points.first, let last = points.last,
            hypot(first.x - last.x, first.y - last.y) <= 1e-6
        {
            points.removeLast()
        }
        guard let first = points.first, let last = points.last, points.count >= 2 else {
            return nil
        }
        // The tangents are those of the first and last points kept. Two points with tangents
        // that keep the curve on the line between them are that line, as two with none are.
        if let tangents, points.count == 2, tangents.keepLine(from: first, to: last) {
            return PlanarEdge.line(from: first, to: last).map { ([$0], true) }
        }
        if let tangents, let curve = tangents.curve(through: points),
            isAt(curve.startPoint, first), isAt(curve.endPoint, last),
            let edge = PlanarEdge.edge(of: curve)
        {
            return ([edge], true)
        }
        let usesTangents = tangents == nil
        if points.count == 2 {
            return PlanarEdge.line(from: first, to: last).map { ([$0], usesTangents) }
        }
        guard let curve = PlanarEdge.interpolatedCurve(through: points, closed: spline.isClosed)
        else { return nil }
        // It must begin at the first fit point, and end at the last, or where it began if closed.
        guard isAt(curve.startPoint, first), isAt(curve.endPoint, spline.isClosed ? first : last),
            let edge = PlanarEdge.edge(of: curve)
        else { return nil }
        return ([edge], usesTangents)
    }

    /// Whether a point of a curve is at `point`, within the 1e-6 OCCT keeps fit points apart by.
    private static func isAt(_ found: SIMD3<Double>, _ point: DXF.Point) -> Bool {
        hypot(found.x - point.x, found.y - point.y) <= 1e-6
    }

    /// The one edge of pieces SwiftDXF's fit says are the curve itself: the line, or the circular
    /// arc (a whole circle when it sweeps a turn) that its arcs make together. `nil` where they
    /// are not one circle or OCCT will not build it.
    private static func exactEdge(of pieces: [DXF.CurveFit.Piece]) -> Shape? {
        let segments = pieces.map(\.segment)
        if segments.count == 1, let line = segments.first, !line.isArc {
            return edge(for: line)
        }
        guard let first = segments.first, let center = first.center, let radius = first.radius,
            let startAngle = first.startAngle
        else { return nil }
        var sweep = 0.0
        for segment in segments {
            guard let c = segment.center, let r = segment.radius,
                hypot(c.x - center.x, c.y - center.y) <= 1e-6 * radius,
                abs(r - radius) <= 1e-6 * radius
            else { return nil }
            sweep += segment.sweep
        }
        let turn = 2 * Double.pi
        if abs(abs(sweep) - turn) < 1e-6 { sweep = sweep < 0 ? -turn : turn }
        let endAngle = startAngle + sweep
        return PlanarEdge.arc(
            center: center, radius: radius, from: min(startAngle, endAngle),
            to: max(startAngle, endAngle))
    }
}

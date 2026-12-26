// DXFLoader+ContourBoundary.swift
// OCCTSwiftIO
//
// The wire of a contour loop whose ellipses and splines are edges of their own (#136): each run
// of segments that is the fit of one (`DXFLoader+ContourCurves.swift`) is replaced by the edges
// the shapes path builds for it (`DXFLoader.trueEdges`), cut to the stretch the loop has where it
// has not all of the curve, and the lines and arcs beside it are drawn to where the curve ends.

import Foundation
import OCCTSwift
import SwiftDXF

extension DXFLoader {

    /// The wire of a loop, and what became of the curves found on it.
    struct LoopBoundary {
        var wire: Wire
        /// The runs that are edges of the wire as the curves they are.
        var placed: [CurveRun] = []
        /// The runs left as their fit, and why.
        var refused: [(run: CurveRun, reason: DXFContourFace.FittedCurve.Reason)] = []
    }

    /// Makes the edges of the ellipse or spline of a run, in millimetres, as the curve it is.
    ///
    /// ``boundary(of:runs:reach:curves:)`` takes one so that a test can give it one that fails.
    typealias ContourCurveMaker = (_ run: CurveRun) -> CurveEdges

    /// The edges of a run's entity, as the shapes path builds them.
    static func trueEdges(of run: CurveRun) -> CurveEdges {
        trueEdges(of: run.entity, fit: run.fit)
    }

    /// The edges of a run in the order the loop goes along them, and where they start and end.
    private struct CurveSpan {
        var run: CurveRun
        var edges: [Edge]
        var start: DXF.Point2
        var end: DXF.Point2
    }

    /// OCCT joins two edges whose ends are this near (its `Precision::Confusion`).
    private static let joinedByOCCT = 1e-7

    /// The wire of `loop` with each of `runs` as its curve where that can be, else as its fit.
    ///
    /// `nil` where the loop has no wire with the fit either.
    static func boundary(
        of loop: DXF.Contour.Loop, runs: [CurveRun], reach: Double,
        curves: ContourCurveMaker = DXFLoader.trueEdges(of:)
    ) -> LoopBoundary? {
        guard !runs.isEmpty else { return wire(for: loop).map { LoopBoundary(wire: $0) } }
        var refused: [(run: CurveRun, reason: DXFContourFace.FittedCurve.Reason)] = []
        var spans: [CurveSpan] = []
        for run in runs.sorted(by: { $0.first < $1.first }) {
            let span: CurveSpan
            switch self.span(of: run, on: loop, reach: reach, curves: curves) {
            case .success(let made): span = made
            case .failure(let refusal):
                refused.append((run, refusal.reason))
                continue
            }
            // Two curves end to end must meet as OCCT sees it: neither end can be moved.
            if let before = spans.last, isNext(span.run, after: before.run, on: loop),
                before.end.distance(to: span.start) > joinedByOCCT
            {
                refused.append((run, .endsApart))
                continue
            }
            spans.append(span)
        }
        if let first = spans.first, let last = spans.last,
            isNext(first.run, after: last.run, on: loop),
            last.end.distance(to: first.start) > joinedByOCCT
        {
            // An ellipse that is the loop on its own and stops short of a whole turn, as one
            // does whose writer rounded 2 pi: SwiftDXF joined its ends, so it is the whole ellipse.
            if spans.count == 1, let whole = wholeEllipse(of: last.run, reach: reach),
                case .success(let closed) = span(of: whole, on: loop, reach: reach, curves: curves),
                closed.end.distance(to: closed.start) <= joinedByOCCT
            {
                spans = [closed]
            } else {
                refused.append((last.run, .endsApart))
                spans.removeLast()
            }
        }
        if !spans.isEmpty, let wire = wire(for: loop, spans: spans) {
            return LoopBoundary(wire: wire, placed: spans.map(\.run), refused: refused)
        }
        refused += spans.map { ($0.run, .boundaryNotBuilt) }
        return wire(for: loop).map { LoopBoundary(wire: $0, refused: refused) }
    }

    /// Whether `run` begins at the segment after the last one of `other`.
    private static func isNext(
        _ run: CurveRun, after other: CurveRun, on loop: DXF.Contour.Loop
    ) -> Bool {
        (other.first + other.count) % loop.segments.count == run.first
    }

    /// Why a run has no span.
    private struct Refusal: Error {
        var reason: DXFContourFace.FittedCurve.Reason
    }

    /// The edges of `run`, turned to the way the loop goes, where they end as the run's fit does.
    private static func span(
        of run: CurveRun, on loop: DXF.Contour.Loop, reach: Double, curves: ContourCurveMaker
    ) -> Result<CurveSpan, Refusal> {
        let shapes: [Shape]
        switch curves(run) {
        case .edges(let made), .edgesWithoutTangents(let made): shapes = made
        case .noSize, .notBuilt: return .failure(Refusal(reason: .curveNotBuilt))
        }
        var made = shapes
        if !run.isWhole {
            // A spline and the line that closes it are two edges, which are not cut.
            guard made.count == 1, let whole = Edge(made[0]), let stretch = cut(whole, to: run)
            else { return .failure(Refusal(reason: .partNotCut)) }
            made = [stretch]
        }
        let along = made.compactMap { Edge($0) }
        guard along.count == made.count, let head = along.first, let tail = along.last else {
            return .failure(Refusal(reason: .curveNotBuilt))
        }
        func planar(_ p: SIMD3<Double>) -> DXF.Point2 { DXF.Point2(p.x, p.y) }
        let curveStart = planar(head.endpoints.start)
        let curveEnd = planar(tail.endpoints.end)
        // A loop that goes against the curve has its edges last first, each turned about, so
        // that every edge of the wire goes the way the loop does.
        let edges =
            run.isReversed ? made.reversed().compactMap { $0.reversed.flatMap(Edge.init) } : along
        guard edges.count == made.count else {
            return .failure(Refusal(reason: .curveNotBuilt))
        }
        let span = CurveSpan(
            run: run, edges: edges, start: run.isReversed ? curveEnd : curveStart,
            end: run.isReversed ? curveStart : curveEnd)
        let segments = loop.segments
        let last = (run.first + run.count - 1) % segments.count
        guard span.start.distance(to: segments[run.first].start) <= reach + joinedByOCCT,
            span.end.distance(to: segments[last].end) <= reach + joinedByOCCT
        else { return .failure(Refusal(reason: .curveNotBuilt)) }
        return .success(span)
    }

    /// The stretch of `edge`, the whole curve of the run's entity, that the run's pieces are.
    ///
    /// The stretch starts where its first piece does and ends where its last does, and a piece of
    /// SwiftDXF's fit ends at a point of the curve, but for the pieces an arc of more than a half
    /// turn is split into. `nil` where an end of the stretch is not on the curve as OCCT sees it,
    /// or the ends of the pieces do not come one after the other along it.
    private static func cut(_ edge: Edge, to run: CurveRun) -> Shape? {
        guard let bounds = edge.parameterBounds, let curve = edge.curve3D else { return nil }
        let pieces = run.fit.pieces[run.pieces].map(\.segment)
        guard let head = pieces.first, let tail = pieces.last else { return nil }
        func parameter(of point: DXF.Point2, onCurve: Bool) -> Double? {
            guard let found = edge.project(point: PlanarEdge.lifted(point)),
                !onCurve || found.distance <= joinedByOCCT
            else { return nil }
            return found.parameter
        }
        var parameters: [Double] = []
        // The curve's own ends are its range's, which a closed curve's projection cannot tell apart.
        let start =
            run.pieces.lowerBound == 0 ? bounds.first : parameter(of: head.start, onCurve: true)
        let end =
            run.pieces.upperBound == run.fit.pieces.count
            ? bounds.last : parameter(of: tail.end, onCurve: true)
        guard let start, let end else { return nil }
        parameters.append(start)
        for piece in pieces.dropLast() {
            guard let between = parameter(of: piece.end, onCurve: false) else { return nil }
            parameters.append(between)
        }
        parameters.append(end)
        guard zip(parameters, parameters.dropFirst()).allSatisfy({ $0 < $1 }) else { return nil }
        return PlanarEdge.edge(of: curve, from: start, to: end)
    }

    /// `run` with its ellipse made a whole turn from where it starts.
    ///
    /// `nil` for a run that is not all of an ellipse, and for an ellipse that lacks more of a
    /// turn than its two ends being joined accounts for: the stretch it lacks is no longer than
    /// twice `reach`, each end being that near the point they were joined at.
    private static func wholeEllipse(of run: CurveRun, reach: Double) -> CurveRun? {
        guard run.isWhole,
            case .ellipse(
                let center, let major, let ratio, let start, let end, let layer, let color) =
                run.entity
        else { return nil }
        let turn = 2 * Double.pi
        var sweep = (end - start).truncatingRemainder(dividingBy: turn)
        if sweep <= 0 { sweep += turn }
        // No radius of the ellipse is longer than the longer of its two axes.
        let radius = hypot(major.x, major.y) * max(ratio, 1)
        guard (turn - sweep) * radius <= 2 * reach else { return nil }
        var whole = run
        whole.entity = .ellipse(
            center: center, majorAxis: major, ratio: ratio, startParam: start,
            endParam: start + turn, layer: layer, color: color)
        return whole
    }

    /// The wire of `loop` with the edges of `spans` in place of their segments.
    ///
    /// A segment beside a span starts or ends where the span does and not at the loop's own
    /// point, which is within the join tolerance of it: an arc of a chord and a bulge is still
    /// that arc between its new ends, and OCCT joins only ends that meet.
    private static func wire(for loop: DXF.Contour.Loop, spans: [CurveSpan]) -> Wire? {
        let segments = loop.segments
        let count = segments.count
        var owner = [Int?](repeating: nil, count: count)
        for (s, span) in spans.enumerated() {
            for k in 0..<span.run.count { owner[(span.run.first + k) % count] = s }
        }
        guard let origin = spans.first?.run.first else { return nil }
        var edges: [Edge] = []
        var step = 0
        while step < count {
            let at = (origin + step) % count
            if let s = owner[at] {
                edges.append(contentsOf: spans[s].edges)
                step += spans[s].run.count
                continue
            }
            var segment = segments[at]
            if let before = owner[(at + count - 1) % count] { segment.start = spans[before].end }
            if let after = owner[(at + 1) % count] { segment.end = spans[after].start }
            guard let edge = directedEdge(for: segment) else { return nil }
            edges.append(edge)
            step += 1
        }
        return Wire.wireFromEdges(edges)
    }
}

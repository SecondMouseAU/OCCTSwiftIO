// DXFLoader+ContourCurves.swift
// OCCTSwiftIO
//
// Which segments of a contour are the fit of which ellipse or spline (#136). SwiftDXF's contour
// segments do not name the entity they came from, so each ellipse and spline is fitted again with
// SwiftDXF's own `Entity.fitted(tolerance:)`, "the pieces the contour layer uses for the same
// entity", and its pieces are looked for on the loops. The rules are in
// `docs/reference/ShapeLoader.md`.

import Foundation
import OCCTSwift
import SwiftDXF

extension DXFLoader {

    /// A loop of a contour result: the shape's place in `shapes`, and the loop's in its `loops`.
    struct LoopKey: Hashable {
        var shape: Int
        var loop: Int
    }

    /// A run of a loop's segments that is the fit of one ellipse or spline, or a stretch of it.
    struct CurveRun {
        /// The entity's place in the drawing's `entities`.
        var entityIndex: Int
        /// The entity, in millimetres.
        var entity: DXF.Entity
        /// Its fit, in millimetres.
        var fit: DXF.CurveFit
        /// The pieces of the fit that the run is, in the fit's order.
        var pieces: Swift.Range<Int>
        /// The run's first segment in the loop's `segments`; it wraps past the last one.
        var first: Int
        /// Whether the loop goes along the curve from its end to its start.
        var isReversed: Bool

        /// How many segments the run is.
        var count: Int { pieces.count }
        /// Whether the run is all of the curve.
        var isWhole: Bool { pieces.count == fit.pieces.count }
    }

    /// The ellipses and splines of a drawing found on the loops of its contours.
    struct ContourCurves {
        /// The runs of each loop, no two sharing a segment.
        private(set) var runs: [LoopKey: [CurveRun]] = [:]
        /// How far a segment's end may be from the end of the piece it is.
        let reach: Double

        init(
            drawing: DXF.Drawing, contours: DXF.Contour.Result, options: DXF.Contour.Options
        ) {
            // SwiftDXF joins end points within `max(joinTolerance, 1e-9)` into one, so a segment
            // ends that far at most from the piece it was. The rest is for rounding: a fit made
            // of a scaled entity is not bit for bit the fit SwiftDXF scaled.
            let bounds = contours.bounds
            let extent =
                [bounds?.min.x, bounds?.min.y, bounds?.max.x, bounds?.max.y]
                .compactMap { $0.map(abs) }.max() ?? 0
            reach = max(options.joinTolerance, 1e-9) + 8 * extent.ulp

            var loops: [(key: LoopKey, loop: DXF.Contour.Loop)] = []
            for (s, shape) in contours.shapes.enumerated() {
                for (l, loop) in shape.loops.enumerated() {
                    loops.append((LoopKey(shape: s, loop: l), loop))
                }
            }
            // A loop names the layers of its entities, so an entity of another layer is not on it.
            let layers = Set(loops.flatMap(\.loop.layers))
            let candidates = drawing.entities.indices.filter {
                Self.curveLayer(of: drawing.entities[$0]).map(layers.contains) ?? false
            }
            guard !candidates.isEmpty else { return }

            let index = SegmentIndex(loops.map(\.loop), reach: reach)
            var claimed = loops.map { [Bool](repeating: false, count: $0.loop.segments.count) }
            let tolerance = max(options.fitTolerance, 1e-9)
            for entityIndex in candidates {
                let entity = Self.scaled(drawing.entities[entityIndex], by: contours.unitScale)
                // Fitting costs what it cost SwiftDXF, and most curves of a drawing of several
                // views are on no loop, so a curve neither end of which is where a loop has a
                // point is not fitted.
                if let ends = Self.ends(of: entity),
                    !index.hasSegment(startingNear: ends.start),
                    !index.hasSegment(startingNear: ends.end)
                {
                    continue
                }
                // An exact fit is the line or the arcs the curve is: the segments are the curve.
                guard let layer = Self.curveLayer(of: entity),
                    let fit = entity.fitted(tolerance: tolerance), !fit.pieces.isEmpty,
                    !fit.isExact
                else { continue }
                let pieces = fit.pieces.map(\.segment)
                let onLayer = { (loop: Int) in loops[loop].loop.layers.contains(layer) }
                for found in index.runs(of: pieces, claimed: claimed, where: onLayer) {
                    let count = loops[found.loop].loop.segments.count
                    for k in 0..<found.pieces.count {
                        claimed[found.loop][(found.first + k) % count] = true
                    }
                    runs[loops[found.loop].key, default: []].append(
                        CurveRun(
                            entityIndex: entityIndex, entity: entity, fit: fit,
                            pieces: found.pieces, first: found.first,
                            isReversed: found.isReversed))
                }
            }
        }

        /// The layer of an ellipse or a spline, `nil` for any other entity.
        private static func curveLayer(of entity: DXF.Entity) -> String? {
            switch entity {
            case .ellipse(_, _, _, _, _, let layer, _): return layer
            case .spline(let spline): return spline.layer
            default: return nil
            }
        }

        /// Where an ellipse or a spline starts and ends, `nil` where that is not known without
        /// fitting it.
        private static func ends(of entity: DXF.Entity) -> (start: DXF.Point2, end: DXF.Point2)? {
            switch entity {
            case .ellipse(let center, let major, let ratio, let start, let end, _, _):
                func point(_ t: Double) -> DXF.Point2 {
                    DXF.Point2(
                        center.x + major.x * cos(t) - major.y * ratio * sin(t),
                        center.y + major.y * cos(t) + major.x * ratio * sin(t))
                }
                guard [start, end].allSatisfy(\.isFinite) else { return nil }
                return (point(start), point(end))
            case .spline(let spline):
                let first: DXF.Point?
                let last: DXF.Point?
                if spline.controlPoints.isEmpty {
                    (first, last) = (spline.fitPoints.first, spline.fitPoints.last)
                } else if let domain = spline.parameterDomain {
                    first = spline.point(at: domain.lowerBound)
                    last = spline.point(at: domain.upperBound)
                } else {
                    return nil
                }
                guard let first, let last,
                    [first.x, first.y, last.x, last.y].allSatisfy(\.isFinite)
                else { return nil }
                // A spline flagged closed ends where it starts, whatever its last point.
                let start = DXF.Point2(first.x, first.y)
                return (start, spline.isClosed ? start : DXF.Point2(last.x, last.y))
            default:
                return nil
            }
        }

        /// An ellipse or a spline with its lengths multiplied by `factor`.
        ///
        /// SwiftDXF's own transform of an entity is internal to it.
        private static func scaled(_ entity: DXF.Entity, by factor: Double) -> DXF.Entity {
            guard factor != 1 else { return entity }
            func scaled(_ p: DXF.Point) -> DXF.Point {
                DXF.Point(p.x * factor, p.y * factor, p.z * factor)
            }
            switch entity {
            case .ellipse(
                let center, let major, let ratio, let start, let end, let layer, let color):
                return .ellipse(
                    center: scaled(center), majorAxis: scaled(major), ratio: ratio,
                    startParam: start, endParam: end, layer: layer, color: color)
            case .spline(var spline):
                spline.controlPoints = spline.controlPoints.map(scaled)
                spline.fitPoints = spline.fitPoints.map(scaled)
                // A tangent over uniform knots is a derivative of the points, so it is scaled as
                // they are.
                spline.startTangent = spline.startTangent.map(scaled)
                spline.endTangent = spline.endTangent.map(scaled)
                return .spline(spline)
            default:
                return entity
            }
        }
    }

    /// The segments of some loops by where they start, to find the ones that are a given piece.
    private struct SegmentIndex {
        private struct Cell: Hashable {
            var x: Int
            var y: Int
        }

        private let loops: [[DXF.Contour.Segment]]
        private let reach: Double
        private var cells: [Cell: [(loop: Int, segment: Int)]] = [:]

        init(_ loops: [DXF.Contour.Loop], reach: Double) {
            self.loops = loops.map(\.segments)
            self.reach = reach
            for (l, segments) in self.loops.enumerated() {
                for (s, segment) in segments.enumerated() {
                    cells[cell(segment.start), default: []].append((l, s))
                }
            }
        }

        private func cell(_ p: DXF.Point2) -> Cell {
            func index(_ v: Double) -> Int {
                Int(max(-1e15, min(1e15, (v / reach).rounded(.down))))
            }
            return Cell(x: index(p.x), y: index(p.y))
        }

        /// Whether a segment starts at `point`.
        ///
        /// Every segment of a loop ends where the next starts, so that is every point of the
        /// loops.
        func hasSegment(startingNear point: DXF.Point2) -> Bool {
            let centre = cell(point)
            for dx in -1...1 {
                for dy in -1...1 {
                    for entry in cells[Cell(x: centre.x + dx, y: centre.y + dy)] ?? []
                    where loops[entry.loop][entry.segment].start.distance(to: point) <= reach {
                        return true
                    }
                }
            }
            return false
        }

        /// Whether `segment` is `piece`: the same bulge, as SwiftDXF's chainer calls two bulges
        /// the same (to 1e-9), between the same two places.
        private func isSame(_ segment: DXF.Contour.Segment, _ piece: DXF.Contour.Segment) -> Bool {
            abs(segment.bulge - piece.bulge) <= 1e-9
                && segment.start.distance(to: piece.start) <= reach
                && segment.end.distance(to: piece.end) <= reach
        }

        /// The segments that are `piece`.
        private func segments(thatAre piece: DXF.Contour.Segment) -> [(loop: Int, segment: Int)] {
            let centre = cell(piece.start)
            var found: [(loop: Int, segment: Int)] = []
            for dx in -1...1 {
                for dy in -1...1 {
                    for entry in cells[Cell(x: centre.x + dx, y: centre.y + dy)] ?? []
                    where isSame(loops[entry.loop][entry.segment], piece) {
                        found.append(entry)
                    }
                }
            }
            return found
        }

        /// A run of a loop's segments that is consecutive pieces.
        struct Run {
            var loop: Int
            /// The run's first segment, in the loop's order.
            var first: Int
            var pieces: Swift.Range<Int>
            var isReversed: Bool
        }

        /// The longest runs of unclaimed segments that are consecutive `pieces`, in their order or
        /// the other way about: one run where a loop has all of them, more where it has stretches.
        func runs(
            of pieces: [DXF.Contour.Segment], claimed: [[Bool]], where allowed: (Int) -> Bool
        ) -> [Run] {
            // Where each piece is, and which way about. SwiftDXF drops a segment that repeats
            // another, so a piece is one segment at most.
            let places: [(loop: Int, segment: Int, isReversed: Bool)?] = pieces.map { piece in
                func place(_ piece: DXF.Contour.Segment) -> (loop: Int, segment: Int)? {
                    segments(thatAre: piece).first {
                        allowed($0.loop) && !claimed[$0.loop][$0.segment]
                    }
                }
                if let found = place(piece) { return (found.loop, found.segment, false) }
                if let found = place(piece.reversed()) { return (found.loop, found.segment, true) }
                return nil
            }
            var runs: [Run] = []
            var k = 0
            while k < places.count {
                guard let head = places[k] else {
                    k += 1
                    continue
                }
                let count = loops[head.loop].count
                var last = head.segment
                var end = k + 1
                // The next piece is the next segment, or the one before on a loop that goes the
                // other way. A run never takes a loop round twice.
                while end < places.count, end - k < count, let next = places[end],
                    next.loop == head.loop, next.isReversed == head.isReversed,
                    next.segment == (head.isReversed ? last + count - 1 : last + 1) % count
                {
                    last = next.segment
                    end += 1
                }
                runs.append(
                    Run(
                        loop: head.loop, first: head.isReversed ? last : head.segment,
                        pieces: k..<end, isReversed: head.isReversed))
                k = end
            }
            return runs
        }
    }
}

import Foundation
import OCCTSwift
import Testing
import simd

@testable import OCCTSwiftIO

/// A DXF or DWG spline or ellipse comes through `ShapeLoader` as the curve it is: a B-spline edge,
/// an ellipse edge, and a line or a circle where the curve is exactly one (#75, and the typed
/// edges that replaced its fit to lines and arcs).
///
/// #75 had a spline fitted to lines and circular arcs within one ten-thousandth of the drawing's
/// diagonal, and an ellipse fitted to arcs, in place of chords. That stated a tolerance but made a
/// consumer of the edges (a fillet, an offset, a STEP export) work on pieces of arc where the
/// drawing has one curve. Where OCCT will not build the curve, the fit is still the fallback, and
/// it is counted.
@Suite("Splines and ellipses on the shapes path")
struct ShapeFitTests {

    // MARK: Building drawings

    private static func drawing(_ entities: [String]) throws -> DXF.Drawing {
        let groups = ["0", "SECTION", "2", "ENTITIES"] + entities + ["0", "ENDSEC", "0", "EOF"]
        return try DXF.read(
            text: groups.joined(separator: "\n") + "\n", options: DXFLoader.shapeReadOptions)
    }

    private static func ellipse(
        center: SIMD2<Double>, major: SIMD2<Double>, ratio: Double,
        start: Double = 0, end: Double = 2 * .pi
    ) -> [String] {
        [
            "0", "ELLIPSE", "8", "0",
            "10", "\(center.x)", "20", "\(center.y)", "30", "0",
            "11", "\(major.x)", "21", "\(major.y)", "31", "0",
            "40", "\(ratio)", "41", "\(start)", "42", "\(end)",
        ]
    }

    /// A SPLINE entity. `flags` default to planar (8), and rational (4) when there are weights.
    private static func spline(
        degree: Int, flags: Int? = nil, knots: [Double] = [], weights: [Double] = [],
        points: [SIMD2<Double>] = [], fit: [SIMD2<Double>] = []
    ) -> [String] {
        var groups = [
            "0", "SPLINE", "8", "0", "70", "\(flags ?? (weights.isEmpty ? 8 : 12))",
            "71", "\(degree)", "72", "\(knots.count)", "73", "\(points.count)",
            "74", "\(fit.count)",
        ]
        for k in knots { groups += ["40", "\(k)"] }
        for w in weights { groups += ["41", "\(w)"] }
        for p in points { groups += ["10", "\(p.x)", "20", "\(p.y)", "30", "0"] }
        for p in fit { groups += ["11", "\(p.x)", "21", "\(p.y)", "31", "0"] }
        return groups
    }

    // MARK: Measuring

    /// The edges `ShapeLoader` builds for a drawing.
    private static func edges(of drawing: DXF.Drawing) -> [Edge] {
        edges(of: DXFLoader.shapes(of: drawing))
    }

    private static func edges(of result: ShapeLoadResult) -> [Edge] {
        guard let shape = result.shapes.first else { return [] }
        return shape.subShapes(ofType: .edge).compactMap { Edge($0) }
    }

    /// The point `center + major cos t + minor sin t` of an ellipse, as the DXF defines it.
    private static func ellipsePoint(
        center: SIMD2<Double>, major: SIMD2<Double>, ratio: Double, at t: Double
    ) -> SIMD2<Double> {
        let minor = SIMD2(-major.y, major.x) * ratio
        return center + major * cos(t) + minor * sin(t)
    }

    /// The length of an ellipse from `t0` to `t1`, by Simpson's rule on its speed.
    private static func ellipseLength(
        major: SIMD2<Double>, ratio: Double, from t0: Double, to t1: Double
    ) -> Double {
        let minor = SIMD2(-major.y, major.x) * ratio
        func speed(_ t: Double) -> Double {
            simd_length(-major * sin(t) + minor * cos(t))
        }
        let n = 20_000
        let h = (t1 - t0) / Double(n)
        var sum = speed(t0) + speed(t1)
        for i in 1..<n { sum += speed(t0 + h * Double(i)) * (i % 2 == 1 ? 4 : 2) }
        return sum * h / 3
    }

    private static func xy(_ p: SIMD3<Double>) -> SIMD2<Double> { SIMD2(p.x, p.y) }

    /// The largest distance, over `count + 1` parameters of the edge, between the edge's point and
    /// the reference's point at the same parameter.
    private static func worstGap(
        of edge: Edge, count: Int = 200, against reference: (Double) -> SIMD2<Double>
    ) -> Double {
        guard let range = edge.parameterBounds else { return .infinity }
        var worst = 0.0
        for i in 0...count {
            let t = range.first + (range.last - range.first) * Double(i) / Double(count)
            guard let p = edge.point(at: t) else { return .infinity }
            worst = max(worst, simd_length(Self.xy(p) - reference(t)))
        }
        return worst
    }

    /// The largest distance from a spline's own evaluation to the edge, at the same parameter.
    private static func worstGap(of edge: Edge, from spline: DXF.Spline) -> Double {
        worstGap(of: edge) { t in
            guard let p = spline.point(at: t) else { return SIMD2(.infinity, .infinity) }
            return SIMD2(p.x, p.y)
        }
    }

    private static func theSpline(_ drawing: DXF.Drawing) throws -> DXF.Spline {
        for case .spline(let spline) in drawing.entities { return spline }
        throw SplineMissing()
    }

    private struct SplineMissing: Error {}

    /// The tolerance the shapes path fits to: one ten-thousandth of the drawing's diagonal.
    private static func tolerance(of drawing: DXF.Drawing) -> Double {
        guard let b = drawing.bounds else { return 1e-6 }
        let dx = b.max.x - b.min.x
        let dy = b.max.y - b.min.y
        return max((dx * dx + dy * dy).squareRoot() * 1e-4, 1e-9)
    }

    private static func distance(
        from p: SIMD2<Double>, toSegment a: SIMD2<Double>, _ b: SIMD2<Double>
    ) -> Double {
        let ab = b - a
        let lengthSquared = ab.x * ab.x + ab.y * ab.y
        let dot = (p.x - a.x) * ab.x + (p.y - a.y) * ab.y
        let along = lengthSquared > 0 ? dot / lengthSquared : 0
        let nearest = a + ab * max(0, min(1, along))
        let d = p - nearest
        return (d.x * d.x + d.y * d.y).squareRoot()
    }

    /// The largest distance from a point on any edge to a densely sampled reference curve.
    private static func farthest(_ edges: [Edge], from reference: [SIMD2<Double>]) -> Double {
        var worst = 0.0
        for edge in edges {
            guard let range = edge.parameterBounds else { continue }
            for i in 0...24 {
                let t = range.first + (range.last - range.first) * Double(i) / 24
                guard let p = edge.point(at: t) else { continue }
                var nearest = Double.infinity
                for j in 0..<(reference.count - 1) {
                    nearest = min(
                        nearest,
                        distance(from: Self.xy(p), toSegment: reference[j], reference[j + 1]))
                }
                worst = max(worst, nearest)
            }
        }
        return worst
    }

    /// The distance from `point` to the edge, found by sampling it and then narrowing in on the
    /// closest sample.
    private static func nearest(on edge: Edge, to point: SIMD2<Double>) -> Double {
        guard let range = edge.parameterBounds else { return .infinity }
        func gap(_ t: Double) -> Double {
            edge.point(at: t).map { simd_length(Self.xy($0) - point) } ?? .infinity
        }
        let count = 4_000
        let step = (range.last - range.first) / Double(count)
        var closest = range.first
        for i in 0...count {
            let t = range.first + step * Double(i)
            if gap(t) < gap(closest) { closest = t }
        }
        var lo = max(range.first, closest - step)
        var hi = min(range.last, closest + step)
        for _ in 0..<60 {
            let m1 = lo + (hi - lo) / 3
            let m2 = hi - (hi - lo) / 3
            if gap(m1) < gap(m2) { hi = m2 } else { lo = m1 }
        }
        return min(gap(closest), gap((lo + hi) / 2))
    }

    // MARK: Ellipses

    @Test("a circle drawn as an ellipse is one circle edge")
    func circleEllipse() throws {
        let drawing = try Self.drawing(
            Self.ellipse(center: SIMD2(20, 30), major: SIMD2(50, 0), ratio: 1))
        let edges = Self.edges(of: drawing)
        #expect(edges.count == 1)
        if let edge = edges.first {
            #expect(edge.isCircle)
            #expect(abs(edge.length - 2 * .pi * 50) < 1e-9)
            #expect(edge.isClosed3D)
        }
    }

    @Test("an arc of a circle drawn as an ellipse starts at its major axis, wherever that points")
    func circleEllipseArc() throws {
        // The major axis points along +y, so parameter 0 is (20, 80) and pi / 2 is (-30, 30).
        let drawing = try Self.drawing(
            Self.ellipse(
                center: SIMD2(20, 30), major: SIMD2(0, 50), ratio: 1, start: 0, end: .pi / 2))
        let edges = Self.edges(of: drawing)
        #expect(edges.count == 1)
        if let edge = edges.first {
            #expect(edge.isCircle)
            #expect(simd_length(Self.xy(edge.endpoints.start) - SIMD2(20, 80)) < 1e-9)
            #expect(simd_length(Self.xy(edge.endpoints.end) - SIMD2(-30, 30)) < 1e-9)
            #expect(abs(edge.length - 50 * .pi / 2) < 1e-9)
        }
    }

    @Test("a tilted ellipse is one ellipse edge, exactly the curve")
    func tiltedEllipse() throws {
        let center = SIMD2(5.0, -12.0)
        let major = SIMD2(60.0, 35.0)
        let drawing = try Self.drawing(Self.ellipse(center: center, major: major, ratio: 0.3))
        let edges = Self.edges(of: drawing)
        #expect(edges.count == 1)
        guard let edge = edges.first else { return }
        #expect(edge.curveType == .ellipse)
        #expect(edge.isClosed3D)
        // The edge's parameter is the DXF's, so each point is compared at the same one.
        let worst = Self.worstGap(of: edge) { t in
            Self.ellipsePoint(center: center, major: major, ratio: 0.3, at: t)
        }
        #expect(worst < 1e-9, "strays \(worst) from the ellipse")
        let length = Self.ellipseLength(major: major, ratio: 0.3, from: 0, to: 2 * .pi)
        #expect(abs(edge.length - length) < 1e-6, "\(edge.length) against \(length)")
    }

    @Test("an elliptical arc keeps its two ends and its parameter range")
    func ellipticalArc() throws {
        let center = SIMD2(0.0, 0.0)
        let major = SIMD2(80.0, 20.0)
        let (t0, t1) = (0.5, 2.0)
        let drawing = try Self.drawing(
            Self.ellipse(center: center, major: major, ratio: 0.4, start: t0, end: t1))
        let edges = Self.edges(of: drawing)
        #expect(edges.count == 1)
        guard let edge = edges.first else { return }
        #expect(edge.curveType == .ellipse)
        #expect(!edge.isClosed3D)
        let start = Self.ellipsePoint(center: center, major: major, ratio: 0.4, at: t0)
        let end = Self.ellipsePoint(center: center, major: major, ratio: 0.4, at: t1)
        #expect(simd_length(Self.xy(edge.endpoints.start) - start) < 1e-9)
        #expect(simd_length(Self.xy(edge.endpoints.end) - end) < 1e-9)
        let length = Self.ellipseLength(major: major, ratio: 0.4, from: t0, to: t1)
        #expect(abs(edge.length - length) < 1e-6)
    }

    @Test("an elliptical arc through parameter 0, with its start after its end, runs the long way")
    func ellipticalArcThroughZero() throws {
        let center = SIMD2(100.0, 0.0)
        let major = SIMD2(30.0, 10.0)
        let (t0, t1) = (5.0, 1.0)
        let drawing = try Self.drawing(
            Self.ellipse(center: center, major: major, ratio: 0.5, start: t0, end: t1))
        let edges = Self.edges(of: drawing)
        #expect(edges.count == 1)
        guard let edge = edges.first else { return }
        #expect(
            simd_length(
                Self.xy(edge.endpoints.start)
                    - Self.ellipsePoint(center: center, major: major, ratio: 0.5, at: t0)) < 1e-9)
        #expect(
            simd_length(
                Self.xy(edge.endpoints.end)
                    - Self.ellipsePoint(center: center, major: major, ratio: 0.5, at: t1)) < 1e-9)
        // From 5 to 1 counter-clockwise is 2 pi - 4 radians of parameter.
        let length = Self.ellipseLength(major: major, ratio: 0.5, from: t0, to: t0 + 2 * .pi - 4)
        #expect(abs(edge.length - length) < 1e-6)
    }

    @Test("an ellipse with a ratio above 1 is the same curve, with its axes the right way round")
    func swappedAxis() throws {
        // `DXF.read` turns a ratio above 1 into its normal form before the shapes path sees it, so
        // this is built by hand, as the ellipse an old writer left. Its points are
        // `center + (20, 10) cos t + (-20, 40) sin t`.
        let center = SIMD2(3.0, 4.0)
        let major = SIMD2(20.0, 10.0)
        func edge(from start: Double, to end: Double) -> Edge? {
            let entity = DXF.Entity.ellipse(
                center: DXF.Point(center.x, center.y, 0), majorAxis: DXF.Point(major.x, major.y, 0),
                ratio: 2, startParam: start, endParam: end, layer: "0", color: 256)
            guard case .edges(let made) = DXFLoader.trueEdges(of: entity, tolerance: 1e-3)
            else { return nil }
            return made.first.flatMap { Edge($0) }
        }
        guard let whole = edge(from: 0, to: 2 * .pi), let arc = edge(from: 0, to: .pi / 2) else {
            Issue.record("no edge")
            return
        }
        #expect(whole.curveType == .ellipse)
        #expect(arc.curveType == .ellipse)
        // The edge's parameter is that of the normal form, a quarter turn behind the original's.
        let worst = Self.worstGap(of: whole) { u in
            Self.ellipsePoint(center: center, major: major, ratio: 2, at: u + .pi / 2)
        }
        #expect(worst < 1e-9, "strays \(worst) from the ellipse")
        let length = Self.ellipseLength(
            major: SIMD2(-20, 40), ratio: 0.5, from: 0, to: 2 * .pi)
        #expect(abs(whole.length - length) < 1e-6)
        // The arc runs from the end of the major axis to the end of the minor one.
        #expect(simd_length(Self.xy(arc.endpoints.start) - (center + major)) < 1e-9)
        #expect(simd_length(Self.xy(arc.endpoints.end) - (center + SIMD2(-20, 40))) < 1e-9)
    }

    @Test("an ellipse with no major axis is left out, not drawn")
    func degenerateEllipse() throws {
        let line = ["0", "LINE", "8", "0", "10", "0", "20", "0", "11", "10", "21", "0"]
        let drawing = try Self.drawing(
            line + Self.ellipse(center: SIMD2(5, 5), major: SIMD2(0, 0), ratio: 0.5))
        #expect(Self.edges(of: drawing).count == 1, "only the line")
    }

    // MARK: Splines that are a line or a circle

    @Test("a spline that is a straight line is one line edge")
    func lineSpline() throws {
        let drawing = try Self.drawing(
            Self.spline(
                degree: 3, knots: [0, 0, 0, 0, 1, 1, 1, 1],
                points: [SIMD2(0, 0), SIMD2(10, 5), SIMD2(20, 10), SIMD2(30, 15)]))
        let edges = Self.edges(of: drawing)
        #expect(edges.count == 1)
        if let edge = edges.first {
            #expect(edge.isLine)
            #expect(abs(edge.length - (30.0 * 30.0 + 15.0 * 15.0).squareRoot()) < 1e-6)
        }
    }

    @Test("a spline that is a circular arc is one arc edge")
    func arcSpline() throws {
        // A quarter circle of radius 50 about the origin, as a rational quadratic.
        let drawing = try Self.drawing(
            Self.spline(
                degree: 2, knots: [0, 0, 0, 1, 1, 1], weights: [1, 0.5.squareRoot(), 1],
                points: [SIMD2(50, 0), SIMD2(50, 50), SIMD2(0, 50)]))
        let edges = Self.edges(of: drawing)
        #expect(edges.count == 1)
        if let edge = edges.first {
            #expect(edge.isCircle)
            #expect(abs(edge.length - 50 * Double.pi / 2) < 1e-6)
        }
    }

    /// The control points and weights of a rational quadratic arc of radius 50 about the origin,
    /// over the first `quarters` quarter turns (up to 4), and its knots.
    private static func circleData(quarters: Int) -> (
        points: [SIMD2<Double>], weights: [Double], knots: [Double]
    ) {
        let r = 50.0
        let corner = [SIMD2(r, r), SIMD2(-r, r), SIMD2(-r, -r), SIMD2(r, -r)]
        let on = [SIMD2(r, 0), SIMD2(0, r), SIMD2(-r, 0), SIMD2(0, -r), SIMD2(r, 0)]
        var points = [on[0]]
        var weights = [1.0]
        var knots = [0.0, 0, 0]
        for k in 0..<quarters {
            points += [corner[k], on[k + 1]]
            weights += [Double(0.5).squareRoot(), 1]
            if k > 0 { knots += [Double(k), Double(k)] }
        }
        knots += [Double(quarters), Double(quarters), Double(quarters)]
        return (points, weights, knots)
    }

    @Test("a spline that is a whole circle is one circle edge, not two half turns")
    func circleSpline() throws {
        let data = Self.circleData(quarters: 4)
        let drawing = try Self.drawing(
            Self.spline(
                degree: 2, flags: 12, knots: data.knots, weights: data.weights,
                points: data.points))
        let edges = Self.edges(of: drawing)
        #expect(edges.count == 1)
        if let edge = edges.first {
            #expect(edge.isCircle)
            #expect(abs(edge.length - 2 * .pi * 50) < 1e-6)
        }
    }

    @Test("a spline that is three quarters of a circle is one arc edge")
    func threeQuarterSpline() throws {
        let data = Self.circleData(quarters: 3)
        let drawing = try Self.drawing(
            Self.spline(
                degree: 2, knots: data.knots, weights: data.weights, points: data.points))
        let edges = Self.edges(of: drawing)
        #expect(edges.count == 1)
        if let edge = edges.first {
            #expect(edge.isCircle)
            #expect(abs(edge.length - 50 * 1.5 * .pi) < 1e-6)
            #expect(simd_length(Self.xy(edge.endpoints.start) - SIMD2(50, 0)) < 1e-6)
            #expect(simd_length(Self.xy(edge.endpoints.end) - SIMD2(0, -50)) < 1e-6)
        }
    }

    // MARK: Splines that are curves

    @Test("a cubic spline is one B-spline edge that is the curve SwiftDXF evaluates")
    func smoothSpline() throws {
        // A cubic Bezier S-curve.
        let p: [SIMD2<Double>] = [SIMD2(0, 0), SIMD2(30, 80), SIMD2(70, -80), SIMD2(100, 0)]
        let drawing = try Self.drawing(
            Self.spline(degree: 3, knots: [0, 0, 0, 0, 1, 1, 1, 1], points: p))
        let edges = Self.edges(of: drawing)
        #expect(edges.count == 1)
        guard let edge = edges.first else { return }
        #expect(edge.curveType == .bsplineCurve)
        #expect(edge.parameterBounds?.first == 0)
        #expect(edge.parameterBounds?.last == 1)
        let worst = Self.worstGap(of: edge, from: try Self.theSpline(drawing))
        #expect(worst < 1e-6, "strays \(worst) from SwiftDXF's evaluation")
        // And from the cubic's own formula, which does not go through SwiftDXF.
        let formula = Self.worstGap(of: edge) { t in
            let a = p[0] + (p[1] - p[0]) * t
            let b = p[1] + (p[2] - p[1]) * t
            let c = p[2] + (p[3] - p[2]) * t
            let d = a + (b - a) * t
            let e = b + (c - b) * t
            return d + (e - d) * t
        }
        #expect(formula < 1e-9, "strays \(formula) from the Bezier formula")
        // Nothing was approximated, so nothing is said of it.
        #expect(DXFLoader.shapes(of: drawing).warnings.filter(\.isShapesPathOnly).isEmpty)
    }

    @Test("a cubic spline with interior knots keeps them, and its parameter range")
    func interiorKnots() throws {
        let p: [SIMD2<Double>] = [
            SIMD2(0, 0), SIMD2(10, 25), SIMD2(30, 30), SIMD2(50, 10), SIMD2(70, 25),
            SIMD2(80, 0),
        ]
        let drawing = try Self.drawing(
            Self.spline(degree: 3, knots: [0, 0, 0, 0, 1, 2, 3, 3, 3, 3], points: p))
        let edges = Self.edges(of: drawing)
        #expect(edges.count == 1)
        guard let edge = edges.first else { return }
        #expect(edge.curveType == .bsplineCurve)
        #expect(edge.parameterBounds?.first == 0)
        #expect(edge.parameterBounds?.last == 3)
        let worst = Self.worstGap(of: edge, from: try Self.theSpline(drawing))
        #expect(worst < 1e-6, "strays \(worst) from SwiftDXF's evaluation")
    }

    @Test("a spline with unclamped knots, as AutoCAD writes a uniform one, has their range")
    func unclampedKnots() throws {
        let p: [SIMD2<Double>] = [
            SIMD2(0, 0), SIMD2(10, 25), SIMD2(30, 30), SIMD2(50, 10), SIMD2(70, 25),
            SIMD2(90, 0), SIMD2(100, 20),
        ]
        // Seven control points and degree 3 need 11 knots; the curve runs over [3, 7].
        let drawing = try Self.drawing(
            Self.spline(degree: 3, knots: (0...10).map(Double.init), points: p))
        let edges = Self.edges(of: drawing)
        #expect(edges.count == 1)
        guard let edge = edges.first else { return }
        #expect(edge.curveType == .bsplineCurve)
        #expect(edge.parameterBounds?.first == 3)
        #expect(edge.parameterBounds?.last == 7)
        let worst = Self.worstGap(of: edge, from: try Self.theSpline(drawing))
        #expect(worst < 1e-6, "strays \(worst) from SwiftDXF's evaluation")
    }

    @Test("a rational spline keeps its weights")
    func rationalSpline() throws {
        // A quadratic Bezier with a middle weight of 2 is an arc of a hyperbola, not a circle.
        let p: [SIMD2<Double>] = [SIMD2(0, 0), SIMD2(50, 80), SIMD2(100, 0)]
        let w = 2.0
        let drawing = try Self.drawing(
            Self.spline(degree: 2, knots: [0, 0, 0, 1, 1, 1], weights: [1, w, 1], points: p))
        let edges = Self.edges(of: drawing)
        #expect(edges.count == 1)
        guard let edge = edges.first else { return }
        #expect(edge.curveType == .bsplineCurve)
        let worst = Self.worstGap(of: edge, from: try Self.theSpline(drawing))
        #expect(worst < 1e-6, "strays \(worst) from SwiftDXF's evaluation")
        // The rational Bezier formula, which does not go through SwiftDXF.
        let formula = Self.worstGap(of: edge) { t in
            let b0 = (1 - t) * (1 - t)
            let b1 = 2 * (1 - t) * t * w
            let b2 = t * t
            return (p[0] * b0 + p[1] * b1 + p[2] * b2) / (b0 + b1 + b2)
        }
        #expect(formula < 1e-9, "strays \(formula) from the rational Bezier formula")
        // Without the weight the middle of the curve is at y = 40; with it, 160 / 3.
        if let middle = edge.point(at: 0.5) {
            #expect(abs(middle.y - 160.0 / 3) < 1e-9, "\(middle.y)")
        }
    }

    @Test("a closed periodic spline, its control points wrapped, is one closed B-spline edge")
    func closedSpline() throws {
        // Six control points, closed as AutoCAD writes it: the first three again at the end, and
        // a uniform knot vector, so the curve over [3, 9] returns to where it began.
        let ring: [SIMD2<Double>] = [
            SIMD2(40, 0), SIMD2(20, 35), SIMD2(-20, 35), SIMD2(-40, 0), SIMD2(-20, -35),
            SIMD2(20, -35),
        ]
        let drawing = try Self.drawing(
            Self.spline(
                degree: 3, flags: 11, knots: (0...12).map(Double.init),
                points: ring + Array(ring.prefix(3))))
        let edges = Self.edges(of: drawing)
        #expect(edges.count == 1, "no line is needed to close it")
        guard let edge = edges.first else { return }
        #expect(edge.curveType == .bsplineCurve)
        #expect(edge.isClosed3D)
        #expect(simd_length(edge.endpoints.start - edge.endpoints.end) < 1e-9)
        let worst = Self.worstGap(of: edge, from: try Self.theSpline(drawing))
        #expect(worst < 1e-6, "strays \(worst) from SwiftDXF's evaluation")
    }

    @Test("a spline flagged closed whose curve does not return is closed by a line")
    func closedByLine() throws {
        let p: [SIMD2<Double>] = [SIMD2(0, 0), SIMD2(30, 80), SIMD2(70, -80), SIMD2(100, 0)]
        let drawing = try Self.drawing(
            Self.spline(degree: 3, flags: 9, knots: [0, 0, 0, 0, 1, 1, 1, 1], points: p))
        let edges = Self.edges(of: drawing)
        #expect(edges.count == 2)
        #expect(edges.filter { $0.curveType == .bsplineCurve }.count == 1)
        let lines = edges.filter(\.isLine)
        #expect(lines.count == 1)
        if let line = lines.first {
            // From where the curve ends, (100, 0), back to where it began.
            #expect(abs(line.length - 100) < 1e-9)
        }
    }

    // MARK: Splines of fit points

    @Test("a spline of fit points alone is a B-spline through every one of them")
    func fitPointSpline() throws {
        let fit: [SIMD2<Double>] = [
            SIMD2(0, 0), SIMD2(20, 30), SIMD2(45, 35), SIMD2(70, 10), SIMD2(100, 25),
        ]
        let drawing = try Self.drawing(Self.spline(degree: 3, flags: 8, fit: fit))
        let edges = Self.edges(of: drawing)
        #expect(edges.count == 1)
        guard let edge = edges.first else { return }
        #expect(edge.curveType == .bsplineCurve)
        for point in fit {
            let nearest = Self.nearest(on: edge, to: point)
            #expect(nearest < 1e-6, "\(point) is \(nearest) from the curve")
        }
    }

    @Test("a closed spline of fit points is a closed curve through them")
    func closedFitPointSpline() throws {
        let fit: [SIMD2<Double>] = [SIMD2(40, 0), SIMD2(0, 30), SIMD2(-40, 0), SIMD2(0, -30)]
        let drawing = try Self.drawing(Self.spline(degree: 3, flags: 9, fit: fit))
        let edges = Self.edges(of: drawing)
        #expect(edges.count == 1)
        guard let edge = edges.first else { return }
        #expect(edge.isClosed3D)
        for point in fit {
            let nearest = Self.nearest(on: edge, to: point)
            #expect(nearest < 1e-6, "\(point) is \(nearest) from the curve")
        }
    }

    @Test("a spline of two fit points is a line")
    func twoFitPoints() throws {
        let drawing = try Self.drawing(
            Self.spline(degree: 3, flags: 8, fit: [SIMD2(0, 0), SIMD2(30, 40)]))
        let edges = Self.edges(of: drawing)
        #expect(edges.count == 1)
        #expect(edges.first?.isLine == true)
    }

    // MARK: The fallback

    @Test("a spline OCCT would not build as its curve is fitted to lines and arcs, and counted")
    func splineFallback() throws {
        let p: [SIMD2<Double>] = [SIMD2(0, 0), SIMD2(30, 80), SIMD2(70, -80), SIMD2(100, 0)]
        let drawing = try Self.drawing(
            Self.spline(degree: 3, knots: [0, 0, 0, 0, 1, 1, 1, 1], points: p))
        let result = DXFLoader.shapes(of: drawing, curves: { _, _ in .notBuilt })
        let edges = Self.edges(of: result)
        #expect(edges.count > 1)
        #expect(edges.allSatisfy { $0.isLine || $0.isCircle }, "lines and arcs only")
        // Within the tolerance of the curve, as #75 had it.
        let tolerance = Self.tolerance(of: drawing)
        let spline = try Self.theSpline(drawing)
        let reference = spline.flattened(tolerance: tolerance / 1_000).map { SIMD2($0.x, $0.y) }
        #expect(Self.farthest(edges, from: reference) <= tolerance)
        #expect(!result.warnings.contains { $0.kind == .notBuilt }, "\(result.warnings)")
        let fitted = result.warnings.filter { $0.kind == .fitted }
        #expect(fitted.count == 1)
        if let warning = fitted.first {
            #expect(warning.type == "SPLINE")
            #expect(warning.layer == "0")
            #expect(warning.count == 1)
            #expect(
                warning.message
                    == "1 SPLINE entities on layer 0 could not be built by OCCT as the curve "
                    + "itself, so they are in the compound as lines and arcs fitted to them")
        }
    }

    @Test("an ellipse OCCT would not build is fitted to lines and arcs, and counted")
    func ellipseFallback() throws {
        let center = SIMD2(5.0, -12.0)
        let major = SIMD2(60.0, 35.0)
        let drawing = try Self.drawing(Self.ellipse(center: center, major: major, ratio: 0.3))
        let result = DXFLoader.shapes(of: drawing, curves: { _, _ in .notBuilt })
        let edges = Self.edges(of: result)
        #expect(edges.count > 1)
        #expect(edges.allSatisfy { $0.isLine || $0.isCircle })
        let reference = (0...20_000).map {
            Self.ellipsePoint(
                center: center, major: major, ratio: 0.3, at: 2 * .pi * Double($0) / 20_000)
        }
        #expect(Self.farthest(edges, from: reference) <= Self.tolerance(of: drawing))
        #expect(!result.warnings.contains { $0.kind == .notBuilt }, "\(result.warnings)")
        let fitted = result.warnings.filter { $0.kind == .fitted }
        #expect(
            fitted.map { "\($0.type ?? "-")@\($0.layer ?? "-")x\($0.count)" } == ["ELLIPSE@0x1"])
    }

    @Test("a fitted curve is not called unbuilt, and geometry with no edge is not called fitted")
    func fittedAndNotBuiltApart() throws {
        // The line has an infinite coordinate, so OCCT makes no edge of it and it is not in the
        // compound; the ellipse is, as its fit.
        let drawing = try Self.drawing(
            Self.ellipse(center: SIMD2(0, 0), major: SIMD2(40, 0), ratio: 0.5)
                + ["0", "LINE", "8", "L", "10", "inf", "20", "1", "11", "3", "21", "1"])
        let result = DXFLoader.shapes(of: drawing, curves: { _, _ in .notBuilt })
        func found(_ kind: DrawingWarning.Kind) -> [String] {
            result.warnings.filter { $0.kind == kind }.map {
                "\($0.type ?? "-")@\($0.layer ?? "-")x\($0.count)"
            }
        }
        #expect(found(.fitted) == ["ELLIPSE@0x1"], "\(result.warnings)")
        #expect(found(.notBuilt) == ["LINE@Lx1"], "\(result.warnings)")
        let edges = Self.edges(of: result)
        #expect(edges.count > 1)
        #expect(edges.allSatisfy { $0.isLine || $0.isCircle })
    }

    @Test("a spline OCCT's own B-spline refuses is fitted to lines and arcs, and counted")
    func splineOCCTRefuses() throws {
        // Two quadratic Beziers joined with an interior knot of multiplicity 3, one more than the
        // degree: SwiftDXF evaluates a curve that breaks in the middle, and OCCT 8.0.2 will not
        // make a B-spline of it. No fault is injected here.
        let p: [SIMD2<Double>] = [
            SIMD2(0, 0), SIMD2(20, 40), SIMD2(40, 0), SIMD2(60, 0), SIMD2(80, 40), SIMD2(100, 0),
        ]
        let drawing = try Self.drawing(
            Self.spline(degree: 2, knots: [0, 0, 0, 1, 1, 1, 2, 2, 2], points: p))
        let result = DXFLoader.shapes(of: drawing)
        let edges = Self.edges(of: result)
        #expect(edges.count > 1)
        #expect(edges.allSatisfy { $0.isLine || $0.isCircle })
        #expect(!result.warnings.contains { $0.kind == .notBuilt }, "\(result.warnings)")
        let fitted = result.warnings.filter { $0.kind == .fitted }
        #expect(fitted.map { "\($0.type ?? "-")x\($0.count)" } == ["SPLINEx1"])
    }

    @Test("nothing is counted for a curve that was built")
    func builtIsNotCounted() throws {
        let drawing = try Self.drawing(
            Self.ellipse(center: SIMD2(5, 5), major: SIMD2(30, 10), ratio: 0.5)
                + Self.spline(
                    degree: 3, knots: [0, 0, 0, 0, 1, 1, 1, 1],
                    points: [SIMD2(0, 0), SIMD2(30, 80), SIMD2(70, -80), SIMD2(100, 0)]))
        let result = DXFLoader.shapes(of: drawing)
        #expect(result.warnings.filter(\.isShapesPathOnly).isEmpty, "\(result.warnings)")
        #expect(Self.edges(of: result).count == 2)
    }

    // MARK: A fixture

    @Test("the repo's spline fixture loads as its B-spline and a line")
    func fixtureSpline() throws {
        let url = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
            .appendingPathComponent("Fixtures/DXF/spline.dxf")
        let drawing = try DXF.read(contentsOf: url, options: DXFLoader.shapeReadOptions)
        let edges = Self.edges(of: drawing)
        #expect(edges.count == 2)
        #expect(edges.filter(\.isLine).count == 1)
        let curves = edges.filter { $0.curveType == .bsplineCurve }
        #expect(curves.count == 1)
        if let curve = curves.first {
            let worst = Self.worstGap(of: curve, from: try Self.theSpline(drawing))
            #expect(worst < 1e-6, "strays \(worst) from SwiftDXF's evaluation")
        }
    }
}

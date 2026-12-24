import Foundation
import OCCTSwift
import SwiftDXF
import Testing
import simd

@testable import OCCTSwiftIO

/// A face that an ellipse or a spline bounds has that curve as an edge (#136), and its area is the
/// curve's and not that of the lines and arcs SwiftDXF fits to it.
@Suite("Ellipses and splines on a contour face")
struct DXFContourCurveTests {

    // MARK: Building drawings

    private typealias P = (x: Double, y: Double)

    private static func line(_ a: P, _ b: P, layer: String = "0") -> DXF.Entity {
        .line(a: DXF.Point(a.x, a.y), b: DXF.Point(b.x, b.y), layer: layer, color: 256)
    }

    private static func rectangle(_ width: Double, _ height: Double) -> [DXF.Entity] {
        [
            line((0, 0), (width, 0)), line((width, 0), (width, height)),
            line((width, height), (0, height)), line((0, height), (0, 0)),
        ]
    }

    private static func ellipse(
        center: P, major: P, ratio: Double, start: Double = 0, end: Double = 2 * .pi,
        layer: String = "0"
    ) -> DXF.Entity {
        .ellipse(
            center: DXF.Point(center.x, center.y), majorAxis: DXF.Point(major.x, major.y),
            ratio: ratio, startParam: start, endParam: end, layer: layer, color: 256)
    }

    /// A cubic Bezier curve as a `SPLINE` of four control points.
    private static func bezier(_ points: [P]) -> DXF.Entity {
        .spline(
            DXF.Spline(
                degree: 3, flags: 8, controlPoints: points.map { DXF.Point($0.x, $0.y) },
                knots: [0, 0, 0, 0, 1, 1, 1, 1]))
    }

    // MARK: Measuring

    private static func edges(of face: DXFContourFace) -> [Edge] {
        ([face.outerWire] + face.holeWires).flatMap { $0.edges() }
    }

    private static func kinds(of face: DXFContourFace) -> [Edge.CurveType: Int] {
        edges(of: face).reduce(into: [:]) { $0[$1.curveType, default: 0] += 1 }
    }

    /// The area a wire goes round, positive when it goes counter-clockwise seen from +Z: each
    /// edge is walked the way the wire has it, by 200 points.
    private static func signedArea(of wire: Wire) throws -> Double {
        let shape = try #require(Shape.fromWire(wire))
        var sum = 0.0
        for part in shape.subShapes(ofType: .edge) {
            let edge = try #require(Edge(part))
            var points = edge.points(count: 200)
            if part.orientation == .reversed { points.reverse() }
            for (a, b) in zip(points, points.dropFirst()) { sum += (a.x * b.y - b.x * a.y) / 2 }
        }
        return sum
    }

    private static func area(_ face: DXFContourFace) throws -> Double {
        try #require(face.face.surfaceArea)
    }

    private static func near(_ a: Double, _ b: Double, _ tolerance: Double = 1e-9) -> Bool {
        abs(a - b) <= tolerance * max(1, abs(b))
    }

    /// The integral of `(x dy - y dx) / 2` along a cubic Bezier curve.
    ///
    /// Its share of the area of a loop it is a side of. Simpson's rule, which is exact enough for
    /// a polynomial of degree 5.
    private static func areaTerm(ofBezier p: [P]) -> Double {
        func value(_ t: Double) -> Double {
            let u = 1 - t
            let b = [u * u * u, 3 * u * u * t, 3 * u * t * t, t * t * t]
            let d = [-3 * u * u, 3 * u * u - 6 * u * t, 6 * u * t - 3 * t * t, 3 * t * t]
            let x = zip(b, p).reduce(0) { $0 + $1.0 * $1.1.x }
            let y = zip(b, p).reduce(0) { $0 + $1.0 * $1.1.y }
            let dx = zip(d, p).reduce(0) { $0 + $1.0 * $1.1.x }
            let dy = zip(d, p).reduce(0) { $0 + $1.0 * $1.1.y }
            return (x * dy - y * dx) / 2
        }
        let n = 2000
        let h = 1 / Double(n)
        var sum = value(0) + value(1)
        for i in 1..<n { sum += value(h * Double(i)) * (i % 2 == 1 ? 4 : 2) }
        return sum * h / 3
    }

    /// The same term for the line from `a` to `b`.
    private static func areaTerm(_ a: P, _ b: P) -> Double { (a.x * b.y - b.x * a.y) / 2 }

    // MARK: A whole curve

    @Test func t_wholeEllipseIsOneEllipseEdge() throws {
        let drawing = DXF.Drawing(entities: [
            Self.ellipse(center: (10, 5), major: (30, 10), ratio: 0.4)
        ])
        let result = DXFLoader.contourFaces(of: drawing)
        #expect(result.faces.count == 1 && result.unbuilt.isEmpty)
        let face = try #require(result.faces.first)
        #expect(Self.kinds(of: face) == [.ellipse: 1])
        #expect(face.face.isValid)
        // The major radius is the square root of 1000, the minor 0.4 of it.
        #expect(Self.near(try Self.area(face), Double.pi * 1000 * 0.4))
        #expect(face.trueCurves == [drawing.identity(ofEntityAt: 0)])
        #expect(face.fittedCurves.isEmpty && result.fittedCurves.isEmpty)
        // The contour is still the fit, and its area the fit's: near the curve's, and not it.
        #expect(face.contour.outer.segments.count > 4)
        #expect(Self.near(face.area, try Self.area(face), 1e-4))
        #expect(!Self.near(face.area, try Self.area(face), 1e-12))
    }

    @Test func t_ellipseHoleIsOneEllipseEdge() throws {
        let drawing = DXF.Drawing(
            entities: Self.rectangle(100, 60) + [
                Self.ellipse(center: (30, 30), major: (15, 5), ratio: 0.4)
            ])
        let result = DXFLoader.contourFaces(of: drawing)
        let face = try #require(result.faces.first)
        #expect(result.faces.count == 1 && face.holeWires.count == 1)
        #expect(face.holeWires.first?.edges().map(\.curveType) == [.ellipse])
        #expect(Self.kinds(of: face) == [.line: 4, .ellipse: 1])
        #expect(face.face.isValid)
        #expect(Self.near(try Self.area(face), 6000 - Double.pi * 250 * 0.4))
        #expect(face.trueCurves == [drawing.identity(ofEntityAt: 4)])
    }

    // MARK: A curve that is one side of a loop

    @Test func t_ellipticalArcClosedByALine() throws {
        let drawing = DXF.Drawing(entities: [
            Self.ellipse(center: (0, 0), major: (20, 0), ratio: 0.5, start: 0, end: .pi),
            Self.line((-20, 0), (20, 0)),
        ])
        let face = try #require(DXFLoader.contourFaces(of: drawing).faces.first)
        #expect(Self.kinds(of: face) == [.line: 1, .ellipse: 1])
        #expect(face.face.isValid)
        #expect(Self.near(try Self.area(face), Double.pi * 20 * 10 / 2))
    }

    /// The loop goes along the spline from its start to its end, and from its end to its start.
    @Test(arguments: [false, true])
    func t_regionClosedByLinesAndOneSpline(backwards: Bool) throws {
        let top: [P] = [(40, 20), (30, 35), (10, 5), (0, 20)]
        let drawing = DXF.Drawing(entities: [
            Self.line((0, 0), (40, 0)), Self.line((40, 0), (40, 20)),
            Self.bezier(backwards ? top.reversed() : top), Self.line((0, 20), (0, 0)),
        ])
        let result = DXFLoader.contourFaces(of: drawing)
        let face = try #require(result.faces.first)
        #expect(result.faces.count == 1)
        #expect(Self.kinds(of: face) == [.line: 3, .bsplineCurve: 1])
        #expect(face.face.isValid)
        let expected =
            Self.areaTerm((0, 0), (40, 0)) + Self.areaTerm((40, 0), (40, 20))
            + Self.areaTerm(ofBezier: top) + Self.areaTerm((0, 20), (0, 0))
        #expect(Self.near(try Self.area(face), expected))
        #expect(face.trueCurves == [drawing.identity(ofEntityAt: 2)])
        #expect(face.fittedCurves.isEmpty)
    }

    @Test func t_twoSplinesEndToEndAreTwoEdges() throws {
        let right: [P] = [(40, 20), (35, 30), (25, 30), (20, 25)]
        let left: [P] = [(20, 25), (15, 20), (5, 15), (0, 20)]
        let drawing = DXF.Drawing(entities: [
            Self.line((0, 0), (40, 0)), Self.line((40, 0), (40, 20)), Self.bezier(right),
            Self.bezier(left), Self.line((0, 20), (0, 0)),
        ])
        let face = try #require(DXFLoader.contourFaces(of: drawing).faces.first)
        #expect(Self.kinds(of: face) == [.line: 3, .bsplineCurve: 2])
        #expect(face.face.isValid)
        let expected =
            Self.areaTerm((0, 0), (40, 0)) + Self.areaTerm((40, 0), (40, 20))
            + Self.areaTerm(ofBezier: right) + Self.areaTerm(ofBezier: left)
            + Self.areaTerm((0, 20), (0, 0))
        #expect(Self.near(try Self.area(face), expected))
        #expect(face.trueCurves.count == 2)
    }

    // MARK: Which way the wire goes

    /// The outer wire goes counter-clockwise whichever way its curves were drawn, and whichever
    /// edge it starts with.
    @Test func t_outerWireGoesCounterClockwise() throws {
        let top: [P] = [(40, 20), (30, 35), (10, 5), (0, 20)]
        let drawings: [[DXF.Entity]] = [
            [Self.ellipse(center: (10, 5), major: (30, 10), ratio: 0.4)],
            // The spline is drawn against the loop, and is the first edge of the wire.
            [
                Self.bezier(top.reversed()), Self.line((0, 20), (0, 0)),
                Self.line((0, 0), (40, 0)), Self.line((40, 0), (40, 20)),
            ],
            // A closed spline drawn clockwise, which is a loop on its own.
            [
                .spline(
                    DXF.Spline(
                        degree: 3, flags: 8,
                        controlPoints: [(0, 0), (0, 20), (30, 20), (30, 0), (0, 0)].map {
                            DXF.Point($0.0, $0.1)
                        },
                        knots: [0, 0, 0, 0, 1, 2, 2, 2, 2]))
            ],
            // The loop starts with an arc that bulges clockwise, and has no curve.
            [
                .polyline(
                    vertices: [
                        DXF.PolyVertex(DXF.Point(0, 0), bulge: -0.3),
                        DXF.PolyVertex(DXF.Point(40, 0)),
                        DXF.PolyVertex(DXF.Point(40, 30)),
                        DXF.PolyVertex(DXF.Point(0, 30)),
                    ], closed: true, layer: "0", color: 256)
            ],
        ]
        for (index, entities) in drawings.enumerated() {
            let result = DXFLoader.contourFaces(of: DXF.Drawing(entities: entities))
            let face = try #require(result.faces.first, "drawing \(index)")
            #expect(face.fittedCurves.isEmpty, "drawing \(index)")
            let turned = try Self.signedArea(of: face.outerWire)
            #expect(turned > 0, "drawing \(index) goes round \(turned)")
            #expect(Self.near(turned, face.area, 1e-3), "drawing \(index)")
            #expect(face.face.isValid, "drawing \(index)")
        }
    }

    // MARK: Ends that do not meet exactly

    /// A line that ends 0.005 mm from each end of the arc joins it, within the join tolerance of
    /// 0.01 mm: the line is drawn to where the arc ends.
    @Test func t_lineBesideACurveIsDrawnToItsEnd() throws {
        let drawing = DXF.Drawing(entities: [
            Self.ellipse(center: (0, 0), major: (20, 0), ratio: 0.5, start: 0, end: .pi),
            Self.line((-20, 0.005), (20, -0.005)),
        ])
        let face = try #require(DXFLoader.contourFaces(of: drawing).faces.first)
        #expect(Self.kinds(of: face) == [.line: 1, .ellipse: 1])
        #expect(face.face.isValid)
        #expect(Self.near(try Self.area(face), Double.pi * 20 * 10 / 2))
        let ends = Self.edges(of: face).filter { $0.curveType == .line }.map(\.endpoints)
        for end in ends.flatMap({ [$0.start, $0.end] }) {
            #expect(abs(end.y) < 1e-9 && abs(abs(end.x) - 20) < 1e-9)
        }
    }

    /// Two splines whose ends are 0.001 mm apart join within the join tolerance, and neither end
    /// can be moved: one is the curve and the other keeps its fit, and says so.
    @Test func t_twoCurvesWhoseEndsAreApartKeepOneFit() throws {
        let drawing = DXF.Drawing(entities: [
            Self.line((0, 0), (40, 0)), Self.line((40, 0), (40, 20)),
            Self.bezier([(40, 20), (35, 30), (25, 30), (20, 25)]),
            Self.bezier([(20, 25.001), (15, 20), (5, 15), (0, 20)]), Self.line((0, 20), (0, 0)),
        ])
        let result = DXFLoader.contourFaces(of: drawing)
        let face = try #require(result.faces.first)
        #expect(face.face.isValid)
        #expect(Self.kinds(of: face)[.bsplineCurve] == 1)
        #expect(face.trueCurves.count == 1)
        #expect(face.fittedCurves.map(\.reason) == [.endsApart])
        #expect(Set(face.trueCurves + face.fittedCurves.map(\.entity)).count == 2)
        #expect(result.fittedCurves == face.fittedCurves)
        #expect(Self.near(try Self.area(face), face.area, 1e-4))
    }

    // MARK: Units, layers

    @Test func t_curveIsInMillimetresWhenTheDrawingIsInInches() throws {
        let drawing = DXF.Drawing(
            entities: [Self.ellipse(center: (1, 1), major: (0, 2), ratio: 0.5)], insUnits: 1)
        let result = DXFLoader.contourFaces(of: drawing)
        let face = try #require(result.faces.first)
        #expect(result.unitScale == 25.4)
        #expect(Self.kinds(of: face) == [.ellipse: 1])
        #expect(Self.near(try Self.area(face), Double.pi * 2 * 1 * 25.4 * 25.4))
        let bounds = try #require(face.face.bounds)
        #expect(Self.near(bounds.max.y, 3 * 25.4, 1e-6) && Self.near(bounds.min.x, 0, 1e-6))
    }

    @Test func t_curveOnALayerThatIsNotReadIsNotReported() throws {
        let drawing = DXF.Drawing(
            entities: Self.rectangle(100, 60) + [
                Self.ellipse(center: (30, 30), major: (15, 5), ratio: 0.4, layer: "NOTES")
            ])
        let result = DXFLoader.contourFaces(of: drawing, options: .init(excludedLayers: ["notes"]))
        let face = try #require(result.faces.first)
        #expect(face.holeWires.isEmpty && face.trueCurves.isEmpty && face.fittedCurves.isEmpty)
    }

    // MARK: The fit, kept

    /// OCCT refuses the curve: the face is the face of the fit, and names the curve.
    @Test func t_curveOCCTRefusesKeepsItsFit() throws {
        let drawing = DXF.Drawing(
            entities: Self.rectangle(100, 60) + [
                Self.ellipse(center: (30, 30), major: (15, 5), ratio: 0.4)
            ])
        let result = DXFLoader.contourFaces(of: drawing, options: .init()) { _ in .notBuilt }
        let face = try #require(result.faces.first)
        #expect(result.unbuilt.isEmpty && face.face.isValid)
        #expect(face.trueCurves.isEmpty)
        #expect(
            face.fittedCurves == [
                .init(
                    entity: drawing.identity(ofEntityAt: 4), entityIndex: 4, reason: .curveNotBuilt)
            ])
        let kinds = Self.kinds(of: face)
        #expect(kinds[.ellipse] == nil && kinds[.line] == 4 && (kinds[.circle] ?? 0) > 4)
        #expect(Self.near(try Self.area(face), face.area, 1e-9))
        #expect(result.maxFitDeviation > 0 && result.maxFitDeviation <= 0.01)
    }

    /// The curve's edges do not make a wire with the loop's: the loop is the fit, and says so.
    @Test func t_curveThatMakesNoWireKeepsItsFit() throws {
        let drawing = DXF.Drawing(entities: [
            Self.ellipse(center: (0, 0), major: (20, 0), ratio: 0.5, start: 0, end: .pi),
            Self.line((-20, 0), (20, 0)),
        ])
        // An arc that starts and ends where the curve does, with a line 5 mm away after it.
        let result = DXFLoader.contourFaces(of: drawing, options: .init()) { _ in
            guard let arc = PlanarEdge.arc(center: DXF.Point2(0, 0), radius: 20, from: 0, to: .pi),
                let stray = PlanarEdge.line(from: DXF.Point2(-20, 5), to: DXF.Point2(-20, 0))
            else { return .notBuilt }
            return .edges([arc, stray])
        }
        let face = try #require(result.faces.first)
        #expect(face.trueCurves.isEmpty)
        #expect(face.fittedCurves.map(\.reason) == [.boundaryNotBuilt])
        #expect(Self.kinds(of: face)[.ellipse] == nil)
        #expect(Self.near(try Self.area(face), face.area, 1e-9))
    }

    /// A face that is not valid with the curve is the face of the fit: here the edges handed back
    /// for a hole are a circle that crosses the outline.
    @Test func t_faceNotValidWithTheCurveKeepsItsFit() throws {
        let drawing = DXF.Drawing(
            entities: Self.rectangle(100, 60) + [
                Self.ellipse(center: (30, 30), major: (15, 5), ratio: 0.4)
            ])
        let result = DXFLoader.contourFaces(of: drawing, options: .init()) { run in
            // A circle through the ellipse's start, about a centre 100 mm to its left.
            let start = run.fit.pieces[0].segment.start
            guard
                let circle = PlanarEdge.arc(
                    center: DXF.Point2(start.x - 100, start.y), radius: 100, from: 0,
                    to: 2 * .pi)
            else { return .notBuilt }
            return .edges([circle])
        }
        let face = try #require(result.faces.first)
        #expect(face.face.isValid && face.trueCurves.isEmpty)
        #expect(face.fittedCurves.map(\.reason) == [.boundaryNotBuilt])
        #expect(Self.near(try Self.area(face), 6000 - Double.pi * 250 * 0.4, 1e-4))
    }

    /// An outline that crosses itself is not a valid face with the curve or with the fit, so the
    /// fit would mend nothing: the face keeps the curve.
    @Test func t_faceNotValidEitherWayKeepsTheCurve() throws {
        let drawing = DXF.Drawing(entities: [
            Self.bezier([(0, 0), (10, -10), (30, -10), (40, 0)]), Self.line((40, 0), (0, 30)),
            Self.line((0, 30), (40, 40)), Self.line((40, 40), (0, 0)),
        ])
        let result = DXFLoader.contourFaces(of: drawing)
        let face = try #require(result.faces.first)
        #expect(!face.face.isValid)
        #expect(face.trueCurves == [drawing.identity(ofEntityAt: 0)])
        #expect(face.fittedCurves.isEmpty)
        #expect(Self.kinds(of: face) == [.line: 3, .bsplineCurve: 1])
        let fit = DXFLoader.contourFaces(of: drawing, options: .init()) { _ in .notBuilt }
        #expect(fit.faces.first?.face.isValid == false)
    }

    // MARK: A stretch of a curve

    /// A loop that turns off an elliptical arc part way along it, where a line meets the end of a
    /// piece of its fit, has the arc cut to the stretch it uses.
    @Test func t_loopThatUsesAStretchOfACurveHasThatStretch() throws {
        let arc = Self.ellipse(center: (0, 0), major: (20, 0), ratio: 0.5, start: 0, end: .pi)
        let pieces = try #require(arc.fitted(tolerance: 0.01)).pieces
        #expect(pieces.count > 2)
        // Where one piece of the fit ends and the next begins, about half way along. The rest of
        // the arc, from there to its end, is on no loop.
        let turn = pieces[pieces.count / 2].segment.end
        let drawing = DXF.Drawing(entities: [
            arc, Self.line((20, 0), (25, 25)), Self.line((25, 25), (turn.x, turn.y)),
        ])
        let result = DXFLoader.contourFaces(of: drawing)
        let face = try #require(result.faces.first)
        #expect(result.faces.count == 1 && face.face.isValid)
        #expect(Self.kinds(of: face) == [.line: 2, .ellipse: 1])
        #expect(face.trueCurves == [drawing.identity(ofEntityAt: 0)])
        #expect(face.fittedCurves.isEmpty)
        // The arc from parameter 0 to the turn sweeps a b / 2 for each radian.
        let parameter = atan2(turn.y / 10, turn.x / 20)
        let expected =
            20 * 10 * parameter / 2 + Self.areaTerm((turn.x, turn.y), (25, 25))
            + Self.areaTerm((25, 25), (20, 0))
        #expect(Self.near(try Self.area(face), abs(expected)))
        let ellipse = try #require(Self.edges(of: face).first { $0.curveType == .ellipse })
        let ends = [ellipse.endpoints.start, ellipse.endpoints.end]
        #expect(ends.contains { hypot($0.x - turn.x, $0.y - turn.y) < 1e-7 })
        #expect(ends.contains { hypot($0.x - 20, $0.y) < 1e-7 })
    }

    /// The same from the other end of the arc: the stretch runs to where the curve ends.
    @Test func t_loopThatUsesTheLastStretchOfACurveHasThatStretch() throws {
        let arc = Self.ellipse(center: (0, 0), major: (20, 0), ratio: 0.5, start: 0, end: .pi)
        let pieces = try #require(arc.fitted(tolerance: 0.01)).pieces
        let turn = pieces[pieces.count / 2].segment.end
        let drawing = DXF.Drawing(entities: [
            arc, Self.line((-20, 0), (-25, 25)), Self.line((-25, 25), (turn.x, turn.y)),
        ])
        let face = try #require(DXFLoader.contourFaces(of: drawing).faces.first)
        #expect(face.face.isValid && face.fittedCurves.isEmpty)
        #expect(Self.kinds(of: face) == [.line: 2, .ellipse: 1])
        let parameter = atan2(turn.y / 10, turn.x / 20)
        let expected =
            20 * 10 * (Double.pi - parameter) / 2 + Self.areaTerm((-20, 0), (-25, 25))
            + Self.areaTerm((-25, 25), (turn.x, turn.y))
        #expect(Self.near(try Self.area(face), abs(expected)))
        #expect(try Self.signedArea(of: face.outerWire) > 0)
    }

    /// A curve of two edges, as a spline and the line that closes it are, is not cut: the stretch
    /// keeps its fit and says so.
    @Test func t_stretchOfACurveThatIsNotCutKeepsItsFit() throws {
        let arc = Self.ellipse(center: (0, 0), major: (20, 0), ratio: 0.5, start: 0, end: .pi)
        let pieces = try #require(arc.fitted(tolerance: 0.01)).pieces
        let turn = pieces[pieces.count / 2].segment.end
        let drawing = DXF.Drawing(entities: [
            arc, Self.line((20, 0), (25, 25)), Self.line((25, 25), (turn.x, turn.y)),
        ])
        let result = DXFLoader.contourFaces(of: drawing, options: .init()) { run in
            guard case .edges(let edges) = DXFLoader.trueEdges(of: run),
                let closing = PlanarEdge.line(from: DXF.Point2(-20, 0), to: DXF.Point2(20, 0))
            else { return .notBuilt }
            return .edges(edges + [closing])
        }
        let face = try #require(result.faces.first)
        #expect(face.face.isValid && face.trueCurves.isEmpty)
        #expect(Self.kinds(of: face)[.ellipse] == nil)
        #expect(
            face.fittedCurves == [
                .init(entity: drawing.identity(ofEntityAt: 0), entityIndex: 0, reason: .partNotCut)
            ])
        #expect(Self.near(try Self.area(face), face.area, 1e-9))
    }

    /// An ellipse a rounding short of a whole turn is the whole ellipse.
    ///
    /// A writer that rounds 2 pi to six decimals leaves it a millionth of a millimetre open, and
    /// SwiftDXF joins its ends.
    @Test func t_ellipseShortOfAWholeTurnByARoundingIsWhole() throws {
        let drawing = DXF.Drawing(entities: [
            Self.ellipse(center: (4.337498, 1.700001), major: (1.925, 0), ratio: 0.5, end: 6.283185)
        ])
        let result = DXFLoader.contourFaces(of: drawing)
        let face = try #require(result.faces.first)
        #expect(Self.kinds(of: face) == [.ellipse: 1])
        #expect(face.face.isValid && face.fittedCurves.isEmpty)
        #expect(Self.near(try Self.area(face), Double.pi * 1.925 * 1.925 * 0.5))
        let edge = try #require(Self.edges(of: face).first)
        #expect(simd_distance(edge.endpoints.start, edge.endpoints.end) < 1e-9)
    }
}

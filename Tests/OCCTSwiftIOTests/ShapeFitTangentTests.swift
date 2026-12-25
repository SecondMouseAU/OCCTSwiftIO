import Foundation
import OCCTSwift
import SwiftDXF
import Testing
import simd

@testable import OCCTSwiftIO

/// An open spline of fit points alone that stores an end tangent is the cubic that tangent gives
/// (#137), as AutoCAD writes it in control points, and every other fit-point spline is the edge
/// it was.
@Suite("End tangents of a fit-point spline")
struct ShapeFitTangentTests {

    private typealias V = SIMD2<Double>

    // MARK: Building drawings

    /// A SPLINE of fit points, with the tangents given. `flags` is group 70.
    private static func spline(
        flags: Int = 8, fit: [V], start: SIMD3<Double>? = nil, end: SIMD3<Double>? = nil
    ) -> [String] {
        var groups = [
            "0", "SPLINE", "8", "0", "70", "\(flags)", "71", "3", "72", "0", "73", "0",
            "74", "\(fit.count)",
        ]
        if let start { groups += ["12", "\(start.x)", "22", "\(start.y)", "32", "\(start.z)"] }
        if let end { groups += ["13", "\(end.x)", "23", "\(end.y)", "33", "\(end.z)"] }
        for p in fit { groups += ["11", "\(p.x)", "21", "\(p.y)", "31", "0"] }
        return groups
    }

    private static func line(_ a: V, _ b: V) -> [String] {
        ["0", "LINE", "8", "0", "10", "\(a.x)", "20", "\(a.y)", "11", "\(b.x)", "21", "\(b.y)"]
    }

    private static func drawing(
        _ entities: [String], blocks: [String] = [], units: Int = 4
    ) throws -> DXF.Drawing {
        var groups = [
            "0", "SECTION", "2", "HEADER", "9", "$INSUNITS", "70", "\(units)", "0", "ENDSEC",
        ]
        if !blocks.isEmpty {
            groups += ["0", "SECTION", "2", "BLOCKS"] + blocks + ["0", "ENDSEC"]
        }
        groups += ["0", "SECTION", "2", "ENTITIES"] + entities + ["0", "ENDSEC", "0", "EOF"]
        return try DXF.read(
            text: groups.joined(separator: "\n") + "\n", options: DXFLoader.shapeReadOptions)
    }

    private static func edges(of result: ShapeLoadResult) -> [Edge] {
        guard let shape = result.shapes.first else { return [] }
        return shape.subShapes(ofType: .edge).compactMap { Edge($0) }
    }

    /// The one edge of a drawing of one spline, its curve and its range, and the warnings.
    private struct Built {
        var edge: Edge
        var curve: Curve3D
        var first: Double
        var last: Double
        var warnings: [DrawingWarning]

        var unusedTangents: Int {
            warnings.filter { $0.kind == .tangentsNotUsed }.reduce(0) { $0 + $1.count }
        }

        func point(_ u: Double) -> V {
            let p = curve.point(at: u)
            return V(p.x, p.y)
        }

        func derivative(_ u: Double) -> V {
            let d = curve.d1(at: u).tangent
            return V(d.x, d.y)
        }

        func second(_ u: Double) -> V {
            let d = curve.d2(at: u).d2
            return V(d.x, d.y)
        }

        /// The point a share `s` of the way along the range.
        func point(share s: Double) -> V { point(first + (last - first) * s) }
    }

    private static func built(_ drawing: DXF.Drawing) throws -> Built {
        let result = DXFLoader.shapes(of: drawing)
        let all = edges(of: result)
        #expect(all.count == 1)
        let edge = try #require(all.first)
        let curve = try #require(edge.curve3D)
        let range = try #require(edge.parameterBounds)
        return Built(
            edge: edge, curve: curve, first: range.first, last: range.last,
            warnings: result.warnings)
    }

    private static func built(
        flags: Int = 8, fit: [V], start: SIMD3<Double>? = nil, end: SIMD3<Double>? = nil
    ) throws -> Built {
        try built(drawing(spline(flags: flags, fit: fit, start: start, end: end)))
    }

    /// The largest distance between two built curves at the same share of their ranges.
    private static func worstGap(_ a: Built, _ b: Built, count: Int = 200) -> Double {
        (0...count).map {
            simd_distance(
                a.point(share: Double($0) / Double(count)),
                b.point(share: Double($0) / Double(count)))
        }.max() ?? .infinity
    }

    /// The edge OCCT's interpolation gives for fit points, which is what a spline with no
    /// tangent was before #137 and still is.
    private static func plain(_ fit: [V], closed: Bool = false) throws -> Curve3D {
        try #require(
            Curve3D.interpolate(
                points: fit.map { SIMD3($0.x, $0.y, 0) }, closed: closed, tolerance: 1e-6))
    }

    private static func worstGap(_ a: Built, _ curve: Curve3D, count: Int = 200) -> Double {
        let d = curve.domain
        return (0...count).map { i -> Double in
            let s = Double(i) / Double(count)
            let p = curve.point(at: d.lowerBound + (d.upperBound - d.lowerBound) * s)
            return simd_distance(a.point(share: s), V(p.x, p.y))
        }.max() ?? .infinity
    }

    private static let wave: [V] = [V(0, 0), V(30, 20), V(60, -10), V(90, 15), V(120, 0)]

    /// The summed chords up to each fit point.
    private static func chords(_ fit: [V]) -> [Double] {
        var out = [0.0]
        for (a, b) in zip(fit, fit.dropFirst()) {
            out.append((out.last ?? 0) + simd_distance(a, b))
        }
        return out
    }

    // MARK: Chord-length knots

    @Test("with both tangents the curve passes every fit point and leaves and arrives along them")
    func bothTangents() throws {
        let start = simd_normalize(V(1, 2))
        let end = simd_normalize(V(1, -3))
        for flags in [8, 8 | 32, 8 | 32 | 1024] {
            let b = try Self.built(
                flags: flags, fit: Self.wave, start: SIMD3(start.x, start.y, 0),
                end: SIMD3(end.x, end.y, 0))
            #expect(b.edge.curveType == .bsplineCurve)
            #expect(b.unusedTangents == 0)
            // One knot at each fit point's summed chord, as AutoCAD writes a chord spline.
            let knots = Self.chords(Self.wave)
            #expect(abs(b.first) < 1e-12 && abs(b.last - (knots.last ?? 0)) < 1e-9)
            for (point, knot) in zip(Self.wave, knots) {
                #expect(simd_distance(b.point(knot), point) < 1e-9)
            }
            // The derivative over those knots is the tangent, of length 1.
            #expect(simd_distance(b.derivative(b.first), start) < 1e-9)
            #expect(simd_distance(b.derivative(b.last), end) < 1e-9)
            // It is not the curve it was without them.
            #expect(Self.worstGap(b, try Self.plain(Self.wave)) > 1)
        }
    }

    @Test("with one tangent the other end has no second derivative")
    func oneTangent() throws {
        let tangent = simd_normalize(V(1, 2))
        let atStart = try Self.built(fit: Self.wave, start: SIMD3(tangent.x, tangent.y, 0))
        #expect(atStart.unusedTangents == 0)
        #expect(simd_distance(atStart.derivative(atStart.first), tangent) < 1e-9)
        #expect(simd_length(atStart.second(atStart.last)) < 1e-12)
        #expect(simd_length(atStart.second(atStart.first)) > 1e-4)

        let atEnd = try Self.built(fit: Self.wave, end: SIMD3(tangent.x, tangent.y, 0))
        #expect(simd_distance(atEnd.derivative(atEnd.last), tangent) < 1e-9)
        #expect(simd_length(atEnd.second(atEnd.first)) < 1e-12)
        for (point, knot) in zip(Self.wave, Self.chords(Self.wave)) {
            #expect(simd_distance(atEnd.point(knot), point) < 1e-9)
        }
    }

    @Test("a tangent's length does not count over chord-length knots")
    func lengthDoesNotCountOverChords() throws {
        let unit = try Self.built(
            fit: Self.wave, start: SIMD3(0.6, 0.8, 0), end: SIMD3(0.8, -0.6, 0))
        for factor in [35.0, 1e-9, 1e200, 1e-200] {
            let scaled = try Self.built(
                fit: Self.wave, start: SIMD3(0.6, 0.8, 0) * factor,
                end: SIMD3(0.8, -0.6, 0) * factor)
            #expect(scaled.unusedTangents == 0)
            #expect(Self.worstGap(unit, scaled) < 1e-9, "a tangent \(factor) long")
        }
    }

    @Test("two fit points with tangents are a cubic and not a line")
    func twoPointsOverChords() throws {
        let (a, b) = (V(10, 5), V(40, 45))
        let start = V(0, 1)
        let end = V(1, 0)
        let built = try Self.built(
            fit: [a, b], start: SIMD3(start.x, start.y, 0), end: SIMD3(end.x, end.y, 0))
        #expect(built.edge.curveType == .bsplineCurve)
        // The Bezier curve of the two points and the two derivatives, over the chord.
        let chord = simd_distance(a, b)
        let poles = [a, a + start * chord / 3, b - end * chord / 3, b]
        for i in 0...50 {
            let t = Double(i) / 50
            let u = 1 - t
            let weights = [u * u * u, 3 * u * u * t, 3 * u * t * t, t * t * t]
            let expected = zip(weights, poles).reduce(V.zero) { $0 + $1.1 * $1.0 }
            #expect(simd_distance(built.point(share: t), expected) < 1e-9)
        }
    }

    // MARK: Uniform knots

    @Test("over uniform knots a tangent is the derivative with its length")
    func twoPointsOverUniformKnots() throws {
        let (a, b) = (V(10, 5), V(40, 45))
        let start = V(0, 90)
        let end = V(20, 0)
        let built = try Self.built(
            flags: 8 | 128 | 1024, fit: [a, b], start: SIMD3(start.x, start.y, 0),
            end: SIMD3(end.x, end.y, 0))
        #expect(built.unusedTangents == 0)
        #expect(abs(built.first) < 1e-12 && abs(built.last - 1) < 1e-12)
        #expect(simd_distance(built.derivative(0), start) < 1e-9)
        #expect(simd_distance(built.derivative(1), end) < 1e-9)
        let poles = [a, a + start / 3, b - end / 3, b]
        for i in 0...50 {
            let t = Double(i) / 50
            let u = 1 - t
            let weights = [u * u * u, 3 * u * u * t, 3 * u * t * t, t * t * t]
            let expected = zip(weights, poles).reduce(V.zero) { $0 + $1.1 * $1.0 }
            #expect(simd_distance(built.point(t), expected) < 1e-9)
        }
        // Twice as long a tangent is another curve.
        let longer = try Self.built(
            flags: 8 | 128 | 1024, fit: [a, b], start: SIMD3(0, 180, 0), end: SIMD3(40, 0, 0))
        #expect(Self.worstGap(built, longer) > 1)
    }

    @Test("the fixture's spline is AutoCAD's curve of it")
    func fixtureIsAutoCADsCurve() throws {
        let url = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
            .appendingPathComponent("Fixtures/DXF/acadsharp/fit-spline-434.dxf")
        let drawing = try DXF.read(contentsOf: url, options: DXFLoader.shapeReadOptions)
        let result = DXFLoader.shapes(of: drawing)
        #expect(result.warnings.isEmpty, "\(result.warnings)")
        let sources = try #require(result.edgeSources)
        let edges = Self.edges(of: result)
        #expect(edges.count == 2 && sources.count == 2)
        guard edges.count == 2, sources.count == 2 else { return }
        var byLayer: [String: Edge] = [:]
        for (edge, source) in zip(edges, sources) { byLayer[source.layer] = edge }
        let fit = try #require(byLayer["FIT"]?.curve3D)
        let autocad = try #require(byLayer["AUTOCAD"]?.curve3D)
        #expect(fit.domain == 0...1 && autocad.domain == 0...1)
        // Both are cubics over 0...1, so they are compared parameter for parameter. AutoCAD
        // writes 16 digits, of coordinates near 260: the bound is a thousand times that step.
        var worst = 0.0
        for i in 0...1000 {
            let u = Double(i) / 1000
            worst = max(worst, simd_distance(fit.point(at: u), autocad.point(at: u)))
        }
        #expect(worst < 1e-10, "\(worst) from AutoCAD's curve")
        // The line this spline was before is 2.23 from it.
        let (a, b) = (fit.startPoint, fit.endPoint)
        var fromLine = 0.0
        for i in 0...1000 {
            let p = autocad.point(at: Double(i) / 1000)
            let along = simd_dot(p - a, simd_normalize(b - a))
            fromLine = max(fromLine, simd_distance(p, a + simd_normalize(b - a) * along))
        }
        #expect(fromLine > 2.2 && fromLine < 2.3)
    }

    // MARK: Unchanged splines

    @Test("a spline with no tangent is the edge it was")
    func noTangent() throws {
        for flags in [8, 8 | 32 | 1024, 8 | 128 | 1024, 8 | 64 | 1024] {
            let b = try Self.built(flags: flags, fit: Self.wave)
            #expect(b.unusedTangents == 0)
            #expect(Self.worstGap(b, try Self.plain(Self.wave)) == 0)
        }
        // All zeros is no tangent, and SwiftDXF reads it as none.
        let zeros = try Self.built(fit: Self.wave, start: SIMD3(0, 0, 0), end: SIMD3(0, 0, 0))
        #expect(zeros.unusedTangents == 0)
        #expect(Self.worstGap(zeros, try Self.plain(Self.wave)) == 0)
        let line = try Self.built(fit: [V(0, 0), V(30, 40)])
        #expect(line.edge.isLine)
    }

    @Test("a tangent along z alone is no tangent")
    func tangentAlongZ() throws {
        let b = try Self.built(fit: Self.wave, start: SIMD3(0, 0, 1), end: SIMD3(0, 0, -5))
        #expect(b.unusedTangents == 0)
        #expect(Self.worstGap(b, try Self.plain(Self.wave)) == 0)
        // Beside a tangent in the plane it is an end with none, and the other's z is dropped.
        let one = try Self.built(fit: Self.wave, start: SIMD3(0, 0, 1), end: SIMD3(3, -4, 7))
        let same = try Self.built(fit: Self.wave, end: SIMD3(0.6, -0.8, 0))
        #expect(Self.worstGap(one, same) < 1e-9)
    }

    @Test("a closed spline is the closed curve it was, whatever tangents it stores")
    func closedSpline() throws {
        let fit: [V] = [V(40, 0), V(0, 30), V(-40, 0), V(0, -30)]
        let b = try Self.built(
            flags: 9, fit: fit, start: SIMD3(1, 0, 0), end: SIMD3(0, 1, 0))
        #expect(b.unusedTangents == 0)
        #expect(Self.worstGap(b, try Self.plain(fit, closed: true)) == 0)
    }

    @Test("two points with tangents along the line between them are still a line")
    func straightSpline() throws {
        for flags in [8, 8 | 128 | 1024] {
            let both = try Self.built(
                flags: flags, fit: [V(0, 0), V(30, 30)], start: SIMD3(5, 5, 0),
                end: SIMD3(1e-3, 1e-3, 0))
            #expect(both.edge.isLine && both.unusedTangents == 0)
            let one = try Self.built(flags: flags, fit: [V(0, 0), V(30, 30)], end: SIMD3(2, 2, 0))
            #expect(one.edge.isLine && one.unusedTangents == 0)
        }
        // Over uniform knots a tangent more than three lines long takes the curve past the end
        // of the line, so it is the cubic: here it reaches beyond x = 30.
        let past = try Self.built(
            flags: 8 | 128, fit: [V(0, 0), V(30, 30)], start: SIMD3(400, 400, 0),
            end: SIMD3(10, 10, 0))
        #expect(past.edge.curveType == .bsplineCurve && past.unusedTangents == 0)
        #expect((0...50).contains { past.point(share: Double($0) / 50).x > 31 })
        // Knots that are not built are counted, along the line or not.
        let unbuilt = try Self.built(
            flags: 8 | 64, fit: [V(0, 0), V(30, 30)], start: SIMD3(1, 1, 0))
        #expect(unbuilt.edge.isLine && unbuilt.unusedTangents == 1)
        // Against the line, or across it, the spline is not that line.
        let back = try Self.built(fit: [V(0, 0), V(30, 30)], start: SIMD3(-1, -1, 0))
        #expect(back.edge.curveType == .bsplineCurve)
        let across = try Self.built(fit: [V(0, 0), V(30, 30)], end: SIMD3(1, -1, 0))
        #expect(across.edge.curveType == .bsplineCurve)
        // More points in a line with tangents along it are a B-spline that stays on the line.
        let fit: [V] = [V(0, 0), V(10, 10), V(30, 30)]
        let along = try Self.built(fit: fit, start: SIMD3(2, 2, 0), end: SIMD3(1, 1, 0))
        #expect(along.unusedTangents == 0)
        for i in 0...50 {
            let p = along.point(share: Double(i) / 50)
            #expect(abs(p.x - p.y) < 1e-9 && p.x > -1e-9 && p.x < 30 + 1e-9)
        }
    }

    @Test("a spline far from the origin is solved as one near it")
    func farFromOrigin() throws {
        let near = try Self.built(
            fit: Self.wave, start: SIMD3(0.6, 0.8, 0), end: SIMD3(0.8, -0.6, 0))
        let offset = V(3e9, -2e9)
        let far = try Self.built(
            fit: Self.wave.map { $0 + offset }, start: SIMD3(0.6, 0.8, 0),
            end: SIMD3(0.8, -0.6, 0))
        #expect(far.unusedTangents == 0)
        let gap = (0...200).map { i -> Double in
            let s = Double(i) / 200
            return simd_distance(far.point(share: s) - offset, near.point(share: s))
        }.max()
        #expect((gap ?? .infinity) < 1e-5)
    }

    // MARK: Points that are dropped

    @Test("a tangent belongs to the first and last points kept")
    func repeatedPoints() throws {
        let start = SIMD3(0.6, 0.8, 0.0)
        let end = SIMD3(0.8, -0.6, 0.0)
        let clean = try Self.built(fit: Self.wave, start: start, end: end)
        var repeated = Self.wave
        repeated.insert(repeated[0], at: 0)
        repeated.insert(repeated[3] + V(1e-7, 0), at: 4)
        repeated.append(repeated[repeated.count - 1] + V(0, 1e-7))
        let b = try Self.built(fit: repeated, start: start, end: end)
        #expect(b.unusedTangents == 0)
        #expect(Self.worstGap(clean, b) < 1e-9)
    }

    // MARK: Tangents that are not used

    @Test("knots that are not built leave the edge as it was, and it is counted")
    func knotsNotBuilt() throws {
        let start = SIMD3(0.6, 0.8, 0.0)
        // Square-root knots, custom knots, two kinds at once, and uniform knots of more than
        // two points: none is measured against AutoCAD.
        for flags in [8 | 64 | 1024, 8 | 256 | 1024, 8 | 32 | 128, 8 | 128 | 1024] {
            let result = DXFLoader.shapes(
                of: try Self.drawing(Self.spline(flags: flags, fit: Self.wave, start: start)))
            let b = try Self.built(flags: flags, fit: Self.wave, start: start)
            #expect(Self.worstGap(b, try Self.plain(Self.wave)) == 0, "flags \(flags)")
            let told = result.warnings.filter { $0.kind == .tangentsNotUsed }
            #expect(told.count == 1)
            #expect(told.first?.type == "SPLINE" && told.first?.layer == "0")
            #expect(told.first?.count == 1)
            #expect(told.first?.message.contains("fit points alone") == true)
            #expect(!result.warnings.contains { $0.kind == .fitted || $0.kind == .notBuilt })
        }
    }

    @Test("a tangent the curve cannot be solved with leaves the line, and it is counted")
    func unsolvedTangent() throws {
        // Over uniform knots the length counts, and this one has no finite control point.
        let b = try Self.built(
            flags: 8 | 128, fit: [V(0, 0), V(30, 40)], start: SIMD3(1e308, 1e308, 0),
            end: SIMD3(-1e308, 1e308, 0))
        #expect(b.edge.isLine)
        #expect(b.unusedTangents == 1)
    }

    @Test("nothing is counted for a tangent that was used, and DrawingLoader says nothing of it")
    func usedTangentIsNotCounted() throws {
        let drawing = try Self.drawing(
            Self.spline(fit: Self.wave, start: SIMD3(0.6, 0.8, 0)))
        #expect(DXFLoader.shapes(of: drawing).warnings.isEmpty)
        let unused = try Self.drawing(
            Self.spline(flags: 8 | 64, fit: Self.wave, start: SIMD3(0.6, 0.8, 0)))
        #expect(DrawingLoader.warnings(for: unused, expandedBlocks: true).isEmpty)
    }

    // MARK: Block references

    /// The same spline in a block, inserted at (100, 50), turned 30 degrees, twice the size and
    /// mirrored in x, is the image of the spline's edge.
    private static func checkBlock(flags: Int, fit: [V], start: SIMD3<Double>, end: SIMD3<Double>)
        throws
    {
        let entity = spline(flags: flags, fit: fit, start: start, end: end)
        let loose = try built(drawing(entity))
        let block =
            ["0", "BLOCK", "2", "CURVE", "10", "0", "20", "0"] + entity + ["0", "ENDBLK"]
        let insert = [
            "0", "INSERT", "8", "0", "2", "CURVE", "10", "100", "20", "50", "41", "-2", "42", "2",
            "50", "30",
        ]
        let placed = try built(drawing(insert, blocks: block))
        #expect(placed.unusedTangents == 0 && loose.unusedTangents == 0)
        #expect(placed.edge.curveType == .bsplineCurve)
        let turn = 30 * Double.pi / 180
        func image(_ p: V) -> V {
            let s = V(-2 * p.x, 2 * p.y)
            return V(
                100 + s.x * cos(turn) - s.y * sin(turn), 50 + s.x * sin(turn) + s.y * cos(turn))
        }
        var worst = 0.0
        for i in 0...200 {
            let s = Double(i) / 200
            worst = max(worst, simd_distance(placed.point(share: s), image(loose.point(share: s))))
        }
        #expect(worst < 1e-9, "flags \(flags): \(worst) from the image of the spline")
        // And it is not the image of the spline without its tangents.
        let bare = try built(drawing(spline(flags: flags, fit: fit)))
        if bare.edge.curveType == .bsplineCurve || bare.edge.isLine {
            let gap =
                (0...200).map { i -> Double in
                    let s = Double(i) / 200
                    return simd_distance(placed.point(share: s), image(bare.point(share: s)))
                }.max() ?? 0
            #expect(gap > 1)
        }
    }

    @Test("a tangent spline in a turned, scaled and mirrored block reference is its image")
    func blockReference() throws {
        try Self.checkBlock(
            flags: 8 | 32 | 1024, fit: Self.wave, start: SIMD3(0.6, 0.8, 0),
            end: SIMD3(0.8, -0.6, 0))
        try Self.checkBlock(
            flags: 8 | 128 | 1024, fit: [V(10, 5), V(40, 45)], start: SIMD3(0, 90, 0),
            end: SIMD3(20, 0, 0))
    }

    // MARK: Contour faces

    /// A face of a tangent spline from (0, 0) to (3, 0) and three lines below it, drawn in inches, has
    /// the spline's curve 25.4 times the size, point for point.
    private static func checkFaceInInches(flags: Int, fit: [V], length: Double) throws {
        let start = SIMD3(0.0, length, 0.0)
        let end = SIMD3(0.0, -length, 0.0)
        let entities =
            spline(flags: flags, fit: fit, start: start, end: end)
            + line(V(3, 0), V(3, -1)) + line(V(3, -1), V(0, -1)) + line(V(0, -1), V(0, 0))
        let result = DXFLoader.contourFaces(of: try drawing(entities, units: 1))
        #expect(result.unitScale == 25.4)
        #expect(result.faces.count == 1 && result.fittedCurves.isEmpty)
        let face = try #require(result.faces.first)
        let curves = face.outerWire.edges().filter { $0.curveType == .bsplineCurve }
        #expect(curves.count == 1, "flags \(flags)")
        let curve = try #require(curves.first?.curve3D)
        let drawn = try built(flags: flags, fit: fit, start: start, end: end)
        let d = curve.domain
        var worst = 0.0
        for i in 0...200 {
            let s = Double(i) / 200
            let p = curve.point(at: d.lowerBound + (d.upperBound - d.lowerBound) * s)
            worst = max(worst, simd_distance(V(p.x, p.y), drawn.point(share: s) * 25.4))
        }
        #expect(worst < 1e-9, "flags \(flags): \(worst) mm from the drawn curve")
        // It leaves straight up, as the tangent says.
        let leaving = curve.d1(at: d.lowerBound).tangent
        #expect(abs(leaving.x) < 1e-9 && leaving.y > 0)
    }

    @Test("a face bounded by a tangent spline has that curve, in millimetres")
    func contourFaceInInches() throws {
        // Chord-length knots: the tangent is a direction, and the chords are 25.4 times as long.
        let fit: [V] = [V(0, 0), V(1, 0.8), V(2, 0.5), V(3, 0)]
        try Self.checkFaceInInches(flags: 8 | 32 | 1024, fit: fit, length: 1)
        #expect(abs(try Self.plain(fit).d1(at: 0).tangent.x) > 0.1)
        // Uniform knots: the tangent is a derivative of the points, so it is 25.4 times as long.
        try Self.checkFaceInInches(flags: 8 | 128 | 1024, fit: [V(0, 0), V(3, 0)], length: 4)
    }

    // MARK: The solver

    @Test("the solver refuses parameters that do not rise, and one point")
    func solverRefusals() {
        let two = [V(0, 0), V(1, 1)]
        #expect(
            PlanarEdge.fitCurve(
                through: two, at: [0, 0], startDerivative: V(1, 0), endDerivative: nil) == nil)
        #expect(
            PlanarEdge.fitCurve(
                through: two, at: [0], startDerivative: V(1, 0), endDerivative: nil) == nil)
        #expect(
            PlanarEdge.fitCurve(
                through: [V(0, 0)], at: [0], startDerivative: V(1, 0), endDerivative: nil) == nil)
        #expect(
            PlanarEdge.fitCurve(
                through: two, at: [0, 1], startDerivative: V(.infinity, 0), endDerivative: nil)
                == nil)
    }
}

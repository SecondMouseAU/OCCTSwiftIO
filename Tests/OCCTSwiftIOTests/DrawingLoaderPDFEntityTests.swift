import Foundation
import Testing

@testable import OCCTSwiftIO

/// The entities `DrawingLoader` gives for the curves of a PDF, by kind, count and place (#134).
///
/// `SyntheticPairEdgeTests` holds the edges a PDF gives to those of its DXF, so a change that
/// still gave edges in the right places could pass it. This suite reads one hand-made page
/// (`PDFFixture`, no third party drawing) with a line, an ellipse of four Bezier curves and one
/// smooth path of three Bezier curves that is no conic, and asks for the entities themselves: one
/// `.ellipse`, ONE `.spline` for the three curves, the line as drawn, and the `FITTED` tag on the
/// two that were recovered and not on the line. It fails when the page is read with
/// `page.drawing()`, which recovers nothing: that gives seven splines, no ellipse and no tag.
@Suite("Drawing loader: PDF entity kinds")
struct DrawingLoaderPDFEntityTests {

    /// One point is this many millimetres.
    static let mm = 25.4 / 72

    /// How far a position of the file may be from where it is read, in millimetres: the page is
    /// written to the last digit of a `Double`, so only the arithmetic of the read is left.
    static let position = 0.001

    /// How far, as a fraction of a semi-axis, an ellipse of four Bezier curves lies from the
    /// ellipse: a quarter turn's curve is out by 0.027% at most, and the fit lies between.
    static let bezierEllipse = 3e-4

    // The ellipse, in points: its major axis is turned 30 degrees from the x axis.
    static let center = (250.0, 300.0)
    static let semiMajor = 120.0
    static let semiMinor = 60.0
    static let rotation = 30.0

    // The smooth path, in points. The first joint has the same handle either side; the second has
    // one direction and a handle twice as long after it, so the path is smooth there and not at
    // one speed. It bends both ways, which no circle or ellipse does.
    static let start = (450.0, 150.0)
    static let path: [PDFFixture.Curve] = [
        (first: (480, 240), second: (520, 300), end: (580, 300)),
        (first: (640, 300), second: (660, 200), end: (700, 180)),
        (first: (780, 140), second: (790, 300), end: (760, 400)),
    ]

    static let lineStart = (100.0, 100.0)
    static let lineEnd = (400.0, 100.0)

    static var page: String {
        [
            PDFFixture.line(lineStart, lineEnd),
            PDFFixture.ellipse(
                center: center, semiMajor: semiMajor, semiMinor: semiMinor, rotation: rotation),
            PDFFixture.curves(from: start, path),
        ].joined(separator: "\n")
    }

    static func millimetres(_ point: (Double, Double)) -> DXF.Point {
        DXF.Point(point.0 * mm, point.1 * mm)
    }

    static func distance(_ a: DXF.Point, _ b: DXF.Point) -> Double {
        hypot(a.x - b.x, a.y - b.y)
    }

    /// How far `point` is from the nearest place on the polyline `vertices`.
    static func distance(_ point: DXF.Point, toPolyline vertices: [DXF.Point]) -> Double {
        var nearest = vertices.first.map { distance(point, $0) } ?? .infinity
        for (a, b) in zip(vertices, vertices.dropFirst()) {
            let (dx, dy) = (b.x - a.x, b.y - a.y)
            let length = dx * dx + dy * dy
            let along =
                length > 0
                ? min(max(((point.x - a.x) * dx + (point.y - a.y) * dy) / length, 0), 1) : 0
            nearest = min(nearest, distance(point, DXF.Point(a.x + along * dx, a.y + along * dy)))
        }
        return nearest
    }

    /// The curves of ``path`` as drawn, in millimetres: `steps` equal steps of each curve's
    /// parameter, joined into one polyline.
    static func drawnPath(steps: Int) -> [DXF.Point] {
        var from = start
        var out = [millimetres(start)]
        for curve in path {
            for step in 1...steps {
                let t = Double(step) / Double(steps)
                let s = 1 - t
                let weights = [s * s * s, 3 * s * s * t, 3 * s * t * t, t * t * t]
                let points = [from, curve.first, curve.second, curve.end]
                let x = zip(weights, points).reduce(0) { $0 + $1.0 * $1.1.0 }
                let y = zip(weights, points).reduce(0) { $0 + $1.0 * $1.1.1 }
                out.append(millimetres((x, y)))
            }
            from = curve.end
        }
        return out
    }

    @Test("a line, an ellipse of curves and a smooth path of curves are three entities")
    func kindsAndCounts() throws {
        let result = try DrawingLoaderPDFTests.read(PDFFixture(pages: [Self.page]))
        // Seven Bezier curves on the page: four are the ellipse and three the one spline.
        #expect(
            DrawingLoaderPDFTests.counts(result.drawing) == ["LINE": 1, "ELLIPSE": 1, "SPLINE": 1])
        #expect(result.drawing.entities.map(\.typeName) == ["LINE", "ELLIPSE", "SPLINE"])
        #expect(result.warnings.map(\.kind) == [.scaleNotStated])
    }

    @Test("the ellipse and the spline are tagged FITTED in their identities, and the line is not")
    func fittedTag() throws {
        let drawing = try DrawingLoaderPDFTests.read(PDFFixture(pages: [Self.page])).drawing
        try #require(drawing.identities.count == drawing.entities.count)
        var tagged: [String: [Bool]] = [:]
        for (entity, identity) in zip(drawing.entities, drawing.identities) {
            tagged[entity.typeName, default: []].append(identity.locator.hasSuffix(":FITTED"))
            #expect(identity.id.hasPrefix("p1:op"))
        }
        #expect(tagged == ["LINE": [false], "ELLIPSE": [true], "SPLINE": [true]])
        #expect(Set(drawing.identities.map(\.id)).count == drawing.identities.count)
    }

    @Test("the line has the two ends it was drawn with")
    func line() throws {
        let drawing = try DrawingLoaderPDFTests.read(PDFFixture(pages: [Self.page])).drawing
        let lines = drawing.entities.compactMap { entity -> (DXF.Point, DXF.Point)? in
            if case .line(let a, let b, _, _) = entity { return (a, b) }
            return nil
        }
        try #require(lines.count == 1)
        #expect(Self.distance(lines[0].0, Self.millimetres(Self.lineStart)) < Self.position)
        #expect(Self.distance(lines[0].1, Self.millimetres(Self.lineEnd)) < Self.position)
    }

    @Test("the ellipse has the centre, the axes and the whole turn of the one drawn")
    func ellipse() throws {
        let drawing = try DrawingLoaderPDFTests.read(PDFFixture(pages: [Self.page])).drawing
        typealias Read = (center: DXF.Point, major: DXF.Point, ratio: Double, sweep: Double)
        let ellipses = drawing.entities.compactMap { entity -> Read? in
            if case .ellipse(let center, let major, let ratio, let start, let end, _, _) = entity {
                return (center, major, ratio, end - start)
            }
            return nil
        }
        try #require(ellipses.count == 1)
        let (center, major, ratio, sweep) = ellipses[0]
        #expect(Self.distance(center, Self.millimetres(Self.center)) < Self.position)
        let semiMajor = hypot(major.x, major.y)
        #expect(abs(semiMajor - Self.semiMajor * Self.mm) < Self.bezierEllipse * semiMajor)
        let semiMinor = semiMajor * ratio
        #expect(
            abs(semiMinor - Self.semiMinor * Self.mm)
                < Self.bezierEllipse * Self.semiMinor * Self.mm)
        // The major axis is a line through the centre, so its direction is read to a half turn.
        var turned = atan2(major.y, major.x) * 180 / .pi - Self.rotation
        turned -= 180 * (turned / 180).rounded()
        #expect(abs(turned) < 0.01)
        // A whole ellipse, not an elliptical arc.
        #expect(abs(abs(sweep) - 2 * .pi) < 1e-6)
    }

    @Test("the spline is the three curves as drawn, end to end")
    func spline() throws {
        let drawing = try DrawingLoaderPDFTests.read(PDFFixture(pages: [Self.page])).drawing
        let splines = DrawingLoaderPDFTests.splines(drawing)
        try #require(splines.count == 1)
        let spline = splines[0]
        #expect(spline.degree == 3)
        #expect(!spline.isClosed)
        let first = try #require(spline.controlPoints.first)
        let last = try #require(spline.controlPoints.last)
        let end = try #require(Self.path.last).end
        #expect(Self.distance(first, Self.millimetres(Self.start)) < Self.position)
        #expect(Self.distance(last, Self.millimetres(end)) < Self.position)
        let domain = try #require(spline.parameterDomain)
        let from = try #require(spline.point(at: domain.lowerBound))
        let to = try #require(spline.point(at: domain.upperBound))
        #expect(Self.distance(from, Self.millimetres(Self.start)) < Self.position)
        #expect(Self.distance(to, Self.millimetres(end)) < Self.position)

        // Each way: every place on the curves as drawn is on the spline, so it holds all three and
        // passes through both joints, and every place on the spline is on the curves, so it holds
        // nothing else. The polylines compared with are within a tenth of the tolerance.
        let read = spline.flattened(tolerance: Self.position / 10)
        let drawn = Self.drawnPath(steps: 1000)
        try #require(read.count > 2)
        let missing = Self.drawnPath(steps: 16).map { Self.distance($0, toPolyline: read) }.max()
        let width = domain.upperBound - domain.lowerBound
        let added = (0...240).compactMap { step -> Double? in
            spline.point(at: domain.lowerBound + width * Double(step) / 240).map {
                Self.distance($0, toPolyline: drawn)
            }
        }
        try #require(added.count == 241)
        #expect((missing ?? .infinity) < Self.position)
        #expect((added.max() ?? .infinity) < Self.position)
    }
}

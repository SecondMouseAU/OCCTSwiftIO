import Foundation
import OCCTSwift
import Testing

@testable import OCCTSwiftIO

/// A whole dashed ellipse that a PDF draws dash by dash, read through `DrawingLoader`.
///
/// The dashes are short solid strokes with no dash pattern, and the option is
/// `Options.recoversPDFDashedLines`, on by default, which governs lines, circles, arcs and
/// ellipses alike. OCCTSwiftPDF reports a dashed ellipse from 0.9.0
/// (`PDF.DashRecovery.ellipses`, on by default there and not set here), and from 0.11.0 a run
/// of dashes it refuses as a circular arc because an ellipse fits better, with no shape
/// (`DrawingResult.recoveredDashedStrokes`).
///
/// Each page is `PDFFixture`'s and carries no third party drawing. The ellipse has semi-axes of
/// 60 and 30 points about (600, 300), with its major axis turned 20 degrees: a dashed circle
/// squashed to half its height. A dash is an open polyline of five chords over 20 degrees of the
/// ellipse's parameter, a path of its own, and a gap is 10 degrees. Round the circle of the major
/// axis that is 7.389 mm and 3.694 mm, which OCCTSwiftPDF names to two significant figures, so
/// the line type is `PDF_7400_3700`. A solid line and a line stroked with a real dash pattern
/// are on the page too, to show that neither is touched.
@Suite("Drawing loader: PDF dashed ellipses drawn as strokes")
struct DrawingLoaderPDFDashedEllipseTests {
    typealias Lines = DrawingLoaderPDFDashedLineTests
    typealias Arcs = DrawingLoaderPDFDashedArcTests

    /// One point is this many millimetres.
    static let mm = Lines.mm

    // The ellipse, in points and degrees, and a dash and the gap after it, in degrees of its
    // parameter.
    static let center = (x: 600.0, y: 300.0)
    static let semiMajor = 60.0
    static let semiMinor = 30.0
    static let turn = 20.0
    static let dash = 20.0
    static let gap = 10.0
    /// The name of that pattern, measured round the circle of the major axis: 7.4 mm and 3.7 mm.
    static let recoveredName = "PDF_7400_3700"

    /// The point of the ellipse at `degrees` of its parameter, in points.
    static func point(_ degrees: Double) -> (x: Double, y: Double) {
        let (t, angle) = (degrees * .pi / 180, turn * .pi / 180)
        let (u, v) = (semiMajor * cos(t), semiMinor * sin(t))
        return (
            center.x + u * cos(angle) - v * sin(angle), center.y + u * sin(angle) + v * cos(angle)
        )
    }

    /// `count` dashes round the ellipse, counter-clockwise from the end of its major axis, each
    /// an open polyline with a vertex every 4 degrees of the parameter and a path of its own.
    static func strokes(_ count: Int) -> String {
        let chords = 5
        return (0..<count).map { index -> String in
            let first = Double(index) * (dash + gap)
            let points = (0...chords).map { vertex -> String in
                let at = point(first + dash * Double(vertex) / Double(chords))
                let (x, y) = (PDFFixture.number(at.x), PDFFixture.number(at.y))
                return "\(x) \(y) \(vertex == 0 ? "m" : "l")"
            }
            return points.joined(separator: " ") + " S"
        }.joined(separator: "\n")
    }

    /// Six dashes along the flat side of an ellipse of 60 by 40 points about the same centre.
    ///
    /// They run from 60 to about 120 degrees of its parameter: each is four chords over 8
    /// points of the curve, with 2.58 points skipped after it. One circle passes within 0.016 mm of them
    /// all, and an ellipse fits them far better. It is the page OCCTSwiftPDF's own tests use.
    static func flatSide() -> String {
        let (major, minor, chords) = (60.0, 40.0, 4)
        /// The parameter, in radians, `length` further along the ellipse than `from`.
        func parameter(_ length: Double, past from: Double) -> Double {
            let step = 0.0005
            var (t, left) = (from, length)
            while left > 0 {
                let middle = t + step / 2
                let speed = hypot(major * sin(middle), minor * cos(middle))
                if speed * step >= left { return t + left / speed }
                left -= speed * step
                t += step
            }
            return t
        }
        var at = 60 * Double.pi / 180
        var out: [String] = []
        for _ in 0..<6 {
            let end = parameter(8, past: at)
            let points = (0...chords).map { vertex -> String in
                let t = at + (end - at) * Double(vertex) / Double(chords)
                let x = PDFFixture.number(center.x + major * cos(t))
                let y = PDFFixture.number(center.y + minor * sin(t))
                return "\(x) \(y) \(vertex == 0 ? "m" : "l")"
            }
            out.append(points.joined(separator: " ") + " S")
            at = parameter(2.58, past: end)
        }
        return out.joined(separator: "\n")
    }

    /// Whether `entity` is a stroke of the ellipse: a polyline whose vertices are all on it.
    static func isOnEllipse(_ entity: DXF.Entity) -> Bool {
        guard case .polyline(let vertices, _, _, _) = entity, !vertices.isEmpty else {
            return false
        }
        let angle = turn * .pi / 180
        return vertices.allSatisfy { vertex in
            let (dx, dy) = (vertex.point.x / mm - center.x, vertex.point.y / mm - center.y)
            let u = (dx * cos(angle) + dy * sin(angle)) / semiMajor
            let v = (dy * cos(angle) - dx * sin(angle)) / semiMinor
            return abs(hypot(u, v) - 1) < 1e-4
        }
    }

    /// The line type of each stroke of the ellipse in `drawing`, in order.
    static func lineTypes(of drawing: DXF.Drawing) -> [String?] {
        drawing.entities.indices.filter { isOnEllipse(drawing.entities[$0]) }.map {
            drawing.lineTypeName(ofEntityAt: $0)
        }
    }

    @Test("an ellipse of short solid strokes has one dashed line type on every stroke")
    func marked() throws {
        // Twelve dashes of 20 degrees and twelve gaps of 10: the whole ellipse.
        let fixture = Lines.page(Self.strokes(12))
        let result = try DrawingLoaderPDFTests.read(fixture)
        let drawing = result.drawing
        // Every stroke is still an entity of its own, and no ELLIPSE is put in their place.
        #expect(DrawingLoaderPDFTests.counts(drawing) == ["LINE": 2, "POLYLINE": 12])
        try #require(drawing.entityLineTypes.count == drawing.entities.count)
        #expect(Self.lineTypes(of: drawing) == Array(repeating: Self.recoveredName, count: 12))
        // The lines the file states are as they were.
        #expect(Lines.lineTypes(of: drawing, at: Lines.solidLine) == [PDF.continuousLineType])
        #expect(Lines.lineTypes(of: drawing, at: Lines.statedLine) == [Lines.statedName])

        // One record for the ellipse, with the pattern in millimetres as a DXF's LTYPE has it.
        #expect(
            drawing.lineTypes.map(\.name)
                == [PDF.continuousLineType, Lines.statedName, Self.recoveredName])
        let record = try #require(drawing.lineType(named: Self.recoveredName))
        try #require(record.pattern.count == 2)
        #expect(abs(record.pattern[0] - 7.4) < 1e-9)
        #expect(abs(record.pattern[1] + 3.7) < 1e-9)

        // Nothing but line types differs from a read that leaves the strokes alone.
        let plain = try DrawingLoaderPDFTests.read(fixture, options: Lines.off).drawing
        #expect(drawing.entities.map { "\($0)" } == plain.entities.map { "\($0)" })
        #expect(drawing.identities == plain.identities)
        #expect(drawing.identities.allSatisfy { !$0.locator.hasSuffix(":FITTED") })
    }

    @Test("the ellipse is listed once among the dashed ellipses, not among the arcs or the lines")
    func listed() throws {
        let result = try DrawingLoaderPDFTests.read(Lines.page(Self.strokes(12)))
        let drawing = result.drawing
        #expect(result.recoveredDashedLines.isEmpty)
        #expect(result.recoveredDashedArcs.isEmpty)
        try #require(result.recoveredDashedEllipses.count == 1)
        let ellipse = result.recoveredDashedEllipses[0]
        #expect(abs(ellipse.center.x - Self.center.x * Self.mm) < 1e-4)
        #expect(abs(ellipse.center.y - Self.center.y * Self.mm) < 1e-4)
        #expect(abs(ellipse.semiMajor - Self.semiMajor * Self.mm) < 1e-4)
        #expect(abs(ellipse.semiMinor - Self.semiMinor * Self.mm) < 1e-4)
        // The major axis is a line through the centre, so its direction is read to a half turn.
        var turned = atan2(ellipse.majorAxis.y, ellipse.majorAxis.x) * 180 / .pi - Self.turn
        turned -= 180 * (turned / 180).rounded()
        #expect(abs(turned) < 0.001)
        #expect(abs(hypot(ellipse.majorAxis.x, ellipse.majorAxis.y) - ellipse.semiMajor) < 1e-9)
        #expect(ellipse.lineType == Self.recoveredName)
        #expect(ellipse.spacing == .parameter)
        #expect(ellipse.entities.count == 12)
        #expect(ellipse.strokes.count == 12)
        #expect(ellipse.dashes.count == 12)
        // Round the circle of the major axis: 20 degrees of a radius of 60 points, and 10.
        let unit = Self.semiMajor * Self.mm * .pi / 180
        for length in ellipse.dashes { #expect(abs(length - Self.dash * unit) < 1e-3) }
        #expect(abs(ellipse.gap - Self.gap * unit) < 1e-3)
        // The range is the ellipse's strokes and no others, and each has the one line type the
        // entry names: the dashed line the file states is not in it.
        try #require(ellipse.entities.upperBound <= drawing.entities.count)
        for index in drawing.entities.indices {
            let isStroke = Self.isOnEllipse(drawing.entities[index])
            #expect(ellipse.entities.contains(index) == isStroke)
            if isStroke {
                #expect(drawing.lineTypeName(ofEntityAt: index) == ellipse.lineType)
                #expect(
                    drawing.identities[index]
                        == ellipse.strokes[index - ellipse.entities.lowerBound])
            }
        }
    }

    @Test("a dashed circle is still listed as a circle among the arcs, and is no ellipse")
    func circle() throws {
        let result = try DrawingLoaderPDFTests.read(Lines.page(Arcs.strokes(12)))
        #expect(result.recoveredDashedEllipses.isEmpty)
        #expect(result.recoveredDashedLines.isEmpty)
        try #require(result.recoveredDashedArcs.count == 1)
        let arc = result.recoveredDashedArcs[0]
        #expect(arc.shape == .circle)
        #expect(abs(arc.radius - Arcs.radius * Self.mm) < 1e-6)
        #expect(arc.entities.count == 12)
        #expect(
            Arcs.lineTypes(of: result.drawing) == Array(repeating: Arcs.recoveredName, count: 12))
    }

    @Test("a dashed line, a dashed circle and a dashed ellipse on one page are each in one list")
    func each() throws {
        let content = [Lines.strokes(8), Arcs.strokes(12), Self.strokes(12)]
            .joined(separator: "\n")
        let result = try DrawingLoaderPDFTests.read(Lines.page(content))
        let drawing = result.drawing
        try #require(result.recoveredDashedLines.count == 1)
        try #require(result.recoveredDashedArcs.count == 1)
        try #require(result.recoveredDashedEllipses.count == 1)
        let line = result.recoveredDashedLines[0].entities
        let arc = result.recoveredDashedArcs[0].entities
        let ellipse = result.recoveredDashedEllipses[0].entities
        #expect(line.count == 8)
        #expect(arc.count == 12)
        #expect(ellipse.count == 12)
        #expect(result.recoveredDashedArcs[0].shape == .circle)
        // No entity is in two lists, each curve's range is its own strokes, and a name the file
        // does not state is on an entity of exactly one list.
        for index in drawing.entities.indices {
            let listed = [line, arc, ellipse].count { $0.contains(index) }
            #expect(listed <= 1)
            #expect(arc.contains(index) == Arcs.isOnCircle(drawing.entities[index]))
            #expect(ellipse.contains(index) == Self.isOnEllipse(drawing.entities[index]))
            let name = drawing.lineTypeName(ofEntityAt: index)
            let isStated = name == PDF.continuousLineType || name == Lines.statedName
            #expect((listed == 1) == !isStated)
        }
    }

    /// The ranges of every entry of the four lists of `result`, in one array.
    static func listedRanges(of result: DrawingResult) -> [Swift.Range<Int>] {
        result.recoveredDashedLines.map(\.entities) + result.recoveredDashedArcs.map(\.entities)
            + result.recoveredDashedEllipses.map(\.entities)
            + result.recoveredDashedStrokes.map(\.entities)
    }

    @Test("dashes of an arc of an ellipse that pass for a circle's are listed as strokes, no shape")
    func refusedArc() throws {
        // OCCTSwiftPDF refuses the circular arc, since an ellipse fits better, and reports no
        // ellipse, since the dashes do not go all the way round. The strokes keep the dashed
        // line type, and from OCCTSwiftPDF 0.11.0 the run is one entry of the fourth list,
        // which names the strokes and no curve.
        let fixture = Lines.page(Self.flatSide())
        let result = try DrawingLoaderPDFTests.read(fixture)
        let drawing = result.drawing
        #expect(DrawingLoaderPDFTests.counts(drawing) == ["LINE": 2, "POLYLINE": 6])
        #expect(result.recoveredDashedEllipses.isEmpty)
        #expect(result.recoveredDashedArcs.isEmpty)
        #expect(result.recoveredDashedLines.isEmpty)
        let strokes = drawing.entities.indices.filter {
            drawing.entities[$0].typeName == "POLYLINE"
        }
        try #require(strokes.count == 6)
        let names = Set(strokes.map { drawing.lineTypeName(ofEntityAt: $0) })
        try #require(names.count == 1)
        let name = try #require(names.first ?? nil)
        #expect(name.hasPrefix("PDF_"))
        #expect(name != Lines.statedName)

        // The one entry: the six strokes and no others, with the name each of them has.
        try #require(result.recoveredDashedStrokes.count == 1)
        let run = result.recoveredDashedStrokes[0]
        #expect(Array(run.entities) == strokes)
        #expect(run.reason == .ellipseFitsBetter)
        #expect(run.lineType == name)
        #expect(run.strokes == strokes.map { drawing.identities[$0] })
        #expect(run.dashes.count == 6)
        // Each dash is 8 points along the ellipse, and the gap 2.58: the lengths along the
        // circle that was refused are near those, not equal to them.
        for length in run.dashes { #expect(abs(length - 8 * Self.mm) < 0.05) }
        #expect(abs(run.gap - 2.58 * Self.mm) < 0.05)
        // The circle that was refused passes close to every stroke. It is not the ellipse the
        // page drew (semi-axes of 60 and 40 points), and the entry gives no curve.
        #expect(run.circleResidual > 0)
        #expect(run.circleResidual < 0.05)
        #expect(run.circleRadius > 60 * Self.mm)

        // The rule, with no exception: an entity whose line type differs from the read with
        // the option off is in exactly one range of the four lists, and no other entity is in
        // any.
        let plain = try DrawingLoaderPDFTests.read(fixture, options: Lines.off).drawing
        #expect(drawing.entities.map { "\($0)" } == plain.entities.map { "\($0)" })
        let ranges = Self.listedRanges(of: result)
        var changed: [Int] = []
        for index in drawing.entities.indices {
            let differs =
                drawing.lineTypeName(ofEntityAt: index) != plain.lineTypeName(ofEntityAt: index)
            if differs { changed.append(index) }
            #expect(ranges.count { $0.contains(index) } == (differs ? 1 : 0), "entity \(index)")
        }
        #expect(changed == strokes)
        for index in strokes {
            #expect(plain.lineTypeName(ofEntityAt: index) == PDF.continuousLineType)
        }
    }

    @Test("with the option off the dashes of the arc of an ellipse are Continuous and unlisted")
    func refusedArcOptionOff() throws {
        let result = try DrawingLoaderPDFTests.read(
            Lines.page(Self.flatSide()), options: Lines.off)
        let drawing = result.drawing
        #expect(DrawingLoaderPDFTests.counts(drawing) == ["LINE": 2, "POLYLINE": 6])
        let strokes = drawing.entities.indices.filter {
            drawing.entities[$0].typeName == "POLYLINE"
        }
        try #require(strokes.count == 6)
        for index in strokes {
            #expect(drawing.lineTypeName(ofEntityAt: index) == PDF.continuousLineType)
        }
        #expect(result.recoveredDashedStrokes.isEmpty)
        #expect(Self.listedRanges(of: result).isEmpty)
    }

    @Test("with the option off every stroke is Continuous and no report has an entry")
    func optionOff() throws {
        let result = try DrawingLoaderPDFTests.read(
            Lines.page(Self.strokes(12)), options: Lines.off)
        let drawing = result.drawing
        #expect(DrawingLoaderPDFTests.counts(drawing) == ["LINE": 2, "POLYLINE": 12])
        #expect(
            Self.lineTypes(of: drawing) == Array(repeating: PDF.continuousLineType, count: 12))
        #expect(drawing.lineTypes.map(\.name) == [PDF.continuousLineType, Lines.statedName])
        #expect(result.recoveredDashedEllipses.isEmpty)
        #expect(result.recoveredDashedArcs.isEmpty)
        #expect(result.recoveredDashedLines.isEmpty)
        #expect(result.recoveredDashedStrokes.isEmpty)
    }

    @Test("no PDF of the fixtures has an ellipse recovered, or a run with no shape")
    func fixtures() throws {
        #expect(Lines.fixturePDFs.count == 10)
        for url in Lines.fixturePDFs {
            let result = try DrawingLoader.read(from: url)
            #expect(result.recoveredDashedEllipses.isEmpty, "\(url.lastPathComponent)")
            #expect(result.recoveredDashedStrokes.isEmpty, "\(url.lastPathComponent)")
        }
    }

    @Test("the edges of the marked strokes are straight chords: no ellipse edge is built")
    func edges() throws {
        let read = try DrawingLoaderPDFTests.read(Lines.page(Self.strokes(12)))
        let ellipse = try #require(read.recoveredDashedEllipses.first)
        let result = DXFLoader.shapes(of: read.drawing)
        let drawing = try #require(result.drawing)
        let compound = try #require(result.shapes.first)
        let edges = compound.subShapes(ofType: .edge)
        // A straight edge for each of the five chords of each of the twelve strokes, and one
        // for each of the two whole lines. The strokes stay strokes, so nothing here is an
        // ellipse, an arc or a spline, and no stroke is joined to the next.
        #expect(edges.count == 62)
        try #require(result.edgeSources.count == edges.count)
        var kinds: [String: Int] = [:]
        var ofEllipse = 0
        for (edge, source) in zip(edges, result.edgeSources) {
            let curve = try #require(Edge(edge)).curveType
            kinds["\(curve)", default: 0] += 1
            guard ellipse.entities.contains(source.entityIndex) else { continue }
            ofEllipse += 1
            // The drawing answers for the edge's line type, and the list says it is inferred.
            #expect(drawing.effectiveLineType(ofEntityAt: source.entityIndex) == Self.recoveredName)
        }
        #expect(kinds == ["line": 62])
        #expect(ofEllipse == 60)
        #expect(!result.warnings.contains { $0.isShapesPathOnly })

        // With the option off the same edges come out of the same entities, and all are solid
        // but the one the file states dashed.
        let plain = DXFLoader.shapes(
            of: try DrawingLoaderPDFTests.read(Lines.page(Self.strokes(12)), options: Lines.off)
                .drawing)
        let plainDrawing = try #require(plain.drawing)
        #expect(plain.edgeSources.map(\.entityIndex) == result.edgeSources.map(\.entityIndex))
        #expect(
            plain.edgeSources.count {
                plainDrawing.effectiveLineType(ofEntityAt: $0.entityIndex)
                    == PDF.continuousLineType
            } == 61)
    }
}

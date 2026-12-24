import Foundation
import OCCTSwift
import Testing
import simd

@testable import OCCTSwiftIO

/// A PDF's circles, ellipses and splines reach OCCT as edges of those curves, shown against the
/// DXF of the same drawing.
///
/// `Fixtures/Pairs` holds five drawings of made-up solids from a synthetic pair generator, each as
/// a DXF with typed entities and as the PDF of the same sheet from one or two producers: one that
/// draws a curve as Bezier curves (CoreGraphics or cairo) and one that draws the curves of a view
/// as chords 0.01 mm off them. Both files go through `DrawingLoader` and then the shapes path, and
/// the edges are compared by where they are and by what OCCT says their curve is, never by order
/// and never as pictures. `Fixtures/Pairs/README.md` says what each drawing holds.
///
/// A PDF has no circle, ellipse or spline operator, so every figure below is what OCCTSwiftPDF's
/// recovery reaches on that file. Where it is exact the test asks for exactly that; where it is
/// not, the floor is a little under the measured share, which the README lists.
@Suite("PDF edges against the DXF of the same drawing", .serialized)
struct SyntheticPairEdgeTests {

    /// One pair and what its PDF is held to.
    struct Case: Sendable, CustomTestStringConvertible {
        let pair: PairFixture
        /// Whether the producer draws the curves of a view as chords.
        let chords: Bool
        /// The edges of the DXF, by kind: what the fixture is there to force.
        let dxf: [PairEdge.Kind: Int]
        /// The least share of the DXF's arcs, elliptical arcs and splines the PDF holds as the
        /// same curve.
        let floors: [PairEdge.Kind: Double]
        /// The least share of the DXF's curves that is a curve of any kind in the PDF.
        let curved: Double
        /// The most B-spline edges the PDF may have, for a producer that draws Bezier curves.
        let splines: Int?
        /// The whole circles the PDF has and the DXF has not: each an outline the DXF holds as
        /// several arcs of one circle, which between them cover the whole turn.
        ///
        /// No pair has one. OCCTSwiftPDF 0.4.0 gave one for the CoreGraphics PDF of
        /// `lofted-freeform`, where it joined a dashed arc with two solid ones; 0.5.0 joins arcs
        /// of one circle only where they are stroked alike.
        var extraCircles = 0

        var testDescription: String { pair.testDescription }
    }

    /// The distance on the sheet within which a place on one drawing is on an edge of the other,
    /// and within which two centres, radii or semi-axes are the same for a share: a twentieth of
    /// a millimetre, a fifth of the narrowest line these sheets draw (0.25 mm).
    static let tolerance = 0.05

    /// How far the centre of a whole circle or ellipse may be from the DXF's, in millimetres.
    ///
    /// The largest measured is 0.0004.
    static let centreTolerance = 0.002

    /// How far the radius of a whole circle, or a semi-axis of a whole ellipse, may be from the
    /// DXF's, as a share of the radius or the semi-major axis.
    ///
    /// A quarter circle drawn as one Bezier curve leaves its circle by up to 0.027 % of the radius,
    /// always outwards, so the circle fitted to four of them is larger than the one drawn by about
    /// half of that: 0.012 % to 0.017 % is what the Bezier circles here measure. 0.03 % allows
    /// that and no more than twice it.
    static let sizeTolerance = 0.0003

    /// The widest stretch, in degrees, that the DXF's arcs may leave bare of a whole circle the PDF
    /// has and the DXF has not.
    ///
    /// No pair has such a circle now. The arcs of the one there was (OCCTSwiftPDF 0.4.0) met end
    /// to end, and the widest stretch measured was 0.0000 degrees. A hundredth of a degree is
    /// 0.004 mm on that circle, of radius 22, under a tenth of the place tolerance.
    static let widestGap = 0.01

    /// The pairs, with their floors and limits.
    ///
    /// The measured shares and counts are in `Fixtures/Pairs/README.md`. Each floor here is under
    /// its share by 0.01 where the share is 1.000 and by 0.02 to 0.035 elsewhere. A spline limit
    /// is a quarter over the count measured, and under a sixth of the B-spline edges the same page
    /// gives read with `page.drawing()`, which is one for each Bezier curve (47, 36, 391, 123 and
    /// 178, in the order of the cases).
    static let cases: [Case] = [
        Case(
            pair: PairFixture(
                drawing: "sphere-flat-bore-first-std-plain", producer: "coregraphics"),
            chords: false, dxf: [.line: 38, .circle: 5, .arc: 6, .ellipticalArc: 9],
            floors: [.arc: 0.99, .ellipticalArc: 0.82], curved: 0.99, splines: 4),
        Case(
            pair: PairFixture(
                drawing: "sphere-flat-bore-first-std-plain", producer: "occtswift-0.01"),
            chords: true, dxf: [.line: 38, .circle: 5, .arc: 6, .ellipticalArc: 9],
            floors: [.arc: 0.99, .ellipticalArc: 0.82], curved: 0.97, splines: nil),
        Case(
            pair: PairFixture(drawing: "elliptic-boss-first-std-plain", producer: "coregraphics"),
            chords: false, dxf: [.line: 44, .circle: 2, .ellipse: 2, .ellipticalArc: 12],
            floors: [.ellipticalArc: 0.94], curved: 0.99, splines: 3),
        Case(
            pair: PairFixture(drawing: "elliptic-boss-first-std-plain", producer: "occtswift-0.01"),
            chords: true, dxf: [.line: 44, .circle: 2, .ellipse: 2, .ellipticalArc: 12],
            floors: [.ellipticalArc: 0.94], curved: 0.95, splines: nil),
        Case(
            pair: PairFixture(drawing: "revolved-spline-first-std-plain", producer: "coregraphics"),
            chords: false, dxf: [.line: 30, .circle: 8, .ellipse: 2, .spline: 12],
            floors: [.spline: 0.61], curved: 0.99, splines: 53),
        Case(
            pair: PairFixture(
                drawing: "revolved-spline-first-std-plain", producer: "occtswift-0.01"),
            chords: true, dxf: [.line: 30, .circle: 8, .ellipse: 2, .spline: 12],
            floors: [.spline: 0.23], curved: 0.65, splines: nil),
        Case(
            pair: PairFixture(drawing: "lofted-freeform-first-std-plain", producer: "coregraphics"),
            chords: false,
            dxf: [.line: 34, .circle: 2, .arc: 6, .ellipticalArc: 6, .spline: 10],
            floors: [.arc: 0.97, .ellipticalArc: 0.73, .spline: 0.78], curved: 0.99, splines: 20),
        Case(
            pair: PairFixture(
                drawing: "lofted-freeform-first-std-plain", producer: "occtswift-0.01"),
            chords: true,
            dxf: [.line: 34, .circle: 2, .arc: 6, .ellipticalArc: 6, .spline: 10],
            floors: [.arc: 0.91, .ellipticalArc: 0.73, .spline: 0.55], curved: 0.75, splines: nil),
        Case(
            pair: PairFixture(drawing: "cylinder-cross-hole-oblique-plain", producer: "cairo"),
            chords: false, dxf: [.line: 28, .circle: 2, .ellipticalArc: 12, .spline: 12],
            floors: [.ellipticalArc: 0.87, .spline: 0.63], curved: 0.99, splines: 26),
    ]

    static let curves: [PairEdge.Kind] = [.circle, .arc, .ellipse, .ellipticalArc, .spline]

    @Test("the DXF holds the kinds of curve the pair is there for", arguments: cases)
    func fixtureKinds(_ item: Case) throws {
        let dxf = try item.pair.dxfEdges()
        #expect(dxf.counts == item.dxf)
        #expect(dxf.untyped == 0)
        #expect(dxf.unbuilt == 0, "\(dxf.unbuiltNotes)")
        // Every curve a consumer can be given is forced by one pair or another.
        let forced = Set(Self.cases.flatMap { $0.dxf.keys })
        #expect(forced == Set(Self.curves + [.line]))
    }

    @Test(
        "every edge of the PDF is on the DXF, and every edge of the DXF on the PDF",
        arguments: cases)
    func samePlaces(_ item: Case) throws {
        let dxf = try item.pair.dxfEdges()
        let pdf = try item.pair.pdfEdges()
        #expect(pdf.untyped == 0)
        #expect(pdf.unbuilt == 0, "\(pdf.unbuiltNotes)")
        #expect(pdf.count(.other) == 0)
        #expect(dxf.edges.count >= 28)
        #expect(pdf.edges.count >= 28)
        // Each edge whole: its two ends and 16 points between them.
        let missing = dxf.unheld(by: pdf, within: Self.tolerance)
        let stray = pdf.unheld(by: dxf, within: Self.tolerance)
        #expect(missing.isEmpty, "edges of the DXF the PDF does not have: \(missing)")
        #expect(stray.isEmpty, "edges of the PDF the DXF does not have: \(stray)")
    }

    @Test(
        "a line is a line, and a Bezier producer's PDF has no line the DXF has not",
        arguments: cases)
    func lines(_ item: Case) throws {
        let dxf = try item.pair.dxfEdges()
        let pdf = try item.pair.pdfEdges()
        if let share = dxf.share(of: [.line], heldBy: pdf, within: Self.tolerance) {
            #expect(share >= 0.999)
        } else {
            Issue.record("the DXF has no lines")
        }
        guard !item.chords else { return }
        #expect(pdf.count(.line) == dxf.count(.line))
        if let share = pdf.share(of: [.line], heldBy: dxf, within: Self.tolerance) {
            #expect(share >= 0.999)
        } else {
            Issue.record("the PDF has no lines")
        }
    }

    @Test(
        "a whole circle or ellipse of the DXF is one such edge of the PDF, same centre and size",
        arguments: cases)
    func wholeCurves(_ item: Case) throws {
        let dxf = try item.pair.dxfEdges()
        let pdf = try item.pair.pdfEdges()
        let wholes = dxf.all(.circle, .ellipse)
        #expect(wholes.count == item.dxf[.circle, default: 0] + item.dxf[.ellipse, default: 0])
        #expect(wholes.count >= 2)
        // One to one: an edge of the PDF answers for one edge of the DXF only.
        var taken = Set<Int>()
        for whole in wholes {
            guard let size = whole.size, let centre = whole.centre else {
                Issue.record("a whole \(whole.kind) of the DXF has no centre or size")
                continue
            }
            let same = pdf.edges.indices.filter {
                pdf.edges[$0].kind == whole.kind
                    && whole.hasCarrier(
                        of: pdf.edges[$0], centre: Self.centreTolerance,
                        size: Self.sizeTolerance * size)
            }
            #expect(
                same.count == 1,
                "the \(whole.kind) at \(centre) of size \(size) is \(same.count) edges of the PDF")
            if let index = same.first {
                #expect(taken.insert(index).inserted, "one edge of the PDF for two of the DXF")
            }
        }
        // What the PDF has whole beyond those: no ellipse, and the circles the case names (none
        // today), each of which the DXF holds as arcs of that circle that cover the whole turn
        // between them.
        #expect(pdf.count(.ellipse) == dxf.count(.ellipse))
        #expect(pdf.count(.circle) == dxf.count(.circle) + item.extraCircles)
        let extra = pdf.edges.indices.filter {
            pdf.edges[$0].kind == .circle && !taken.contains($0)
        }
        #expect(extra.count == item.extraCircles)
        for index in extra {
            let cover = dxf.cover(of: pdf.edges[index], within: Self.tolerance)
            #expect(cover.arcs >= 2)
            #expect(
                cover.gap <= Self.widestGap,
                "\(cover.arcs) arcs of the DXF leave \(cover.gap) degrees of the PDF's circle bare")
        }
    }

    @Test(
        "the DXF's arcs, elliptical arcs and splines are the same curves in the PDF",
        arguments: cases)
    func sameCurves(_ item: Case) throws {
        let dxf = try item.pair.dxfEdges()
        let pdf = try item.pair.pdfEdges()
        let partial: [PairEdge.Kind] = [.arc, .ellipticalArc, .spline]
        #expect(Set(item.floors.keys) == Set(partial.filter { item.dxf[$0] != nil }))
        #expect(!item.floors.isEmpty)
        for (kind, floor) in item.floors {
            if let share = dxf.share(of: [kind], heldBy: pdf, within: Self.tolerance) {
                #expect(share >= floor, "\(kind): \(share)")
            } else {
                Issue.record("the DXF has no \(kind)")
            }
        }
    }

    @Test("a curve of the DXF is a curve in the PDF and not chords", arguments: cases)
    func curvesStayCurves(_ item: Case) throws {
        let dxf = try item.pair.dxfEdges()
        let pdf = try item.pair.pdfEdges()
        let share = dxf.share(of: Self.curves, heldBy: pdf, as: .curve, within: Self.tolerance)
        if let share {
            #expect(share >= item.curved, "\(share)")
        } else {
            Issue.record("the DXF has no curves")
        }
    }

    @Test(
        "a Bezier producer's PDF has a spline for a run of curves, not one for each curve",
        arguments: cases.filter { $0.splines != nil })
    func splineCount(_ item: Case) throws {
        let pdf = try item.pair.pdfEdges()
        if let limit = item.splines {
            #expect(pdf.count(.spline) <= limit, "\(pdf.count(.spline)) B-spline edges")
        }
    }
}

import Foundation
import Testing

@testable import OCCTSwiftIO

/// `PairEdges.cover(of:within:)`, on drawings made here.
///
/// `SyntheticPairEdgeTests` calls it only for a whole circle a PDF has beyond its DXF's, and no
/// pair has one today, so these keep the measure itself under test.
@Suite("Pair edges: the cover of a circle by arcs")
struct PairEdgesCoverTests {

    static let centre = DXF.Point(50, 40)
    static let radius = 22.0

    static func arcs(_ spans: [(Double, Double)], radius: Double = radius) -> PairEdges {
        let entities = spans.map {
            DXF.Entity.arc(
                center: centre, radius: radius, startDeg: $0.0, endDeg: $0.1, layer: "0", color: 7)
        }
        return PairEdges(of: DXF.Drawing(entities: entities))
    }

    static func circle() throws -> PairEdge {
        let whole = DXF.Entity.circle(center: centre, radius: radius, layer: "0", color: 7)
        return try #require(PairEdges(of: DXF.Drawing(entities: [whole])).all(.circle).first)
    }

    @Test("three arcs that meet round the whole turn leave nothing bare")
    func wholeTurn() throws {
        let cover = Self.arcs([(0, 130), (130, 275), (275, 360)])
            .cover(of: try Self.circle(), within: 0.05)
        #expect(cover.arcs == 3)
        #expect(cover.gap <= 0.01)
    }

    @Test("a quarter left out is the gap, wherever it is")
    func gap() throws {
        let inside = Self.arcs([(0, 100), (190, 360)]).cover(of: try Self.circle(), within: 0.05)
        #expect(inside.arcs == 2)
        #expect(abs(inside.gap - 90) < 0.01)
        // Across the cut at 0 degrees.
        let across = Self.arcs([(45, 200), (200, 315)]).cover(of: try Self.circle(), within: 0.05)
        #expect(abs(across.gap - 90) < 0.01)
    }

    @Test("arcs that lie over each other count once")
    func overlap() throws {
        let cover = Self.arcs([(0, 200), (100, 270)]).cover(of: try Self.circle(), within: 0.05)
        #expect(cover.arcs == 2)
        #expect(abs(cover.gap - 90) < 0.01)
    }

    @Test("an arc of another radius is not on the circle")
    func otherCarrier() throws {
        let cover = Self.arcs([(0, 180), (180, 360)], radius: Self.radius + 1)
            .cover(of: try Self.circle(), within: 0.05)
        #expect(cover.arcs == 0)
        #expect(cover.gap == 360)
    }
}

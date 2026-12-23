import Foundation
import OCCTSwift
import Testing
import simd

@testable import OCCTSwiftIO

/// One drawing kept twice in `Fixtures/Pairs`: as a DXF with typed entities and as a PDF of the
/// same sheet, written by one producer, with the part of the pair's manifest that registers the
/// PDF onto the DXF.
struct PairFixture: Sendable, CustomTestStringConvertible {
    /// The folder of the drawing: the solid and the sheet.
    let drawing: String
    /// The producer of the PDF, which is the name of the PDF and of its manifest.
    let producer: String

    var testDescription: String { "\(drawing)/\(producer)" }

    private var folder: URL {
        DrawingLoaderTests.fixtures.appendingPathComponent("Pairs/\(drawing)")
    }
    var dxf: URL { folder.appendingPathComponent("drawing.dxf") }
    var pdf: URL { folder.appendingPathComponent("\(producer).pdf") }

    /// The part of the generator's manifest the registration needs.
    private struct Manifest: Decodable {
        struct Producer: Decodable {
            let pointsPerMillimetre: Double
        }
        let producer: Producer
    }

    /// A manifest whose points to the millimetre cannot register a page.
    struct UnusableScale: Error {
        let pointsPerMillimetre: Double
    }

    /// What multiplies a position `DrawingLoader` gives for the PDF to put it on the DXF's sheet.
    ///
    /// The manifest's registration is `sheet_mm = pdf_pt / pointsPerMillimetre`, from the lower
    /// left of the page, y up, with no rotation. `DrawingLoader` gives a PDF in millimetres from
    /// the same corner at 72 points to the inch, so the position goes back to points and is divided
    /// by the producer's own figure. For a producer that writes 2.8346 points to the millimetre
    /// this is 1.000016, which is 0.007 mm across an A3 sheet.
    func sheetScale() throws -> Double {
        let url = folder.appendingPathComponent("\(producer).json")
        let manifest = try JSONDecoder().decode(Manifest.self, from: Data(contentsOf: url))
        let points = manifest.producer.pointsPerMillimetre
        guard points.isFinite, points > 0 else { throw UnusableScale(pointsPerMillimetre: points) }
        return (72 / 25.4) / points
    }

    /// The edges of the DXF, as the shapes path builds them.
    func dxfEdges() throws -> PairEdges {
        PairEdges(of: try DrawingLoader.read(from: dxf).drawing)
    }

    /// The edges of the PDF: read by `DrawingLoader`, built by the shapes path, on the DXF's sheet.
    func pdfEdges() throws -> PairEdges {
        PairEdges(of: try DrawingLoader.read(from: pdf).drawing, scale: try sheetScale())
    }
}

/// The edges of one drawing's compound.
struct PairEdges {
    let edges: [PairEdge]
    /// The edges of the compound that are not in `edges`, because OCCT gave no edge or no curve
    /// for them, which a test expects to be none.
    let untyped: Int
    /// What the shapes path says it read and could not build as it is: the entities, segments and
    /// pieces of its `.degenerate` and `.notBuilt` warnings, which a test expects to be none.
    let unbuilt: Int
    /// The messages of those warnings.
    let unbuiltNotes: [String]

    init(of drawing: DXF.Drawing, scale: Double = 1) {
        let result = DXFLoader.shapes(of: drawing)
        let shapes = result.shapes.first?.subShapes(ofType: .edge) ?? []
        edges = shapes.compactMap { Edge($0) }.compactMap { PairEdge($0, scale: scale) }
        untyped = shapes.count - edges.count
        let told = result.warnings.filter { $0.kind == .degenerate || $0.kind == .notBuilt }
        unbuilt = told.reduce(0) { $0 + $1.count }
        unbuiltNotes = told.map(\.message)
    }

    /// An edge of this drawing that the other does not hold along its whole length.
    struct Unheld: CustomStringConvertible {
        let kind: PairEdge.Kind
        let length: Double
        let middle: SIMD2<Double>
        /// How far its worst place is from the other drawing; infinity where it is more than
        /// 10 mm, or where the edge gives no points.
        let gap: Double

        var description: String {
            String(
                format: "%@ of %.3f mm about (%.2f, %.2f), %.3f mm off", kind.rawValue, length,
                middle.x, middle.y, gap)
        }
    }

    /// The edges of this drawing with a place farther than `tolerance` from every edge of
    /// `other`: both ends of each edge and 16 points between them are asked.
    ///
    /// An edge that gives no points is one of them.
    func unheld(by other: PairEdges, within tolerance: Double) -> [Unheld] {
        edges.compactMap { edge in
            let middle = (edge.start + edge.end) / 2
            guard let points = edge.probes(16) else {
                return Unheld(kind: edge.kind, length: edge.length, middle: middle, gap: .infinity)
            }
            func gap(_ point: SIMD2<Double>, limit: Double) -> Double {
                other.edges.reduce(Double.infinity) {
                    $0 <= tolerance ? $0 : min($0, $1.distance(to: point, limit: limit))
                }
            }
            guard points.contains(where: { gap($0, limit: tolerance) > tolerance }) else {
                return nil
            }
            // Measured again with a wide limit, to say how far off the edge is.
            let worst = points.map { gap($0, limit: 10) }.max() ?? .infinity
            return Unheld(kind: edge.kind, length: edge.length, middle: middle, gap: worst)
        }
    }

    func all(_ kinds: PairEdge.Kind...) -> [PairEdge] {
        edges.filter { kinds.contains($0.kind) }
    }

    func count(_ kind: PairEdge.Kind) -> Int { edges.count { $0.kind == kind } }

    func length(_ kind: PairEdge.Kind) -> Double { all(kind).reduce(0) { $0 + $1.length } }

    /// The number of edges of each kind there is at least one of.
    var counts: [PairEdge.Kind: Int] {
        edges.reduce(into: [:]) { $0[$1.kind, default: 0] += 1 }
    }

    /// What an edge of the other drawing has to be for a place on this one to count as held.
    enum Holding {
        /// On the same carrier (`PairEdge.hasCarrier`): the same kind of curve, and for a circle
        /// or an ellipse the same one.
        case sameCurve
        /// Any edge that is not a line: the place is a curve there, whichever.
        case curve
        /// Any edge: the geometry is there.
        case anything
    }

    /// The share, by length, of this drawing's edges of `kinds` that `other` holds: an edge of
    /// `other` that is what `holding` asks and passes within `tolerance` of the place.
    ///
    /// Each edge is sampled at 16 points evenly spaced in its parameter, and counts for its length
    /// times the share of its points that are held; a point OCCT does not give is not held.
    /// `nil` where this drawing has no edge of `kinds`, so that a test cannot pass on nothing.
    func share(
        of kinds: [PairEdge.Kind], heldBy other: PairEdges, as holding: Holding = .sameCurve,
        within tolerance: Double
    ) -> Double? {
        var total = 0.0
        var found = 0.0
        for edge in edges where kinds.contains(edge.kind) {
            let candidates: [PairEdge]
            switch holding {
            case .sameCurve:
                candidates = other.edges.filter { edge.hasCarrier(of: $0, within: tolerance) }
            case .curve:
                candidates = other.edges.filter { $0.kind != .line }
            case .anything:
                candidates = other.edges
            }
            let asked = 16
            let hits = edge.samples(asked).count { point in
                candidates.contains { $0.distance(to: point, limit: tolerance) <= tolerance }
            }
            total += edge.length
            found += edge.length * Double(hits) / Double(asked)
        }
        return total > 0 ? found / total : nil
    }
}

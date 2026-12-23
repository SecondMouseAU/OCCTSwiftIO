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

    /// The part of the generator's manifest kept with a PDF.
    private struct Manifest: Decodable {
        struct Paper: Decodable {
            let widthMM: Double
            let heightMM: Double
            let pdfPageSizePt: [Double]
        }
        struct Producer: Decodable {
            let pointsPerMillimetre: Double
        }
        let paper: Paper
        let producer: Producer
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
        return (72 / 25.4) / manifest.producer.pointsPerMillimetre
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
    /// The edges OCCT gave no curve for, which a test expects to be none.
    let untyped: Int

    init(of drawing: DXF.Drawing, scale: Double = 1) {
        let result = DXFLoader.shapes(of: drawing)
        let all = result.shapes.first?.subShapes(ofType: .edge).compactMap { Edge($0) } ?? []
        edges = all.compactMap { PairEdge($0, scale: scale) }
        untyped = all.count - edges.count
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
    /// times the share of its points that are held. `nil` where this drawing has no edge of
    /// `kinds`, so that a test cannot pass on nothing.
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
            let points = edge.samples(16)
            guard !points.isEmpty else { continue }
            let hits = points.count { point in
                candidates.contains { $0.distance(to: point, limit: tolerance) <= tolerance }
            }
            total += edge.length
            found += edge.length * Double(hits) / Double(points.count)
        }
        return total > 0 ? found / total : nil
    }
}

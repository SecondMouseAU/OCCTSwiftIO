import Foundation
import SwiftJWW
import Testing

@testable import OCCTSwiftIO

/// Dimensions recovered from the loose pieces of a DXF or a DWG, with the scale they imply (#72).
///
/// SwiftDXF's rebuilder finds them; these tests are about what `DrawingLoader` does with its
/// results: that it runs only when asked, marks each dimension as rebuilt the way a JWW's are,
/// offers the scale without applying it, and says what it could not explain.
@Suite("Dimensions recovered from a DXF or a DWG")
struct DrawingRecoveredDimensionsTests {
    typealias Record = LooseDimensionDXF.Record

    static let recovering = DrawingLoader.Options(recoversDimensions: true)

    static func read(
        _ records: [Record], _ options: DrawingLoader.Options = recovering
    ) throws -> DrawingResult {
        let url = try DrawingLoaderTests.temporaryFile(
            "loose.dxf", Data(LooseDimensionDXF.document(records).utf8))
        return try DrawingLoader.read(from: url, options: options)
    }

    /// The `.dimension` entities of a drawing, with their positions.
    static func dimensions(_ drawing: DXF.Drawing) -> [(index: Int, dimension: DXF.Dimension)] {
        JWWFullSizeTests.dimensions(drawing)
    }

    /// A chain of three at 1:50 on layer `layer`: 1000, 1500 and 750.
    static func chain(layer: String = "0") -> [Record] {
        LooseDimensionDXF.chain(scale: 50, lengths: [20, 30, 15], layer: layer)
    }

    // MARK: Off by default

    @Test("the option is off by default, and with it off the pieces stay loose")
    func offByDefault() throws {
        #expect(!DrawingLoader.Options().recoversDimensions)
        #expect(DrawingLoader.Options().dimensionNumbers == nil)
        let records = Self.chain()
        let plain = try Self.read(records, .init())
        let explicit = try Self.read(records, .init(recoversDimensions: false))
        for result in [plain, explicit] {
            #expect(Self.dimensions(result.drawing).isEmpty)
            #expect(result.drawing.entities.count == records.count)
            #expect(result.rebuiltDimensions.isEmpty)
            #expect(result.unexplainedDimensionValues.isEmpty)
            #expect(result.inferredScales.isEmpty)
            #expect(result.inferredScale == nil)
            #expect(result.warnings.isEmpty)
        }
        #expect(
            DrawingLoaderTests.geometry(plain.drawing)
                == DrawingLoaderTests.geometry(explicit.drawing))
    }

    // MARK: Recovering

    @Test("a chain of loose dimensions comes back as dimensions, marked as rebuilt")
    func recoversAChain() throws {
        let records = Self.chain()
        let result = try Self.read(records)

        // The three are added after the entities that were read.
        let found = Self.dimensions(result.drawing)
        #expect(found.count == 3)
        #expect(result.drawing.entities.count == records.count + 3)
        #expect(found.map(\.index) == [records.count, records.count + 1, records.count + 2])
        #expect(found.map { $0.dimension.textOverride } == ["1000", "1500", "750"])
        for (index, dimension) in found {
            #expect(dimension.kind == .linear && dimension.rebuilt != nil)
            // The measurement is the drawn length; the value the text states is that times the
            // scale (20, 30 and 15 drawn units at 1:50).
            let drawn = dimension.measurement ?? 0
            #expect(
                abs((result.drawing.displayedMeasurement(of: dimension) ?? 0) - drawn * 50) < 1e-6)
            #expect(result.drawing.identities.indices.contains(index))
        }

        // Each is listed under its identity, with the entities it was built from.
        #expect(result.rebuiltDimensions.count == 3)
        for (rebuilt, entry) in zip(result.rebuiltDimensions, found) {
            #expect(rebuilt.identity == result.drawing.identities[entry.index])
            #expect(rebuilt.identity.locator.hasPrefix("REBUILT:"))
            #expect(rebuilt.pieces.isEmpty, "a DXF's pieces are named by identity, with no role")
            #expect(rebuilt.pieceIdentities == entry.dimension.rebuilt?.pieces)
        }
        // The first is built from the value text, which is the first of the three texts (record 5),
        // the dimension line (record 0) and the extension lines at its two ends (records 1 and 2).
        let first = try #require(result.rebuiltDimensions.first)
        #expect(first.pieceIdentities.first == result.drawing.identities[5])
        let locators = first.pieceIdentities.map(\.locator)
        #expect(locators.contains("ENTITIES:0"))
        #expect(locators.contains("ENTITIES:1") && locators.contains("ENTITIES:2"))
        #expect(!locators.contains("ENTITIES:3"), "the extension line at the far end")

        #expect(result.warnings.isEmpty)
        #expect(result.unexplainedDimensionValues.isEmpty)
        // It is a JWW only that has stated scales.
        #expect(result.layerGroupScales.isEmpty)
    }

    @Test("the scale is inferred, with what supports it, and not applied")
    func offersTheScale() throws {
        let records = Self.chain()
        let result = try Self.read(records)
        #expect(
            result.inferredScales == [
                .init(group: "0", scale: 50, supporting: 3, contradicting: 0)
            ])
        #expect(result.inferredScale == 50)

        // The geometry is as drawn: the dimension line of the chain runs 0 to 65, not 0 to 3250.
        let plain = try Self.read(records, .init())
        #expect(
            DrawingLoaderTests.geometry(result.drawing)
                == DrawingLoaderTests.geometry(plain.drawing))
        let lines = result.drawing.entities.compactMap { entity -> Double? in
            if case .line(let a, let b, _, _) = entity, a.y == b.y { return abs(b.x - a.x) }
            return nil
        }
        #expect(lines == [65])
    }

    @Test("a value no dimension explains stays text, with a warning, a value and its place")
    func unexplainedValue() throws {
        // 559 is on the layer of the chain, past its last span, with no dimension line at that
        // distance.
        let result = try Self.read(Self.chain() + [LooseDimensionDXF.text("559", 80, -9.5)])
        #expect(Self.dimensions(result.drawing).count == 3)
        #expect(result.inferredScale == 50)

        #expect(
            result.unexplainedDimensionValues == [
                .init(text: "559", position: DXF.Point(80, -9.5), layer: "0")
            ])
        let warnings = result.warnings.filter { $0.kind == .unexplainedDimensionValue }
        #expect(warnings.count == 1)
        if let warning = warnings.first {
            #expect(warning.type == "TEXT" && warning.layer == "0" && warning.count == 1)
            #expect(warning.message.contains("559"))
            #expect(warning.message.contains("(80, -9.500)"))
        }
        #expect(result.warnings.count == 1)
    }

    @Test("layer groups that disagree on the scale each keep their own, with a warning")
    func disagreeingGroups() throws {
        // Group 0 at 1:50 and group 1 at 1:100, each on its own layer `<group>-E`.
        let result = try Self.read(
            Self.chain(layer: "0-E")
                + LooseDimensionDXF.chain(
                    scale: 100, lengths: [12, 18, 25], from: 0, y: -60, layer: "1-E"))
        #expect(Self.dimensions(result.drawing).count == 6)
        #expect(
            result.inferredScales == [
                .init(group: "0", scale: 50, supporting: 3, contradicting: 0),
                .init(group: "1", scale: 100, supporting: 3, contradicting: 0),
            ])
        // Not averaged, and none offered as the drawing's.
        #expect(result.inferredScale == nil)
        let mixed = result.warnings.filter { $0.kind == .mixedScales }
        #expect(mixed.count == 1)
        #expect(mixed.first?.count == 2)
        #expect(mixed.first?.message.contains("1:50 for group 0") == true)
        #expect(mixed.first?.message.contains("1:100 for group 1") == true)
    }

    @Test("two layer groups at the same scale give one scale for the drawing")
    func agreeingGroups() throws {
        let result = try Self.read(
            Self.chain(layer: "0-E")
                + LooseDimensionDXF.chain(
                    scale: 50, lengths: [12, 18, 25], from: 0, y: -60, layer: "1-E"))
        #expect(result.inferredScales.map(\.group) == ["0", "1"])
        #expect(result.inferredScale == 50)
        #expect(!result.warnings.contains { $0.kind == .mixedScales })
    }

    @Test("a radius symbol on a straight dimension is flagged, and the geometry decides")
    func symbolDisagrees() throws {
        // The middle value of the chain, 1500, is written R1500 over a straight dimension line.
        var records = Self.chain()
        records[6] = LooseDimensionDXF.text("R1500", 31.25, -9.5)
        let result = try Self.read(records)

        let found = Self.dimensions(result.drawing)
        #expect(found.map { $0.dimension.kind } == [.linear, .linear, .linear])
        let flagged = result.warnings.filter { $0.kind == .dimensionSymbolDisagrees }
        #expect(flagged.count == 1)
        if let warning = flagged.first {
            #expect(warning.type == "TEXT" && warning.layer == "0")
            #expect(warning.message.contains("R1500"))
        }
        #expect(result.warnings.count == 1)
    }

    @Test("how the drawing writes numbers is passed to the rebuild")
    func numberConvention() throws {
        // 1,829 and 1,981 and 1,450 and 2,200 over spans of 1.829, 1.981, 1.45 and 2.2 drawn units:
        // a drawing at 1:1 if a comma is a decimal mark, at 1:1000 if it separates thousands, and
        // the geometry alone cannot say which.
        let records = LooseDimensionDXF.chain(
            scale: 1000, lengths: [1.829, 1.981, 1.45, 2.2], y: -1, comma: true, unit: 0.1)
        func read(_ numbers: DXF.DimensionText.NumberConvention?) throws -> DrawingResult {
            try Self.read(records, .init(recoversDimensions: true, dimensionNumbers: numbers))
        }
        let thousands = try read(.commaSeparatesThousands)
        #expect(thousands.inferredScale == 1000)
        #expect(thousands.rebuiltDimensions.count == 4)
        #expect(
            Self.dimensions(thousands.drawing).map { $0.dimension.textOverride }
                == ["1,829", "1,981", "1,450", "2,200"])

        let decimal = try read(.commaIsDecimalMark)
        #expect(decimal.inferredScale == 1)
        #expect(decimal.rebuiltDimensions.count == 4)

        // A comma is left out of a number, so none of the four is read.
        let plain = try read(.plain)
        #expect(plain.rebuiltDimensions.isEmpty && plain.inferredScales.isEmpty)
    }

    @Test(
        "layer groups that differ by less than SwiftDXF counts as disagreeing give the best supported"
    )
    func nearlyAgreeingGroups() throws {
        // 50 and 50.4 are 0.8% apart, and SwiftDXF warns only beyond 1%.
        let records =
            LooseDimensionDXF.chain(scale: 50, lengths: [200, 300, 150], layer: "0-E")
            + LooseDimensionDXF.chain(
                scale: 50.4, lengths: [120, 180, 250], y: -60, layer: "1-E")
        let result = try Self.read(records)
        #expect(result.inferredScales.map(\.group) == ["0", "1"])
        #expect(result.inferredScales.map(\.scale) == [50, 50.4])
        #expect(!result.warnings.contains { $0.kind == .mixedScales })
        // Not nil: SwiftDXF found no disagreement. Equal support, so the first group's.
        #expect(result.inferredScale == 50)

        // With more support, the second group's scale is the one offered.
        let supported = try Self.read(
            LooseDimensionDXF.chain(scale: 50, lengths: [200, 300, 150], layer: "0-E")
                + LooseDimensionDXF.chain(
                    scale: 50.4, lengths: [120, 180, 250, 90], y: -60, layer: "1-E"))
        #expect(supported.inferredScales.map(\.supporting) == [3, 4])
        #expect(supported.inferredScale == 50.4)

        // 50.6 is beyond it.
        let beyond = try Self.read(
            LooseDimensionDXF.chain(scale: 50, lengths: [200, 300, 150], layer: "0-E")
                + LooseDimensionDXF.chain(
                    scale: 50.6, lengths: [120, 180, 250], y: -60, layer: "1-E"))
        #expect(beyond.inferredScale == nil)
        #expect(beyond.warnings.contains { $0.kind == .mixedScales })
    }

    // MARK: A drawing with its dimensions as dimensions

    /// A DXF with a real `DIMENSION` entity, a line it measures and no loose pieces.
    private static let storedDimension: [Record] = [
        LooseDimensionDXF.line((0, 0), (100, 0)),
        [
            "0", "DIMENSION", "8", "DIMS", "70", "0", "10", "100", "20", "-10", "13", "0", "23",
            "0",
            "14", "100", "24", "0", "42", "100",
        ],
    ]

    @Test("a DXF with real dimensions and no loose pieces gains none and warns of nothing")
    func storedDimensionsGainNothing() throws {
        let recovered = try Self.read(Self.storedDimension)
        let plain = try Self.read(Self.storedDimension, .init())
        #expect(Self.dimensions(recovered.drawing).count == 1)
        #expect(recovered.drawing.entities.count == plain.drawing.entities.count)
        #expect(recovered.rebuiltDimensions.isEmpty)
        #expect(recovered.unexplainedDimensionValues.isEmpty)
        #expect(recovered.inferredScales.isEmpty)
        #expect(recovered.warnings == plain.warnings)
        #expect(recovered.warnings.isEmpty)
    }

    @Test("a real DWG with dimension entities and no loose pieces gains none and warns of nothing")
    func dwgWithDimensionsGainsNothing() throws {
        let plain = try DrawingLoader.read(from: DrawingLoaderTests.plateDWG)
        let recovered = try DrawingLoader.read(
            from: DrawingLoaderTests.plateDWG, options: Self.recovering)
        #expect(recovered.source.format == .dwg)
        #expect(Self.dimensions(plain.drawing).count == 3)
        #expect(Self.dimensions(recovered.drawing).count == 3)
        #expect(recovered.drawing.entities.count == plain.drawing.entities.count)
        #expect(recovered.rebuiltDimensions.isEmpty)
        #expect(recovered.unexplainedDimensionValues.isEmpty)
        #expect(recovered.inferredScales.isEmpty)
        #expect(recovered.warnings == plain.warnings)
    }

    @Test("a drawing with no dimensions at all gains none, with the option on")
    func noDimensions() throws {
        let plain = try DrawingLoader.read(from: DrawingLoaderTests.plateDXF)
        let recovered = try DrawingLoader.read(
            from: DrawingLoaderTests.plateDXF, options: Self.recovering)
        #expect(recovered.drawing.entities.count == plain.drawing.entities.count)
        #expect(recovered.rebuiltDimensions.isEmpty && recovered.inferredScales.isEmpty)
        #expect(recovered.warnings == plain.warnings)
    }

    // MARK: A DWG with loose pieces

    /// `loose-chain.dwg` is the chain of `Self.chain()` (1:50, three spans) as a DWG.
    ///
    /// Written as AC1032 by acadrust 0.6.8 from that chain's DXF text, as `plate.dwg` was, so it
    /// carries no third-party drawing.
    @Test("the loose pieces of a DWG are recovered as those of the same DXF are")
    func dwgWithLoosePieces() throws {
        let dwgURL = DrawingLoaderTests.fixtures.appendingPathComponent("DWG/loose-chain.dwg")
        let plain = try DrawingLoader.read(from: dwgURL)
        #expect(plain.source.format == .dwg && plain.source.version == "AC1032")
        #expect(Self.dimensions(plain.drawing).isEmpty)

        let dwg = try DrawingLoader.read(from: dwgURL, options: Self.recovering)
        let dxf = try Self.read(Self.chain())
        func values(_ result: DrawingResult) -> [String] {
            Self.dimensions(result.drawing).compactMap { $0.dimension.textOverride }
        }
        #expect(values(dwg) == ["1000", "1500", "750"])
        #expect(values(dwg) == values(dxf))
        #expect(
            dwg.inferredScales == [.init(group: "0", scale: 50, supporting: 3, contradicting: 0)])
        #expect(dwg.inferredScales == dxf.inferredScales && dwg.inferredScale == 50)
        #expect(dwg.rebuiltDimensions.count == 3)
        #expect(dwg.rebuiltDimensions.allSatisfy { !$0.pieceIdentities.isEmpty })
        #expect(dwg.warnings == plain.warnings, "a DWG has the warnings it had, and none more")
    }

    // MARK: A JWW

    @Test("a JWW ignores the option: its dimensions are SwiftJWW's, from its flags")
    func jwwIgnoresTheOption() throws {
        let url = try DrawingLoaderTests.temporaryFile("plate.jww", JWWFixture.dimensionedPlate())
        let plain = try DrawingLoader.read(from: url)
        let asked = try DrawingLoader.read(from: url, options: Self.recovering)
        #expect(!plain.rebuiltDimensions.isEmpty)
        #expect(asked.rebuiltDimensions == plain.rebuiltDimensions)
        #expect(asked.unexplainedDimensionValues == plain.unexplainedDimensionValues)
        #expect(asked.layerGroupScales == plain.layerGroupScales)
        #expect(asked.warnings == plain.warnings)
        #expect(asked.drawing.entities.count == plain.drawing.entities.count)
        #expect(asked.inferredScales.isEmpty && asked.inferredScale == nil)
        #expect(asked.rebuiltDimensions.allSatisfy { $0.pieceIdentities.isEmpty })
    }

    /// A JWW with the pieces of two dimensions on layer E at 1:10 and none of Jw_cad's flags, which
    /// SwiftJWW does not rebuild from.
    static func unflaggedChain() -> Data {
        typealias Item = JWWFixture.Item
        let layer = 0xE
        let lines: [Item] = [
            (0.0, -2.0, 10.0, -2.0), (0, -0.5, 0, -2), (4, -0.5, 4, -2), (10, -0.5, 10, -2),
        ]
        .map { Item(shape: .line($0.0, $0.1, $0.2, $0.3), layer: layer) }
        let points: [Item] = [0.0, 4, 10].map { Item(shape: .point($0, -2), layer: layer) }
        let values: [Item] = [("40", 1.5), ("60", 6.5)].map {
            Item(shape: .text($0.0, at: ($0.1, -1.8)), layer: layer)
        }
        return JWWFixture.drawing(lines + points + values, scales: [0: 10])
    }

    @Test("a JWW whose pieces have no flags is left as it is, though the rebuild would find them")
    func jwwWithoutFlags() throws {
        let data = Self.unflaggedChain()
        let url = try DrawingLoaderTests.temporaryFile("unflagged.jww", data)
        let asked = try DrawingLoader.read(from: url, options: Self.recovering)
        #expect(Self.dimensions(asked.drawing).isEmpty)
        #expect(asked.rebuiltDimensions.isEmpty && asked.inferredScales.isEmpty)

        // The same pieces, written out as a DXF at full size, are found by the rebuild: so the
        // option was ignored for the JWW, and not merely unable to find anything.
        let text = DXFWriter.output(
            try JWW.read(data: data), options: .init(fullSize: true, recoversDimensions: false)
        ).text
        let dxf = try DrawingLoader.read(
            from: try DrawingLoaderTests.temporaryFile("unflagged.dxf", Data(text.utf8)),
            options: Self.recovering)
        #expect(
            Self.dimensions(dxf.drawing).compactMap { $0.dimension.textOverride }.sorted()
                == ["40", "60"])
    }

    @Test("a JWW's loose pieces, written as a DXF at drawn size, give the dimensions the JWW gives")
    func routesAgree() throws {
        // The JWW read as itself: two dimensions at 1:10, 40 and 60.
        let data = JWWFixture.chainedDimensions()
        let jww = try DrawingLoader.read(
            from: try DrawingLoaderTests.temporaryFile("chain.jww", data))

        // The same JWW written as loose pieces at drawn size, as a converter leaves it.
        let text = DXFWriter.output(
            try JWW.read(data: data), options: .init(fullSize: false, recoversDimensions: false)
        ).text
        let url = try DrawingLoaderTests.temporaryFile("chain.dxf", Data(text.utf8))
        let dxf = try DrawingLoader.read(from: url, options: Self.recovering)

        func values(_ result: DrawingResult) -> [String] {
            Self.dimensions(result.drawing).compactMap { $0.dimension.textOverride }.sorted()
        }
        #expect(values(jww) == ["40", "60"])
        #expect(values(dxf) == values(jww))
        #expect(dxf.rebuiltDimensions.count == jww.rebuiltDimensions.count)
        #expect(dxf.inferredScale == jww.layerGroupScales.first?.scale)
    }

    // MARK: The real drawing

    /// The files of acceptance (1), which are not in the repository: Jw_cad's own export of the 2120
    /// (`OCCTSWIFTIO_RECOVERY_DRAWING`, a DWG or a DXF) and, to compare with, the JWW
    /// (`OCCTSWIFTIO_RECOVERY_JWW`).
    private static let environment = ProcessInfo.processInfo.environment

    @Test(
        "Jw_cad's export of the 2120 gives 29 dimensions at 1:80, all 29 supporting, the JWW's values",
        .enabled(
            if: environment["OCCTSWIFTIO_RECOVERY_DRAWING"] != nil,
            "set OCCTSWIFTIO_RECOVERY_DRAWING to Jw_cad's DWG or DXF export of the 2120"))
    func realExport() throws {
        let path = try #require(Self.environment["OCCTSWIFTIO_RECOVERY_DRAWING"])
        let result = try DrawingLoader.read(
            from: URL(fileURLWithPath: path), options: Self.recovering)
        #expect(result.rebuiltDimensions.count == 29)
        #expect(Self.dimensions(result.drawing).count == 29)
        #expect(
            result.inferredScales.map(\.scale) == [80]
                && result.inferredScales.first?.supporting == 29
                && result.inferredScales.first?.contradicting == 0)
        #expect(result.inferredScale == 80)
        #expect(result.warnings.filter { $0.kind == .unexplainedDimensionValue }.isEmpty)

        if let jwwPath = Self.environment["OCCTSWIFTIO_RECOVERY_JWW"] {
            let jww = try DrawingLoader.read(from: URL(fileURLWithPath: jwwPath))
            func values(_ result: DrawingResult) -> [String] {
                Self.dimensions(result.drawing).compactMap { $0.dimension.textOverride }.sorted()
            }
            #expect(values(result) == values(jww))
        }
    }
}

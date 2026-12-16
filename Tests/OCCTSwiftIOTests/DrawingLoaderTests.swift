import Foundation
import Testing

@testable import OCCTSwiftIO

#if canImport(CryptoKit)
    import CryptoKit
#endif

@Suite("Drawing loader")
struct DrawingLoaderTests {

    static var fixtures: URL {
        URL(fileURLWithPath: #filePath).deletingLastPathComponent()
            .appendingPathComponent("Fixtures")
    }

    static var plateDXF: URL { fixtures.appendingPathComponent("Drawing/plate.dxf") }
    static var plateDWG: URL { fixtures.appendingPathComponent("DWG/plate.dwg") }

    /// Writes bytes to a file with the given name in a fresh temporary directory.
    static func temporaryFile(_ name: String, _ data: Data) throws -> URL {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("drawing-loader-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let url = directory.appendingPathComponent(name)
        try data.write(to: url)
        return url
    }

    /// The lines and circles of a drawing as comparable strings, in any order.
    static func geometry(_ drawing: DXF.Drawing) -> [String] {
        func f(_ v: Double) -> String { String(format: "%.4f", v) }
        var out: [String] = []
        for entity in drawing.entities {
            switch entity {
            case .line(let a, let b, _, _):
                let ends = [[f(a.x), f(a.y)], [f(b.x), f(b.y)]].sorted {
                    $0.lexicographicallyPrecedes($1)
                }
                out.append("line \(ends)")
            case .circle(let c, let r, _, _):
                out.append("circle \(f(c.x)) \(f(c.y)) \(f(r))")
            default:
                break
            }
        }
        return out.sorted()
    }

    // MARK: format

    @Test("the format comes from the bytes, not the extension")
    func sniffing() throws {
        let dxf = try Data(contentsOf: Self.plateDXF)
        #expect(DrawingFormat.sniff(dxf) == .dxf)
        #expect(DrawingFormat.sniff(dxf, fileExtension: "dwg") == .dxf)
        #expect(DrawingFormat.sniff(try Data(contentsOf: Self.plateDWG)) == .dwg)
        #expect(DrawingFormat.sniff(JWWFixture.plate(), fileExtension: "dxf") == .jww)
        #expect(DrawingFormat.sniff(Data("not a drawing".utf8)) == nil)
        #expect(DrawingFormat.sniff(Data("not a drawing".utf8), fileExtension: "DXF") == .dxf)
    }

    @Test("an unrecognised file is an error")
    func unrecognised() throws {
        let url = try Self.temporaryFile("notes.txt", Data("hello".utf8))
        #expect(throws: DrawingLoader.LoadError.self) { try DrawingLoader.read(from: url) }
    }

    // MARK: DXF

    @Test("a DXF is read with its source record")
    func dxfSource() throws {
        let result = try DrawingLoader.read(from: Self.plateDXF)
        #expect(result.source.fileName == "plate.dxf")
        #expect(result.source.format == .dxf)
        #expect(result.source.version == "AC1032")
        #if canImport(CryptoKit)
            let expected = SHA256.hash(data: try Data(contentsOf: Self.plateDXF))
                .map { String(format: "%02x", $0) }.joined()
            #expect(result.source.sha256 == expected)
        #endif
        #expect(result.drawing.entities.count == 5)
        #expect(result.drawing.insUnits == 4)
        #expect(result.drawing.identities.map(\.id) == ["31", "32", "33", "34", "35"])
        #expect(result.warnings.isEmpty)
    }

    // MARK: the reader's release

    @Test("a DWG's source record says which release of SwiftDWG read it, whatever its name")
    func dwgReaderVersion() throws {
        let misnamed = try Self.temporaryFile("plate.dxf", Data(contentsOf: Self.plateDWG))
        for url in [Self.plateDWG, misnamed] {
            let result = try DrawingLoader.read(from: url)
            #expect(result.source.format == .dwg)
            #expect(result.source.readerVersion == DWG.readerVersion)
            let recovered = try DrawingLoader.read(
                from: url, options: .init(recoversDimensions: true))
            #expect(recovered.source == result.source)
        }
    }

    @Test("a DXF, a JWW and a PDF state no reader release, since their readers state none")
    func noReaderVersion() throws {
        let urls = [
            Self.plateDXF,
            try Self.temporaryFile("plate.dwg", Data(contentsOf: Self.plateDXF)),
            try Self.temporaryFile("plate.jww", JWWFixture.plate()),
            Self.fixtures.appendingPathComponent("Drawing/bracket.pdf"),
        ]
        var formats: [DrawingFormat] = []
        for url in urls {
            let source = try DrawingLoader.read(from: url).source
            formats.append(source.format)
            #expect(source.readerVersion == nil, "\(url.lastPathComponent)")
        }
        #expect(formats == [.dxf, .dxf, .jww, .pdf])
    }

    // MARK: JWW

    @Test("a JWW is read into the same model")
    func jwwSource() throws {
        let url = try Self.temporaryFile("plate.jww", JWWFixture.plate())
        let result = try DrawingLoader.read(from: url)
        #expect(result.source.format == .jww && result.source.version == "700")
        #expect(result.drawing.entities.count == 5)
        #expect(result.drawing.counts.line == 4 && result.drawing.counts.circle == 1)
        // SwiftJWW's DXF text declares millimetres, which is what Jw_cad draws in, so there is a
        // unit and nothing to tell a consumer about it (#90).
        #expect(result.drawing.insUnits == 4)
        #expect(!result.warnings.contains { $0.kind == .unitsNotDeclared })
    }

    @Test("a JWW's Japanese line type name arrives as Unicode, on the table and on its entity")
    func jwwJapaneseLineTypeName() throws {
        var b = JWWFixture.Builder()
        // `1点鎖線A` in CP932, the name of SXF slot 17, which is line type number 47.
        b.header(lineTypeNames: [17: [0x31, 0x93, 0x5F, 0x8D, 0xBD, 0x90, 0xFC, 0x41]])
        b.u16(1)
        b.objectTag("CDataSen")
        b.base(penStyle: 47, layer: 0)
        for value in [0.0, 0.0, 10.0, 0.0] { b.f64(value) }
        let result = try DrawingLoader.read(
            from: try Self.temporaryFile("chain-line.jww", b.d))
        #expect(result.drawing.lineTypes.contains { $0.name == "1点鎖線A" })
        #expect(result.drawing.lineTypeName(ofEntityAt: 0) == "1点鎖線A")
        #expect(!result.warnings.contains { $0.kind == .undecodedText })
    }

    @Test("a JWW string with a byte that is not CP932 is warned of, and keeps its other characters")
    func jwwUndecodedText() throws {
        var b = JWWFixture.Builder()
        b.header()
        b.u16(1)
        b.objectTag("CDataMoji")
        b.base(layer: 0)
        for value in [0.0, 0.0, 0.0, 0.0] { b.f64(value) }
        b.u32(0)
        for value in [2.0, 2.0, 0.0, 0.0] { b.f64(value) }
        b.emptyStr()
        // `寸法` in CP932, then a lead byte with nothing after it.
        b.rawStr([0x90, 0xA1, 0x96, 0x40, 0x90])
        let result = try DrawingLoader.read(from: try Self.temporaryFile("cut-text.jww", b.d))
        let warning = try #require(result.warnings.first { $0.kind == .undecodedText })
        #expect(warning.count == 1)
        let texts = result.drawing.entities.compactMap { entity -> String? in
            if case .text(_, _, _, let string, _, _) = entity { return string }
            return nil
        }
        #expect(texts == ["寸法\u{FFFD}"])
    }

    @Test("a JWW's source version is the JWW's, not the $ACADVER of the DXF text it was read as")
    func jwwSourceVersion() throws {
        for version in [351, 700] {
            let url = try Self.temporaryFile(
                "empty-\(version).jww", JWWFixture.drawing([], version: version))
            let result = try DrawingLoader.read(from: url)
            #expect(result.source.format == .jww)
            #expect(result.source.version == String(version))
            // SwiftJWW's writer declares a DXF release in its header: the version of the DXF
            // text, which says nothing of the JWW's.
            #expect(result.drawing.version == "AC1021")
        }
    }

    @Test("every JWW declares its length unit, so none has the units warning, on any path")
    func jwwDeclaresItsUnit() async throws {
        let files: [(String, Data)] = [
            ("plate.jww", JWWFixture.plate()),
            ("dimensioned.jww", JWWFixture.dimensionedPlate()),
            ("chain.jww", JWWFixture.chainedDimensions()),
            ("turned.jww", JWWFixture.turnedDimensions()),
            ("mixed.jww", JWWFixture.mixedScales()),
            ("unstated.jww", JWWFixture.unstatedScale()),
            ("unstated-beside.jww", JWWFixture.scaledBesideUnstated()),
            ("stored.jww", JWWFixture.storedDimension()),
            ("old.jww", JWWFixture.storedDimension(version: 351)),
            ("block.jww", JWWFixture.blockAtScale()),
            ("solid.jww", JWWFixture.solidFill()),
            ("solid-block.jww", JWWFixture.solidInBlock()),
            ("empty.jww", JWWFixture.drawing([])),
        ]
        for (name, data) in files {
            let url = try Self.temporaryFile(name, data)
            let result = try DrawingLoader.read(from: url)
            #expect(result.drawing.insUnits == 4, "\(name)")
            #expect(!result.warnings.contains { $0.kind == .unitsNotDeclared }, "\(name)")
            for expanded in [true, false] {
                let again = try DrawingLoader.read(
                    from: url, options: .init(expandBlocks: expanded))
                #expect(!again.warnings.contains { $0.kind == .unitsNotDeclared }, "\(name)")
            }
            let shapes = try await ShapeLoader.load(from: url, format: .jww)
            #expect(!shapes.warnings.contains { $0.kind == .unitsNotDeclared }, "\(name)")
        }
    }

    @Test("a JWW's contours are in millimetres as declared, not assumed")
    func jwwContoursAreNotAssumedMillimetres() throws {
        let url = try Self.temporaryFile("plate.jww", JWWFixture.plate())
        let drawing = try DrawingLoader.read(from: url).drawing
        let contours = DXFLoader.contourFaces(of: drawing)
        // The plate is one outline with a hole, so there is something to unit-convert.
        #expect(contours.faces.count == 1)
        // A file with no unit is taken as millimetres too, so these two do not tell a declared
        // unit from an assumed one: the warning does.
        #expect(contours.unit == .millimetre && contours.unitScale == 1)
        #expect(
            !contours.warnings.contains {
                if case .unitlessAssumed = $0 { true } else { false }
            })
        #expect(contours.warnings.isEmpty)
    }

    // MARK: the same plate from three formats

    @Test("the same plate from a DXF and a JWW has the same entities")
    func dxfAndJWW() throws {
        let dxf = try DrawingLoader.read(from: Self.plateDXF)
        let jww = try DrawingLoader.read(
            from: try Self.temporaryFile("plate.jww", JWWFixture.plate()))
        #expect(Self.geometry(dxf.drawing) == Self.geometry(jww.drawing))
        #expect(Self.geometry(dxf.drawing).count == 5)
    }

    @Test("the same plate from a DXF, a DWG and a JWW has the same entities")
    func dxfDWGAndJWW() throws {
        let dxf = try DrawingLoader.read(from: Self.plateDXF)
        let dwg = try DrawingLoader.read(from: Self.plateDWG)
        let jww = try DrawingLoader.read(
            from: try Self.temporaryFile("plate.jww", JWWFixture.plate()))
        #expect(dwg.source.format == .dwg && dwg.source.version == "AC1032")
        #expect(Self.geometry(dwg.drawing) == Self.geometry(dxf.drawing))
        #expect(Self.geometry(jww.drawing) == Self.geometry(dwg.drawing))
        // The DWG also carries the three dimensions the JWW cannot.
        #expect(dwg.drawing.counts.dimension == 3)
    }

    @Test("a DWG keeps its handles, so the same entity has the same identity")
    func dwgHandles() throws {
        let first = try DrawingLoader.read(from: Self.plateDWG)
        let second = try DrawingLoader.read(from: Self.plateDWG)
        #expect(first.drawing.identities == second.drawing.identities)
        #expect(first.drawing.identities.allSatisfy { $0.handle != nil })
        let dxf = try DrawingLoader.read(from: Self.plateDXF)
        #expect(first.drawing.identities.prefix(5) == dxf.drawing.identities.prefix(5))
    }

    // MARK: DWG written by AutoCAD

    static func autocad(_ name: String) -> URL {
        fixtures.appendingPathComponent("DWG/autocad/\(name)")
    }

    @Test("a DWG written by AutoCAD 2025 (AC1027) reads with its handles and its dimension")
    func autocadLinesAndDimension() throws {
        let result = try DrawingLoader.read(
            from: Self.autocad("dimassoc-perpendicular.dwg"))
        #expect(result.source.format == .dwg && result.source.version == "AC1027")

        // Two lines and a linear dimension, with the handles AutoCAD gave them.
        let drawing = result.drawing
        #expect(drawing.entities.count == 3)
        #expect(drawing.identities.map(\.id) == ["2C1", "2C2", "2C3"])
        if case .line(let a, let b, _, _) = drawing.entities[0] {
            #expect(a == DXF.Point(0, 0) && b == DXF.Point(100, 0))
        } else {
            Issue.record("entity 0 is not a line")
        }
        if case .line(let a, let b, _, _) = drawing.entities[1] {
            #expect(a == DXF.Point(0, 50) && b == DXF.Point(100, 80))
        } else {
            Issue.record("entity 1 is not a line")
        }
        if case .dimension(let dimension) = drawing.entities[2] {
            #expect(dimension.kind == .linear)
            // Written from 100,0 to 91.74,77.52 with the dimension line at x = 150, so
            // vertical: the value is the difference in y.
            #expect(dimension.defPoint2 == DXF.Point(100, 0))
            if let p = dimension.defPoint3 {
                #expect(abs(p.x - 91.74) < 1e-9 && abs(p.y - 77.52) < 1e-9)
            } else {
                Issue.record("the dimension has no third definition point")
            }
            #expect(dimension.rotation == 90)
            if let value = dimension.computedMeasurement {
                #expect(abs(value - 77.52) < 1e-9)
            } else {
                Issue.record("the dimension has no computed measurement")
            }
        } else {
            Issue.record("entity 2 is not a dimension")
        }
    }

    @Test("a DWG written by AutoCAD 2025 (AC1032) keeps its anonymous block names")
    func autocadAnonymousBlocks() throws {
        let result = try DrawingLoader.read(from: Self.autocad("anonymous-names.dwg"))
        #expect(result.source.format == .dwg && result.source.version == "AC1032")
        #expect(
            result.drawing.references.map(\.name)
                == ["NamedBefore", "*U2", "NamedBetween", "*U4", "*U5"])
        #expect(!result.warnings.contains { $0.kind == .missingBlock })
        #expect(!result.warnings.contains { $0.kind == .blockCycle })
    }

    @Test("a DWG and the DXF AutoCAD wrote from the same drawing agree on the tables")
    func autocadDWGAgreesWithItsDXF() throws {
        let dwg = try DrawingLoader.read(from: Self.autocad("point_object_id.dwg"))
        let dxf = try DrawingLoader.read(from: Self.autocad("point_object_id.dxf"))
        #expect(dwg.source.version == "AC1032" && dxf.source.version == "AC1032")
        #expect(dwg.drawing.entities.isEmpty && dxf.drawing.entities.isEmpty)

        func lineTypes(_ drawing: DXF.Drawing) -> [String] {
            drawing.lineTypes.map { "\($0.name)#\($0.handle ?? "-")" }.sorted()
        }
        func dimensionStyles(_ drawing: DXF.Drawing) -> [String] {
            drawing.dimensionStyles.map { "\($0.name)#\($0.handle ?? "-")" }.sorted()
        }
        #expect(!lineTypes(dxf.drawing).isEmpty)
        #expect(lineTypes(dwg.drawing) == lineTypes(dxf.drawing))
        #expect(!dimensionStyles(dxf.drawing).isEmpty)
        #expect(dimensionStyles(dwg.drawing) == dimensionStyles(dxf.drawing))
        func layers(_ drawing: DXF.Drawing) -> [String] {
            drawing.layers.map { "\($0.name)#\($0.handle ?? "-")" }.sorted()
        }
        #expect(!layers(dxf.drawing).isEmpty)
        #expect(layers(dwg.drawing) == layers(dxf.drawing))
        #expect(
            dwg.drawing.blocks.map(\.name).sorted() == dxf.drawing.blocks.map(\.name).sorted())
        #expect(dwg.drawing.insUnits == dxf.drawing.insUnits)
        #expect(dwg.drawing.extMin == dxf.drawing.extMin)
        #expect(dwg.drawing.extMax == dxf.drawing.extMax)
        // Nothing was lost in reading the DWG that the DXF did not also lack.
        #expect(dwg.warnings.map(\.kind) == dxf.warnings.map(\.kind))
    }

    // MARK: warnings

    @Test("skipped entities are reported by type and layer, and hatches and leaders are not lost")
    func skippedWarnings() throws {
        let dxf = """
            0
            SECTION
            2
            HEADER
            9
            $INSUNITS
            70
            4
            0
            ENDSEC
            0
            SECTION
            2
            ENTITIES
            0
            MLINE
            8
            FILL
            10
            0
            20
            0
            0
            MLINE
            8
            FILL
            10
            1
            20
            1
            0
            HATCH
            8
            H
            2
            SOLID
            70
            1
            91
            0
            0
            LINE
            8
            0
            10
            0
            20
            0
            11
            1
            21
            1
            0
            ENDSEC
            0
            EOF
            """
        let url = try Self.temporaryFile("mixed.dxf", Data(dxf.utf8))
        let result = try DrawingLoader.read(from: url)
        let skipped = result.warnings.filter { $0.kind == .skippedEntities }
        #expect(skipped.count == 1)
        // MLINE is a type SwiftDXF does not model; SOLID was one until SwiftDXF 0.6.0 (#91).
        #expect(skipped.first?.type == "MLINE" && skipped.first?.layer == "FILL")
        #expect(skipped.first?.count == 2)
        let hatchCount = result.drawing.entities.filter {
            if case .hatch = $0 { return true } else { return false }
        }.count
        #expect(hatchCount == 1)
        #expect(!result.warnings.contains { $0.type == "HATCH" })
        #expect(!result.warnings.contains { $0.kind == .unitsNotDeclared })
    }

    @Test("a solid, a wipeout, a 3D face and a tolerance are entities, so nothing is left out")
    func entitiesSwiftDXF06Reads() throws {
        // SwiftDXF 0.5 counted all four as skipped. From 0.6.0 they are in the drawing, and
        // DrawingLoader returns the drawing, so it has nothing to warn about; the shapes path does,
        // as it makes no edge of them (ShapeNoEdgeWarningTests).
        let lines = [
            "0", "SECTION", "2", "HEADER", "9", "$INSUNITS", "70", "4", "0", "ENDSEC",
            "0", "SECTION", "2", "ENTITIES",
            "0", "SOLID", "8", "FILL", "10", "0", "20", "0", "11", "1", "21", "0",
            "12", "1", "22", "1", "13", "0", "23", "1",
            "0", "WIPEOUT", "8", "MASK", "10", "0", "20", "0", "30", "0",
            "11", "1", "21", "0", "31", "0", "12", "0", "22", "1", "32", "0",
            "13", "1", "23", "1",
            "0", "3DFACE", "8", "FACE", "10", "0", "20", "0", "30", "0",
            "11", "1", "21", "0", "31", "0", "12", "1", "22", "1", "32", "1",
            "0", "TOLERANCE", "8", "GDT", "10", "0", "20", "0", "30", "0", "1", "%%v0.1%%v|A",
            "0", "ENDSEC", "0", "EOF",
        ].joined(separator: "\n")
        let url = try Self.temporaryFile("modelled.dxf", Data(lines.utf8))
        let result = try DrawingLoader.read(from: url)
        var kinds: [String] = []
        for entity in result.drawing.entities {
            switch entity {
            case .solid: kinds.append("solid")
            case .wipeout: kinds.append("wipeout")
            case .face3D: kinds.append("face3D")
            case .tolerance: kinds.append("tolerance")
            default: kinds.append("other")
            }
        }
        #expect(kinds == ["solid", "wipeout", "face3D", "tolerance"])
        #expect(result.drawing.skipped.isEmpty)
        #expect(result.warnings.isEmpty, "\(result.warnings)")
    }

    @Test(
        "an old file's SOLID has its elevation as the z of a corner that has none (SwiftDXF 0.7.0)")
    func solidElevationOfAnOldFile() throws {
        // A triangle with elevation 2.5 and no z. SwiftDXF 0.7.0 reads a file of R12 or earlier,
        // and one with no `$ACADVER`, as `ezdxf` does: a corner with no z takes the elevation. A
        // file of R2000 or later is read as before. SwiftDXF 0.6.1 gave 0 in all three.
        func zs(version: String?) throws -> [Double] {
            let header =
                version.map {
                    ["0", "SECTION", "2", "HEADER", "9", "$ACADVER", "1", $0, "0", "ENDSEC"]
                } ?? []
            let lines =
                header + [
                    "0", "SECTION", "2", "ENTITIES",
                    "0", "SOLID", "8", "FILL", "10", "0", "20", "0", "11", "1", "21", "0",
                    "12", "0", "22", "1", "38", "2.5",
                    "0", "ENDSEC", "0", "EOF",
                ]
            let url = try Self.temporaryFile(
                "elevation.dxf", Data(lines.joined(separator: "\n").utf8))
            let result = try DrawingLoader.read(from: url)
            for entity in result.drawing.entities {
                if case .solid(let solid) = entity { return solid.corners.map(\.z) }
            }
            Issue.record("no SOLID was read from \(version ?? "a file with no version")")
            return []
        }
        #expect(try zs(version: "AC1009") == [2.5, 2.5, 2.5])
        #expect(try zs(version: nil) == [2.5, 2.5, 2.5])
        #expect(try zs(version: "AC1015") == [0, 0, 0])
    }

    @Test("an extrusion not along z and a truncated expansion come through as warnings")
    func extrusionAndTruncationWarnings() throws {
        let lines = [
            "0", "SECTION", "2", "ENTITIES",
            "0", "CIRCLE", "8", "0", "10", "0", "20", "0", "40", "1",
            "210", "1", "220", "0", "230", "0",
            "0", "ENDSEC", "0", "EOF",
        ]
        let url = try Self.temporaryFile(
            "tilted.dxf", Data(lines.joined(separator: "\n").utf8))
        let result = try DrawingLoader.read(from: url)
        let tilted = result.warnings.filter { $0.kind == .extrusionNotApplied }
        #expect(tilted.count == 1)
        #expect(tilted.first?.type == "CIRCLE" && tilted.first?.count == 1)

        let truncated = DrawingLoader.warnings(
            for: DXF.Drawing(warnings: [.expansionTruncated(limit: 10)]), expandedBlocks: true)
        #expect(truncated.contains { $0.kind == .expansionTruncated })
    }

    @Test("block references are expanded by default, with the reference in each identity")
    func blocksExpanded() throws {
        let dxf = """
            0
            SECTION
            2
            HEADER
            9
            $INSUNITS
            70
            4
            0
            ENDSEC
            0
            SECTION
            2
            BLOCKS
            0
            BLOCK
            2
            TAG
            10
            0
            20
            0
            0
            LINE
            5
            C1
            8
            0
            10
            0
            20
            0
            11
            2
            21
            0
            0
            ENDBLK
            0
            ENDSEC
            0
            SECTION
            2
            ENTITIES
            0
            INSERT
            5
            A1
            8
            0
            2
            TAG
            10
            10
            20
            5
            0
            INSERT
            5
            A2
            8
            0
            2
            MISSING
            10
            0
            20
            0
            0
            ENDSEC
            0
            EOF
            """
        let url = try Self.temporaryFile("blocks.dxf", Data(dxf.utf8))
        let expanded = try DrawingLoader.read(from: url)
        #expect(expanded.drawing.entities.count == 1)
        #expect(expanded.drawing.identities.first?.id == "A1/C1")
        #expect(expanded.drawing.identities.first?.blocks == ["TAG"])
        #expect(expanded.warnings.contains { $0.kind == .missingBlock && $0.type == "MISSING" })

        let flat = try DrawingLoader.read(from: url, options: .init(expandBlocks: false))
        #expect(flat.drawing.entities.isEmpty)
        #expect(flat.warnings.contains { $0.kind == .skippedEntities && $0.type == "INSERT" })
    }

    @Test("an empty drawing is said to be empty")
    func emptyDrawing() throws {
        let url = try Self.temporaryFile(
            "empty.dxf", Data("0\nSECTION\n2\nENTITIES\n0\nENDSEC\n0\nEOF\n".utf8))
        let result = try DrawingLoader.read(from: url)
        #expect(result.warnings.contains { $0.kind == .emptyDrawing })
    }
}

import Foundation
import Testing

@testable import OCCTSwiftIO

/// What SwiftDWG could not read, and what it does not decode, as `DrawingWarning`s.
///
/// SwiftDWG hands a drawing to SwiftDXF as DXF text, and writes an entity it could not read as a
/// bare `UNREADABLE_<type>` record, so the mapping is tested on DXF text written the same way.
@Suite("Unreadable records")
struct DrawingUnreadableTests {

    /// A drawing with unreadable records in model space (one of them flagged as paper space), in a
    /// block that two `INSERT`s place, and in a block nothing inserts.
    static let dxf: String = [
        "0", "SECTION", "2", "BLOCKS",
        "0", "BLOCK", "2", "TAG", "10", "0", "20", "0",
        "0", "UNREADABLE_LINE", "5", "C1",
        "0", "ENDBLK",
        "0", "BLOCK", "2", "UNUSED", "10", "0", "20", "0",
        "0", "UNREADABLE_POLYLINE", "5", "C2",
        "0", "ENDBLK",
        "0", "ENDSEC",
        "0", "SECTION", "2", "ENTITIES",
        "0", "LINE", "8", "0", "10", "0", "20", "0", "11", "1", "21", "1",
        "0", "UNREADABLE_OBJECT", "5", "A1",
        "0", "UNREADABLE_OBJECT", "5", "A2",
        "0", "UNREADABLE_LAYER", "5", "54",
        "0", "UNREADABLE_LINE", "5", "A3", "67", "1",
        "0", "INSERT", "5", "A4", "8", "0", "2", "TAG", "10", "0", "20", "0",
        "0", "INSERT", "5", "A5", "8", "0", "2", "TAG", "10", "5", "20", "0",
        "0", "ENDSEC", "0", "EOF",
    ].joined(separator: "\n")

    static func warnings(_ options: DrawingLoader.Options = .init()) throws -> [DrawingWarning] {
        let url = try DrawingLoaderTests.temporaryFile("unreadable.dxf", Data(dxf.utf8))
        return try DrawingLoader.read(from: url, options: options).warnings
    }

    static func unreadable(_ warnings: [DrawingWarning], _ type: String) -> DrawingWarning? {
        warnings.first { $0.kind == .unreadable && $0.type == type }
    }

    @Test("what could not be read is one .unreadable warning per type, without the prefix")
    func perType() throws {
        let warnings = try Self.warnings()
        let types = warnings.filter { $0.kind == .unreadable }.compactMap(\.type)
        #expect(types == ["LAYER", "LINE", "OBJECT"])

        if let object = Self.unreadable(warnings, "OBJECT") {
            #expect(object.count == 2)
            #expect(object.layer == nil)
            #expect(object.message == "objects: 2 could not be read")
        } else {
            Issue.record("no warning for the unreadable objects")
        }
        if let layer = Self.unreadable(warnings, "LAYER") {
            #expect(layer.count == 1)
            #expect(layer.message == "LAYER table records: 1 could not be read")
        } else {
            Issue.record("no warning for the unreadable layer")
        }
    }

    @Test(
        "the message names what kind of record it was",
        arguments: [
            ("LTYPE", "LTYPE table records: 1 could not be read"),
            ("STYLE", "STYLE table records: 1 could not be read"),
            ("DIMSTYLE", "DIMSTYLE table records: 1 could not be read"),
            ("BLOCK_RECORD", "BLOCK_RECORD table records: 1 could not be read"),
            ("LWPOLYLINE", "LWPOLYLINE entities: 1 could not be read"),
        ])
    func messages(type: String, message: String) throws {
        let text = [
            "0", "SECTION", "2", "ENTITIES", "0", "UNREADABLE_\(type)", "5", "A1",
            "0", "ENDSEC", "0", "EOF",
        ].joined(separator: "\n")
        let url = try DrawingLoaderTests.temporaryFile("one.dxf", Data(text.utf8))
        let warnings = try DrawingLoader.read(from: url).warnings
        #expect(Self.unreadable(warnings, type)?.message == message)
    }

    @Test("an unreadable record is reported once: not as skipped, and not as paper space")
    func reportedOnce() throws {
        let warnings = try Self.warnings()
        #expect(!warnings.contains { $0.kind == .skippedEntities })
        #expect(!warnings.contains { $0.kind == .paperSpaceEntities })
        #expect(!warnings.contains { $0.type?.hasPrefix("UNREADABLE_") == true })
    }

    @Test("DWGLoader's warning lines follow the read options")
    func warningLinesFollowTheReadOptions() throws {
        func lines(_ options: DXF.ReadOptions) throws -> [String] {
            DWGLoader.warningLines(
                for: try DXF.read(text: Self.dxf, options: options), options: options)
        }
        // Paper space left out or kept makes no difference to what could not be read.
        for skip in [false, true] {
            #expect(
                try lines(.init(expandBlocks: true, skipPaperSpace: skip)) == [
                    "LAYER table records: 1 could not be read",
                    "LINE entities: 3 could not be read",
                    "objects: 2 could not be read",
                ])
        }
        // Left alone, the block definitions count too.
        let kept = try lines(.init(expandBlocks: false))
        #expect(kept.contains("LINE entities: 2 could not be read (1 in block definitions)"))
        #expect(kept.contains("POLYLINE entities: 1 could not be read (1 in block definitions)"))
    }

    @Test("an unreadable record in paper space is reported whether or not paper space is left out")
    func paperSpace() throws {
        let kept = try Self.warnings(.init(skipPaperSpace: false))
        let leftOut = try Self.warnings(.init(skipPaperSpace: true))
        // The paper-space LINE is one of the three, either way.
        #expect(Self.unreadable(kept, "LINE")?.count == 3)
        #expect(Self.unreadable(leftOut, "LINE")?.count == 3)
        #expect(
            kept.filter { $0.kind == .unreadable } == leftOut.filter { $0.kind == .unreadable })
        #expect(!leftOut.contains { $0.type?.hasPrefix("UNREADABLE_") == true })
    }

    @Test("with blocks expanded, an unreadable record of an inserted block counts for each insert")
    func expandedBlocks() throws {
        let warnings = try Self.warnings(.init(expandBlocks: true))
        // One in paper space, and one in the block TAG for each of the two INSERTs that expand it.
        // The block nothing inserts is not part of the drawing, and its POLYLINE is not counted.
        if let line = Self.unreadable(warnings, "LINE") {
            #expect(line.count == 3)
            #expect(!line.message.contains("block definitions"))
        } else {
            Issue.record("no warning for the unreadable lines")
        }
        #expect(Self.unreadable(warnings, "POLYLINE") == nil)
    }

    @Test("with blocks left alone, the block definitions are counted too")
    func unexpandedBlocks() throws {
        let warnings = try Self.warnings(.init(expandBlocks: false))
        if let line = Self.unreadable(warnings, "LINE") {
            #expect(line.count == 2)
            #expect(line.message == "LINE entities: 2 could not be read (1 in block definitions)")
        } else {
            Issue.record("no warning for the unreadable lines")
        }
        if let polyline = Self.unreadable(warnings, "POLYLINE") {
            #expect(polyline.count == 1)
            #expect(polyline.message.hasSuffix("(1 in block definitions)"))
        } else {
            Issue.record("no warning for the unreadable polyline")
        }
    }

    @Test("a DXF's skipped entities keep their layer")
    func layerOfSkippedEntities() throws {
        let skipped = [
            "0", "SECTION", "2", "ENTITIES",
            "0", "MLINE", "8", "FILL", "10", "0", "20", "0",
            "0", "MLINE", "8", "OTHER", "10", "0", "20", "0",
            "0", "ENDSEC", "0", "EOF",
        ].joined(separator: "\n")
        // MLINE is a type SwiftDXF does not model; SOLID was one until SwiftDXF 0.6.0 (#91).
        let url = try DrawingLoaderTests.temporaryFile("mlines.dxf", Data(skipped.utf8))
        let fromDXF = try DrawingLoader.read(from: url).warnings.filter {
            $0.kind == .skippedEntities
        }
        #expect(fromDXF.map(\.layer) == ["FILL", "OTHER"])
    }

    /// What SwiftDWG 0.3 writes for entities it does not decode.
    ///
    /// Each is `NOT_DECODED_<type>`, with the layer when it could read one (a viewport in paper
    /// space has the flag beside it) and nothing else for one it could not. A plain `MLINE` is a
    /// type it wrote as itself and SwiftDXF does not model.
    static let notDecoded: String = [
        "0", "SECTION", "2", "BLOCKS",
        "0", "BLOCK", "2", "TAG", "10", "0", "20", "0",
        "0", "NOT_DECODED_RAY", "5", "C1",
        "0", "ENDBLK",
        "0", "ENDSEC",
        "0", "SECTION", "2", "ENTITIES",
        "0", "LINE", "8", "0", "10", "0", "20", "0", "11", "1", "21", "1",
        "0", "NOT_DECODED_IMAGE", "5", "B1", "8", "Walls",
        "0", "NOT_DECODED_IMAGE", "5", "B2", "8", "Walls",
        "0", "NOT_DECODED_3DSOLID", "5", "B3",
        "0", "NOT_DECODED_VIEWPORT", "5", "B4", "8", "Sheet", "67", "1",
        "0", "MLINE", "5", "B5", "8", "Fill", "10", "0", "20", "0",
        "0", "UNREADABLE_IMAGE", "5", "B6", "8", "Walls",
        "0", "INSERT", "5", "B7", "8", "Plan", "2", "TAG", "10", "0", "20", "0",
        "0", "INSERT", "5", "B8", "8", "Plan", "2", "TAG", "10", "5", "20", "0",
        "0", "ENDSEC", "0", "EOF",
    ].joined(separator: "\n")

    static func notDecodedWarnings(_ options: DrawingLoader.Options = .init()) throws
        -> [DrawingWarning]
    {
        let url = try DrawingLoaderTests.temporaryFile("notdecoded.dxf", Data(notDecoded.utf8))
        return try DrawingLoader.read(from: url, options: options).warnings
    }

    @Test("an entity SwiftDWG does not decode is named by its type, on the layer it read")
    func notDecodedEntities() throws {
        let skipped = try Self.notDecodedWarnings().filter { $0.kind == .skippedEntities }
        // By type, then layer. The viewport is on its layer, and the solid, which had none to read,
        // is on layer 0 as SwiftDXF counts it. The RAY of the block is on the layer of each of the
        // two references that expand it.
        #expect(
            skipped.map { [$0.type ?? "", $0.layer ?? "", String($0.count)] } == [
                ["3DSOLID", "0", "1"], ["IMAGE", "Walls", "2"], ["MLINE", "Fill", "1"],
                ["RAY", "Plan", "2"], ["VIEWPORT", "Sheet", "1"],
            ])
        if let image = skipped.first(where: { $0.type == "IMAGE" }) {
            #expect(image.message == "2 IMAGE entities on layer Walls were not read")
        }
        // The prefix is SwiftDWG's: no warning has it, whatever kind it is.
        let all = try Self.notDecodedWarnings()
        #expect(!all.contains { $0.type?.contains("NOT_DECODED") == true })
        #expect(!all.contains { $0.message.contains("NOT_DECODED") })
    }

    @Test("a viewport in paper space is named VIEWPORT there too, and left out when asked")
    func notDecodedInPaperSpace() throws {
        for skip in [false, true] {
            let warnings = try Self.notDecodedWarnings(.init(skipPaperSpace: skip))
            let paper = warnings.filter { $0.kind == .paperSpaceEntities }
            #expect(paper.map(\.type) == ["VIEWPORT"], "skipPaperSpace \(skip)")
            #expect(paper.first?.count == 1)
            #expect(paper.first?.message == "1 VIEWPORT entities are in paper space")
            // Left out, it is not counted as skipped; kept, it is.
            let skipped = warnings.contains { $0.kind == .skippedEntities && $0.type == "VIEWPORT" }
            #expect(skipped == !skip, "skipPaperSpace \(skip)")
        }
    }

    @Test("what could not be read is still damage, beside what is not decoded")
    func notDecodedBesideUnreadable() throws {
        let warnings = try Self.notDecodedWarnings()
        let unreadable = warnings.filter { $0.kind == .unreadable }
        #expect(unreadable.map(\.type) == ["IMAGE"])
        #expect(unreadable.first?.count == 1)
        // An IMAGE that is not decoded and an IMAGE that cannot be read are two different things.
        #expect(
            warnings.first { $0.kind == .skippedEntities && $0.type == "IMAGE" }?.count == 2)
    }

    @Test("what is not decoded is never damage, with paper space left out or blocks left alone")
    func notDecodedIsNotDamageWhateverTheOptions() throws {
        for skip in [false, true] {
            for expand in [true, false] {
                let options = DrawingLoader.Options(expandBlocks: expand, skipPaperSpace: skip)
                let warnings = try Self.notDecodedWarnings(options)
                let unreadable = warnings.filter { $0.kind == .unreadable }
                let label = "skipPaperSpace \(skip), expandBlocks \(expand)"
                // Only the one IMAGE that was written as UNREADABLE_IMAGE is damage; the
                // viewport (in paper space), the RAY (in a block) and the others are not.
                #expect(unreadable.map(\.type) == ["IMAGE"], "\(label)")
                #expect(unreadable.first?.count == 1, "\(label)")
                let named = warnings.filter {
                    $0.message.contains("NOT_DECODED") || $0.type?.contains("NOT_DECODED") == true
                }
                #expect(named.isEmpty, "\(label)")
                // The RAY is in the block TAG. Expanded, it is on each reference's layer; left
                // alone it is in the block definition and in no warning, as for a DXF.
                let rays = warnings.filter { $0.kind == .skippedEntities && $0.type == "RAY" }
                #expect(rays.isEmpty == !expand, "\(label)")
            }
        }
    }

    @Test("a DWG written by AutoCAD has none skipped: its attribute definitions are on the blocks")
    func autocadDWGAttributeDefinitions() throws {
        let result = try DrawingLoader.read(
            from: DrawingLoaderTests.autocad("anonymous-names.dwg"))
        // Each of the five blocks holds one attribute definition. SwiftDXF 0.5 counted them as
        // skipped; 0.6.0 reads them onto the block (#91), so nothing is skipped here.
        #expect(result.drawing.skipped.isEmpty)
        #expect(result.drawing.blocks.flatMap(\.attributeDefinitions).count == 5)
        #expect(!result.warnings.contains { $0.kind == .skippedEntities || $0.kind == .unreadable })
    }
}

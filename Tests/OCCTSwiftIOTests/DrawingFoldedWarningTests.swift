import Foundation
import Testing

@testable import OCCTSwiftIO

/// The warnings for the values a DXF's or a DWG's dimension recovery could not explain: one for
/// each layer and reason, with a count (#110).
///
/// Which texts are values, and why each is unexplained, are SwiftDXF's decisions. These tests are
/// about how `DrawingLoader` says them.
@Suite("Unexplained dimension values, one warning for each layer and reason")
struct DrawingFoldedWarningTests {
    typealias Record = LooseDimensionDXF.Record

    static func read(_ records: [Record]) throws -> DrawingResult {
        try DrawingRecoveredDimensionsTests.read(records)
    }

    /// A ruled block with a number in each cell and no dimension: one column of cells 40 wide and
    /// 10 high from `y` up, and `values[i]` just above the bottom rule of cell `i`, at
    /// `(5, y + 10 * i + 1)`.
    static func titleBlock(_ values: [String], layer: String = "TITLE", y: Double = 0) -> [Record] {
        let top = y + 10 * Double(values.count)
        var records = [
            LooseDimensionDXF.line((0, y), (0, top), layer: layer),
            LooseDimensionDXF.line((40, y), (40, top), layer: layer),
        ]
        for row in 0...values.count {
            let rule = y + 10 * Double(row)
            records.append(LooseDimensionDXF.line((0, rule), (40, rule), layer: layer))
        }
        for (row, value) in values.enumerated() {
            records.append(
                LooseDimensionDXF.text(value, 5, y + 10 * Double(row) + 1, layer: layer))
        }
        return records
    }

    /// Thirty numbers of one digit, which SwiftDXF takes no scale from.
    static let thirty = (0..<30).map { String($0 % 9 + 1) }

    static func unexplained(_ result: DrawingResult) -> [DrawingWarning] {
        result.warnings.filter { $0.kind == .unexplainedDimensionValue }
    }

    @Test("a title block of thirty numbers and no dimensions is one warning, and every value")
    func titleBlockIsOneWarning() throws {
        let records = Self.titleBlock(Self.thirty)
        let result = try Self.read(records)
        #expect(DrawingRecoveredDimensionsTests.dimensions(result.drawing).isEmpty)
        #expect(result.rebuiltDimensions.isEmpty && result.inferredScales.isEmpty)
        #expect(
            result.warnings == [
                DrawingWarning(
                    kind: .unexplainedDimensionValue, type: "TEXT", layer: "TITLE", count: 30,
                    message: "30 dimension values on layer TITLE are on a layer group for which "
                        + "no scale was inferred, so they are kept as text")
            ])
        // The values are not folded: each is there, with its own place, in the drawing's order.
        let expected = Self.thirty.enumerated().map { row, value in
            DrawingResult.UnexplainedDimensionValue(
                text: value, position: DXF.Point(5, 10 * Double(row) + 1), layer: "TITLE")
        }
        #expect(result.unexplainedDimensionValues == expected)
    }

    @Test("one number beside a line and no dimensions is a warning that names it and its place")
    func oneNumberIsNamed() throws {
        let result = try Self.read(Self.titleBlock(["7"]))
        #expect(DrawingRecoveredDimensionsTests.dimensions(result.drawing).isEmpty)
        #expect(
            result.warnings == [
                DrawingWarning(
                    kind: .unexplainedDimensionValue, type: "TEXT", layer: "TITLE", count: 1,
                    message: "the dimension value 7 on layer TITLE at (5, 1) is on a layer group "
                        + "for which no scale was inferred, so it is kept as text")
            ])
        #expect(result.unexplainedDimensionValues.map(\.text) == ["7"])
    }

    @Test("each layer has its own warning, whatever order its values come in")
    func layersAreCountedApart() throws {
        // The values of the two layers alternate in the file: SHEET 1, TITLE 2, SHEET 3, ...
        let title = Self.titleBlock(["2", "4"], layer: "TITLE", y: 200)
        let sheet = Self.titleBlock(["1", "3", "5"], layer: "SHEET")
        let records =
            Array(title.dropLast(2)) + Array(sheet.dropLast(3)) + [
                sheet[sheet.count - 3], title[title.count - 2], sheet[sheet.count - 2],
                title[title.count - 1], sheet[sheet.count - 1],
            ]
        let result = try Self.read(records)
        #expect(result.unexplainedDimensionValues.map(\.text) == ["1", "2", "3", "4", "5"])
        let warnings = Self.unexplained(result)
        // In the order of each layer's first value.
        #expect(warnings.map(\.layer) == ["SHEET", "TITLE"])
        #expect(warnings.map(\.count) == [3, 2])
        #expect(warnings.first?.message.hasPrefix("3 dimension values on layer SHEET ") == true)
        #expect(warnings.last?.message.hasPrefix("2 dimension values on layer TITLE ") == true)
        #expect(result.warnings.count == 2)
    }

    @Test("a layer with one value is not told its layer group has too few to infer a scale")
    func layersOfOneGroup() throws {
        // `0-1` and `0-2` are layers of Jw_cad's group 0, which SwiftDXF gives one scale or none.
        // The group has thirty-one values, though `0-1` has only one of them.
        let result = try Self.read(
            Self.titleBlock(["7"], layer: "0-1")
                + Self.titleBlock(Self.thirty, layer: "0-2", y: 200))
        let warnings = Self.unexplained(result)
        #expect(warnings.map(\.layer) == ["0-1", "0-2"])
        #expect(warnings.map(\.count) == [1, 30])
        for warning in warnings {
            #expect(
                warning.message.contains("on a layer group for which no scale was inferred"),
                "\(warning.message)")
            #expect(!warning.message.contains("too few"), "\(warning.message)")
        }
    }

    /// A chain of three rebuilt dimensions on layer `0` with `copies` values of each kind SwiftDXF
    /// cannot rebuild beside it, and `copies` numbers in a block on layer `TITLE`, which has no
    /// scale. `%%d` is the degree sign.
    static func everyReason(copies: Int) -> [Record] {
        let beyond = ["559", "2x45", "1.2.3", "45%%d", "5m", "561", "3x50", "4.5.6", "30%%d", "3m"]
        var records = DrawingRecoveredDimensionsTests.chain()
        for (index, value) in beyond.prefix(5 * copies).enumerated() {
            records.append(LooseDimensionDXF.text(value, 80 + 20 * Double(index), -9.5))
        }
        return records + titleBlock(Array(["7", "8"].prefix(copies)), y: 200)
    }

    @Test("a layer with values unexplained for different reasons has a warning for each reason")
    func reasonsAreCountedApart() throws {
        let result = try Self.read(Self.everyReason(copies: 2))
        #expect(result.rebuiltDimensions.count == 3)
        #expect(result.unexplainedDimensionValues.count == 12)
        let warnings = Self.unexplained(result)
        #expect(warnings.map(\.layer) == ["0", "0", "0", "0", "0", "TITLE"])
        #expect(warnings.map(\.count) == [2, 2, 2, 2, 2, 2])
        #expect(
            warnings.map(\.message) == [
                "2 dimension values on layer 0 are not explained by any dimension line, circle or "
                    + "arc at the distance each states, so they are kept as text",
                "2 dimension values on layer 0 each state more than one number, so they are kept "
                    + "as text",
                "2 dimension values on layer 0 are numbers written in a way that is not read, so "
                    + "they are kept as text",
                "2 dimension values on layer 0 are angles, which are not rebuilt, so they are kept "
                    + "as text",
                "2 dimension values on layer 0 are in units other than millimetres, so they are "
                    + "kept as text",
                "2 dimension values on layer TITLE are on a layer group for which no scale was "
                    + "inferred, so they are kept as text",
            ])
        #expect(result.warnings.count == warnings.count)
    }

    @Test("a reason that only one value of a layer has is worded for that value")
    func oneOfEachReason() throws {
        let result = try Self.read(Self.everyReason(copies: 1))
        let warnings = Self.unexplained(result)
        #expect(warnings.map(\.count) == [1, 1, 1, 1, 1, 1])
        let ends = [
            "(80, -9.500) is not explained by any dimension line, circle or arc at the stated "
                + "distance, so it is kept as text",
            "(100, -9.500) states more than one number, so it is kept as text",
            "(120, -9.500) is a number written in a way that is not read, so it is kept as text",
            "(140, -9.500) is an angle, which is not rebuilt, so it is kept as text",
            "(160, -9.500) is in a unit other than millimetres, so it is kept as text",
            "(5, 201) is on a layer group for which no scale was inferred, so it is kept as text",
        ]
        #expect(warnings.count == ends.count)
        for (warning, end) in zip(warnings, ends) {
            #expect(warning.message.hasPrefix("the dimension value "), "\(warning.message)")
            #expect(warning.message.hasSuffix(end), "\(warning.message)")
        }
    }

    @Test("a JWW's warnings are one for each value, with the option or without")
    func jwwIsNotFolded() throws {
        // Two radius values on layer E with Jw_cad's dimension flags and nothing to explain them.
        let values: [JWWFixture.Item] = [("R5", 3.0), ("R7", 5.0)].map {
            JWWFixture.Item(shape: .text($0.0, at: (3, $0.1)), layer: 0xE, flags: 0x4110)
        }
        let url = try DrawingLoaderTests.temporaryFile(
            "radii.jww", JWWFixture.drawing(values, scales: [0: 10]))
        for options in [DrawingLoader.Options(), DrawingRecoveredDimensionsTests.recovering] {
            let result = try DrawingLoader.read(from: url, options: options)
            #expect(result.unexplainedDimensionValues.map(\.text) == ["R5", "R7"])
            let warnings = Self.unexplained(result)
            #expect(warnings.map(\.layer) == ["0-E", "0-E"])
            #expect(warnings.map(\.count) == [1, 1])
            #expect(warnings.first?.message.contains("R5") == true)
            #expect(warnings.last?.message.contains("R7") == true)
        }
    }
}

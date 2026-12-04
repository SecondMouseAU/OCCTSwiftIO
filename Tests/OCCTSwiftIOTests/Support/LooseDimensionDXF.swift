import Foundation

/// Hand-made DXF text of a drawing whose dimensions are loose pieces, as a converter leaves them:
/// a dimension line, extension lines and value texts.
///
/// Written for the tests of `DrawingLoader.Options.recoversDimensions` (#72). It carries no third
/// party drawing.
enum LooseDimensionDXF {
    /// The group-code pairs of one record, flattened: `["0", "LINE", "8", "0", ...]`.
    typealias Record = [String]

    static func line(_ a: (Double, Double), _ b: (Double, Double), layer: String = "0") -> Record {
        [
            "0", "LINE", "8", layer, "10", "\(a.0)", "20", "\(a.1)", "30", "0", "11", "\(b.0)",
            "21", "\(b.1)", "31", "0",
        ]
    }

    static func text(
        _ string: String, _ x: Double, _ y: Double, layer: String = "0", height: Double = 2.5
    ) -> Record {
        [
            "0", "TEXT", "8", layer, "10", "\(x)", "20", "\(y)", "30", "0", "40", "\(height)", "1",
            string, "50", "0",
        ]
    }

    /// A chain of horizontal dimensions along `y`: one dimension line, an extension line at each
    /// end of each span, and a value text over each span that states its length times `scale`.
    ///
    /// `lengths` are in drawn units, and `comma` writes a value of a thousand or more with a comma
    /// before its last three digits, as Jw_cad does. `unit` shrinks the texts and the extension
    /// lines, for a chain of short lengths.
    static func chain(
        scale: Double, lengths: [Double], from x0: Double = 0, y: Double = -10,
        layer: String = "0", comma: Bool = false, unit: Double = 1
    ) -> [Record] {
        var xs = [x0]
        for length in lengths { xs.append(xs.last! + length) }
        var records = [line((xs.first!, y), (xs.last!, y), layer: layer)]
        for x in xs { records.append(line((x, y + 10 * unit), (x, y - 2 * unit), layer: layer)) }
        for (index, length) in lengths.enumerated() {
            var string = String(format: "%.0f", length * scale)
            if comma, string.count > 3 {
                string.insert(",", at: string.index(string.endIndex, offsetBy: -3))
            }
            let width = Double(string.count) * 1.5 * unit
            records.append(
                text(
                    string, xs[index] + length / 2 - width / 2, y + 0.5 * unit, layer: layer,
                    height: 2.5 * unit))
        }
        return records
    }

    /// The DXF text of a drawing that declares millimetres and holds `records` in its entities.
    static func document(_ records: [Record]) -> String {
        let header = ["0", "SECTION", "2", "HEADER", "9", "$INSUNITS", "70", "4", "0", "ENDSEC"]
        let groups =
            header + ["0", "SECTION", "2", "ENTITIES"] + records.flatMap { $0 }
            + ["0", "ENDSEC", "0", "EOF"]
        return groups.joined(separator: "\n") + "\n"
    }
}

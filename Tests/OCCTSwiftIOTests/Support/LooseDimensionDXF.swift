import Foundation

/// Hand-made DXF text of a drawing whose dimensions are loose pieces, as a converter leaves them:
/// a dimension line, extension lines and value texts, or a circle or arc, a line and a value text
/// for a diameter or a radius.
///
/// Written for the tests of `DrawingLoader.Options.recoversDimensions` (#72, #111). It carries no
/// third party drawing.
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

    static func circle(
        _ x: Double, _ y: Double, radius: Double, layer: String = "0"
    ) -> Record {
        ["0", "CIRCLE", "8", layer, "10", "\(x)", "20", "\(y)", "30", "0", "40", "\(radius)"]
    }

    /// An arc counter-clockwise from `from` to `to`, in degrees.
    static func arc(
        _ x: Double, _ y: Double, radius: Double, from: Double, to: Double, layer: String = "0"
    ) -> Record {
        [
            "0", "ARC", "8", layer, "10", "\(x)", "20", "\(y)", "30", "0", "40", "\(radius)",
            "50", "\(from)", "51", "\(to)",
        ]
    }

    /// A diameter as a converter leaves it: the circle, a line across it and a value text that
    /// starts with the diameter symbol (`%%c`) and states the diameter times `scale`.
    ///
    /// The three records are in that order, so the circle is the first.
    static func diameter(
        at center: (Double, Double), radius: Double, scale: Double, layer: String = "0"
    ) -> [Record] {
        let value = String(format: "%.0f", 2 * radius * scale)
        return [
            circle(center.0, center.1, radius: radius, layer: layer),
            line((center.0 - radius, center.1), (center.0 + radius, center.1), layer: layer),
            text("%%c" + value, center.0 - 0.3 * radius, center.1 + 1, layer: layer),
        ]
    }

    /// A radius as a converter leaves it: the circle (or, with `arc`, an arc of a quarter turn
    /// that starts where the line ends), a line from its centre to its rim and a value text that
    /// starts with `R` and states the radius times `scale`.
    ///
    /// The three records are in that order, so the circle or arc is the first.
    static func radius(
        at center: (Double, Double), radius: Double, scale: Double, arc isArc: Bool = false,
        layer: String = "0"
    ) -> [Record] {
        let value = String(format: "%.0f", radius * scale)
        return [
            isArc
                ? arc(center.0, center.1, radius: radius, from: 0, to: 90, layer: layer)
                : circle(center.0, center.1, radius: radius, layer: layer),
            line(center, (center.0 + radius, center.1), layer: layer),
            text("R" + value, center.0 + 0.3 * radius, center.1 + 1, layer: layer),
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

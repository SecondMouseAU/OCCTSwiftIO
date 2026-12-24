import Foundation

/// Hand-made PDF bytes for the tests of the PDF route (#83).
///
/// Each page is a content stream, with a bitmap, a shading, Helvetica and optional content groups
/// to name. The pages are A4 landscape, 842 by 595 points, and the content is in points. It carries
/// no third party drawing.
struct PDFFixture {
    /// The content stream of each page.
    var pages: [String]
    /// The optional content groups: page content names the n-th `/oc<n>`, from 0.
    var layers: [(name: String, isOff: Bool)] = []
    /// Whether the default configuration says `/BaseState /OFF` and names the groups that are on
    /// in `/ON`, with no `/OFF` list, where it lists the groups that are off in `/OFF`.
    var baseStateOff = false

    static let width = 842.0
    static let height = 595.0

    /// A bitmap placed on the page.
    ///
    /// The default is the whole page, as a scan is.
    static func image(
        x: Double = 0, y: Double = 0, width: Double = width, height: Double = height
    ) -> String {
        "q \(width) 0 0 \(height) \(x) \(y) cm /Im1 Do Q"
    }

    /// A bitmap written into the content stream itself, over the whole page.
    static let inlineImage =
        "q \(width) 0 0 \(height) 0 0 cm BI /W 2 /H 1 /CS /G /BPC 8 /F /AHx ID 00FF> EI Q"

    static func line(_ a: (Double, Double), _ b: (Double, Double)) -> String {
        "\(a.0) \(a.1) m \(b.0) \(b.1) l S"
    }

    /// `content` stroked with a dash pattern: `on` points drawn, then `off` points skipped, from
    /// the start of each path (`[on off] 0 d`).
    ///
    /// The pattern is set inside `q` and `Q`, so what follows on the page is solid again.
    static func dashed(_ content: String, on: Double, off: Double) -> String {
        "q [\(on) \(off)] 0 d\n\(content)\nQ"
    }

    /// A circle of four Bezier curves, one for each quarter, as PDF writers draw one: a PDF has
    /// no circle operator.
    static func circle(center c: (Double, Double), radius r: Double) -> String {
        let k = 0.5522847498307936 * r
        return """
            \(c.0 + r) \(c.1) m
            \(c.0 + r) \(c.1 + k) \(c.0 + k) \(c.1 + r) \(c.0) \(c.1 + r) c
            \(c.0 - k) \(c.1 + r) \(c.0 - r) \(c.1 + k) \(c.0 - r) \(c.1) c
            \(c.0 - r) \(c.1 - k) \(c.0 - k) \(c.1 - r) \(c.0) \(c.1 - r) c
            \(c.0 + k) \(c.1 - r) \(c.0 + r) \(c.1 - k) \(c.0 + r) \(c.1) c S
            """
    }

    /// The upper half of that circle, in two Bezier curves.
    static func halfCircle(center c: (Double, Double), radius r: Double) -> String {
        let k = 0.5522847498307936 * r
        return """
            \(c.0 + r) \(c.1) m
            \(c.0 + r) \(c.1 + k) \(c.0 + k) \(c.1 + r) \(c.0) \(c.1 + r) c
            \(c.0 - k) \(c.1 + r) \(c.0 - r) \(c.1 + k) \(c.0 - r) \(c.1) c S
            """
    }

    /// An S-shaped curve in one Bezier curve, which is no part of a circle.
    static func sCurve(from a: (Double, Double), to b: (Double, Double)) -> String {
        let dx = b.0 - a.0
        return "\(a.0) \(a.1) m \(a.0 + dx / 3) \(a.1 + 60) \(a.0 + 2 * dx / 3) \(a.1 - 60) "
            + "\(b.0) \(b.1) c S"
    }

    /// A number as a content stream writes one: never with an exponent, which PDF has no syntax
    /// for and which Swift gives a `Double` nearer to zero than 0.0001.
    static func number(_ value: Double) -> String {
        abs(value) < 1e-4 ? String(format: "%.17f", value) : "\(value)"
    }

    /// A whole ellipse of four Bezier curves, one for each quarter from the end of the major axis
    /// and counter-clockwise: the circle of ``circle(center:radius:)`` scaled to the two semi-axes
    /// and turned by `rotation` degrees, as a writer draws an ellipse.
    static func ellipse(
        center c: (Double, Double), semiMajor a: Double, semiMinor b: Double, rotation: Double
    ) -> String {
        let k = 0.5522847498307936
        let (sine, cosine) = (sin(rotation * .pi / 180), cos(rotation * .pi / 180))
        func at(_ x: Double, _ y: Double) -> String {
            number(c.0 + a * x * cosine - b * y * sine) + " "
                + number(c.1 + a * x * sine + b * y * cosine)
        }
        return """
            \(at(1, 0)) m
            \(at(1, k)) \(at(k, 1)) \(at(0, 1)) c
            \(at(-k, 1)) \(at(-1, k)) \(at(-1, 0)) c
            \(at(-1, -k)) \(at(-k, -1)) \(at(0, -1)) c
            \(at(k, -1)) \(at(1, -k)) \(at(1, 0)) c S
            """
    }

    /// One Bezier curve of a path: its two handles and where it ends.
    ///
    /// It starts where the one before it ended.
    typealias Curve = (
        first: (Double, Double), second: (Double, Double), end: (Double, Double)
    )

    /// One open path of Bezier curves end to end, each a `c` operator.
    static func curves(from start: (Double, Double), _ curves: [Curve]) -> String {
        let operators = curves.map {
            "\($0.first.0) \($0.first.1) \($0.second.0) \($0.second.1) \($0.end.0) \($0.end.1) c"
        }
        return (["\(start.0) \(start.1) m"] + operators).joined(separator: "\n") + " S"
    }

    static func text(
        _ string: String, _ x: Double, _ y: Double, height: Double = 12, invisible: Bool = false
    ) -> String {
        "BT /F1 \(height) Tf \(invisible ? 3 : 0) Tr \(x) \(y) Td (\(string)) Tj ET"
    }

    func data() -> Data {
        // Objects: the catalog, the page tree, the font, the image and the shading, then a page and
        // its content for each page, then the optional content groups.
        let firstPage = 6
        let firstGroup = firstPage + 2 * pages.count
        let groups = layers.indices.map { "\(firstGroup + $0) 0 R" }
        let off = layers.indices.filter { layers[$0].isOff }.map { groups[$0] }
        let on = layers.indices.filter { !layers[$0].isOff }.map { groups[$0] }
        let configuration =
            baseStateOff
            ? "/BaseState /OFF /ON [\(on.joined(separator: " "))]"
            : "/OFF [\(off.joined(separator: " "))]"
        let properties = layers.indices.map { "/oc\($0) \(groups[$0])" }.joined(separator: " ")
        let kids = pages.indices.map { "\(firstPage + 2 * $0) 0 R" }.joined(separator: " ")
        let content = groups.joined(separator: " ")
        let optionalContent =
            layers.isEmpty
            ? ""
            : "/OCProperties << /OCGs [\(content)] /D << \(configuration) >> >>"
        var bodies = [
            "<< /Type /Catalog /Pages 2 0 R \(optionalContent) >>",
            "<< /Type /Pages /Kids [\(kids)] /Count \(pages.count) >>",
            "<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica /Encoding /WinAnsiEncoding >>",
            Self.stream(
                "/Type /XObject /Subtype /Image /Width 2 /Height 1 /ColorSpace /DeviceGray "
                    + "/BitsPerComponent 8 /Filter /ASCIIHexDecode", "00FF>"),
            "<< /ShadingType 2 /ColorSpace /DeviceGray /Coords [0 0 1 0] "
                + "/Function << /FunctionType 2 /Domain [0 1] /N 1 >> >>",
        ]
        for (index, page) in pages.enumerated() {
            bodies.append(
                "<< /Type /Page /Parent 2 0 R /MediaBox [0 0 \(Self.width) \(Self.height)] "
                    + "/Resources << /Font << /F1 3 0 R >> /XObject << /Im1 4 0 R >> "
                    + "/Shading << /Sh1 5 0 R >> /Properties << \(properties) >> >> "
                    + "/Contents \(firstPage + 2 * index + 1) 0 R >>")
            bodies.append(Self.stream("", page))
        }
        bodies += layers.map { "<< /Type /OCG /Name (\($0.name)) >>" }

        var out = Data("%PDF-1.7\n".utf8)
        var offsets: [Int] = []
        for (index, body) in bodies.enumerated() {
            offsets.append(out.count)
            out += Data("\(index + 1) 0 obj\n\(body)\nendobj\n".utf8)
        }
        let xref = out.count
        var table = "xref\n0 \(bodies.count + 1)\n0000000000 65535 f \n"
        for offset in offsets { table += String(format: "%010d 00000 n \n", offset) }
        table += "trailer\n<< /Size \(bodies.count + 1) /Root 1 0 R >>\nstartxref\n\(xref)\n%%EOF\n"
        out += Data(table.utf8)
        return out
    }

    private static func stream(_ dictionary: String, _ body: String) -> String {
        "<< \(dictionary) /Length \(body.utf8.count) >>\nstream\n\(body)\nendstream"
    }
}

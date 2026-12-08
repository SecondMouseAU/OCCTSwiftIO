// DrawingFormat.swift
// OCCTSwiftIO
//
// The 2D drawing formats `DrawingLoader` reads, told apart by what the file starts with.

import Foundation
import SwiftDWG

/// A 2D drawing file format.
///
/// A case is added in a minor release, so switch over it with a `default`: a `switch` without one
/// stops compiling when a case is added. The first added since v2.0.0 is ``pdf``.
public enum DrawingFormat: String, Sendable, Equatable, CaseIterable {
    /// AutoCAD Drawing Interchange Format, ASCII.
    case dxf
    /// AutoCAD native drawing, read by SwiftDWG.
    case dwg
    /// Jw_cad.
    case jww
    /// A vector PDF drawing, read by OCCTSwiftPDF.
    case pdf

    /// The format of a file, from its first bytes; `fileExtension` is consulted only when the
    /// bytes say nothing, so a DXF named `.dwg` is still read as a DXF.
    public static func sniff(_ data: Data, fileExtension: String? = nil) -> DrawingFormat? {
        if JWWSniffer.looksLikeJWW(data) { return .jww }
        if DWG.looksLikeDWG(data) { return .dwg }  // "AC" and four digits, whatever the release
        // Before the DXF test, which a small PDF can pass: `%%EOF` and a word such as HEADER.
        if data.starts(with: DrawingLoader.pdfHeader) { return .pdf }
        if DXFSniffer.looksLikeDXF(data) { return .dxf }
        switch fileExtension?.lowercased() {
        case "dxf": return .dxf
        case "dwg": return .dwg
        case "jww": return .jww
        case "pdf": return .pdf
        default: return nil
        }
    }
}

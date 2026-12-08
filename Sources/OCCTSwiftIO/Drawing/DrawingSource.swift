// DrawingSource.swift
// OCCTSwiftIO
//
// Where a drawing came from, in the same form for every format.

import Foundation

/// The record of one drawing read: the file, its bytes, its format and its version, the release of
/// the reader where the reader states one, and for a PDF the page.
public struct DrawingSource: Sendable, Equatable {
    /// The file's name, without its directory.
    public var fileName: String
    /// SHA-256 of the file's bytes, lowercase hex.
    ///
    /// Empty where CryptoKit is unavailable.
    public var sha256: String
    public var format: DrawingFormat
    /// The format's own version: `$ACADVER` for DXF (`AC1009`), the version code for DWG
    /// (`AC1032`), the file version for JWW (`700`), the header's version for PDF (`1.7`).
    public var version: String
    /// The page of a PDF that was read, from 1; `nil` for the other formats.
    public var page: Int?
    /// How many pages a PDF has; `nil` for the other formats.
    public var pageCount: Int?
    /// The release of the library that read the file, such as `0.3.0`; `nil` where that library
    /// states none.
    ///
    /// For a DWG it is SwiftDWG's `DWG.readerVersion`, the release the program was built with. It
    /// is `nil` for a DXF, a JWW and a PDF, whose readers (SwiftDXF, SwiftJWW and OCCTSwiftPDF)
    /// have no such constant. It is not the release of everything that shapes a result: a DWG is
    /// parsed by SwiftDXF too, whose release is not recorded, nor is this package's.
    public var readerVersion: String?

    public init(
        fileName: String, sha256: String, format: DrawingFormat, version: String, page: Int? = nil,
        pageCount: Int? = nil, readerVersion: String? = nil
    ) {
        self.fileName = fileName
        self.sha256 = sha256
        self.format = format
        self.version = version
        self.page = page
        self.pageCount = pageCount
        self.readerVersion = readerVersion
    }
}

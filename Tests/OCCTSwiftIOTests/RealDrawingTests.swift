import Foundation
import Testing

@testable import OCCTSwiftIO

/// The gate of the tests that read a real drawing (#113).
///
/// A file is there to read only if a read of it succeeds. Where macOS refuses a process access to
/// `~/Documents` the real drawings cannot be used to test this, so it is tested on files made here,
/// one of them made unreadable.
@Suite("Real-drawing gate")
struct RealDrawingTests {
    /// Runs `body` with a new directory that is removed afterwards, with any permission a test took
    /// off a file in it put back first so that it can be removed.
    private static func withDirectory<T>(_ body: (URL) throws -> T) throws -> T {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("RealDrawingTests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer {
            if let names = try? FileManager.default.contentsOfDirectory(atPath: directory.path) {
                for name in names {
                    try? FileManager.default.setAttributes(
                        [.posixPermissions: 0o644],
                        ofItemAtPath: directory.appendingPathComponent(name).path)
                }
            }
            try? FileManager.default.removeItem(at: directory)
        }
        return try body(directory)
    }

    @Test("a file that can be read is readable")
    func readableFile() throws {
        try Self.withDirectory { directory in
            let url = directory.appendingPathComponent("drawing.dxf")
            try Data("0\nSECTION\n".utf8).write(to: url)
            #expect(RealDrawing.isReadable(url))
        }
    }

    @Test("an empty file is readable, so a test that reads it fails on what it finds")
    func emptyFile() throws {
        try Self.withDirectory { directory in
            let url = directory.appendingPathComponent("empty.dxf")
            try Data().write(to: url)
            #expect(RealDrawing.isReadable(url))
        }
    }

    @Test("a file that is not there is not readable")
    func absentFile() throws {
        try Self.withDirectory { directory in
            #expect(!RealDrawing.isReadable(directory.appendingPathComponent("absent.dxf")))
        }
    }

    @Test("a directory is not a readable drawing")
    func directoryIsNotReadable() throws {
        try Self.withDirectory { directory in
            #expect(!RealDrawing.isReadable(directory))
        }
    }

    /// A file that is there by `fileExists(atPath:)` and cannot be read.
    ///
    /// `fileExists` is what the gate used to ask. This is the case of #113, made with a permission
    /// that a process can be refused by, since the refusal of `~/Documents` cannot be made in a
    /// test. Not run as root, which reads it.
    @Test(
        "a file that is there and cannot be opened is not readable",
        .enabled(if: getuid() != 0, "root reads a file whatever its permissions"))
    func presentButUnreadableFile() throws {
        try Self.withDirectory { directory in
            let url = directory.appendingPathComponent("refused.dxf")
            try Data("0\nSECTION\n".utf8).write(to: url)
            try FileManager.default.setAttributes(
                [.posixPermissions: 0o000], ofItemAtPath: url.path)
            #expect(FileManager.default.fileExists(atPath: url.path))
            #expect(!RealDrawing.isReadable(url))

            // Put back, the same file is readable: the gate follows the file and not the name.
            try FileManager.default.setAttributes(
                [.posixPermissions: 0o644], ofItemAtPath: url.path)
            #expect(RealDrawing.isReadable(url))
        }
    }

    @Test("the gate agrees with a read of each real drawing on this machine, whichever it is")
    func gateAgreesWithTheRead() {
        for name in ["2120.jww", "dd12.jww", "dd12.dxf"] {
            let url = JWWFullSizeTests.local(name)
            let canRead = (try? Data(contentsOf: url)) != nil
            #expect(JWWFullSizeTests.isLocal(name) == canRead, "\(name)")
        }
    }
}

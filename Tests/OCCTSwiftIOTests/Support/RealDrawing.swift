import Foundation

/// What the tests that read a real drawing, kept on the maintainer's machine and not in the
/// repository, ask before they read it (#113).
enum RealDrawing {
    /// Whether the file at `url` can be read: the file is there and a read of it succeeds.
    ///
    /// The tests that read a real drawing are skipped where this is `false`, and fail as any test
    /// does where it is `true`. `FileManager.fileExists(atPath:)` is not that question: where macOS
    /// refuses a process access to `~/Documents` it says `true` for a file the process cannot open,
    /// and every test then fails with `NSCocoaErrorDomain Code=257` for a cause that says nothing
    /// about the code. `FileManager.isReadableFile(atPath:)` says `true` there too, because it asks
    /// the file's permission bits (`access(2)`) and the refusal is not one of them. Only an open and
    /// a read of the file see it, so this does both, for one byte: an empty file is readable (a test
    /// that reads it then fails on what it finds, as it should), a directory is not.
    static func isReadable(_ url: URL) -> Bool {
        guard let handle = try? FileHandle(forReadingFrom: url) else { return false }
        defer { try? handle.close() }
        do {
            _ = try handle.read(upToCount: 1)
            return true
        } catch {
            return false
        }
    }
}

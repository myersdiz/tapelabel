import Foundation

/// Reads and writes the library file, never writing over one it couldn't read.
public struct LibraryFile: Sendable {
    public enum LoadResult: Equatable, Sendable {
        /// No file yet: a first launch.
        case empty
        case loaded(LabelLibrary)
        /// The file exists but couldn't be read. It was moved to `movedTo`, so saving starts a new file.
        /// If it couldn't be moved, `movedTo` is nil and the library must not be saved, or it would be overwritten.
        case unreadable(movedTo: URL?, reason: String)
    }

    public let url: URL

    public init(url: URL) { self.url = url }

    public func load(now: Date = Date()) -> LoadResult {
        let fm = FileManager.default
        guard fm.fileExists(atPath: url.path) else { return .empty }
        do {
            return .loaded(try JSONDecoder().decode(LabelLibrary.self, from: Data(contentsOf: url)))
        } catch {
            return .unreadable(movedTo: moveAside(now: now), reason: error.localizedDescription)
        }
    }

    /// Writes the library in one step, so a failed write leaves the previous file whole.
    public func save(_ library: LabelLibrary) throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try JSONEncoder().encode(library).write(to: url, options: .atomic)
    }

    /// Renames the file to `library.unreadable-<date>.json` next to it, adding a number if that's taken.
    private func moveAside(now: Date) -> URL? {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd-HHmmss"
        let base = url.deletingPathExtension().lastPathComponent + ".unreadable-" + f.string(from: now)
        let dir = url.deletingLastPathComponent()
        for n in 1...100 {
            let name = n == 1 ? base : "\(base)-\(n)"
            let dest = dir.appendingPathComponent(name).appendingPathExtension("json")
            guard !FileManager.default.fileExists(atPath: dest.path) else { continue }
            do {
                try FileManager.default.moveItem(at: url, to: dest)
                return dest
            } catch {
                return nil
            }
        }
        return nil
    }
}

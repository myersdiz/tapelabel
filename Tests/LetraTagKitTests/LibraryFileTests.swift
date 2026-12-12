import XCTest
@testable import LetraTagKit

final class LibraryFileTests: XCTestCase {
    private var dir: URL!
    private var file: LibraryFile!

    override func setUpWithError() throws {
        dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        file = LibraryFile(url: dir.appendingPathComponent("library.json"))
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: dir)
    }

    private var otherFiles: [String] {
        (try? FileManager.default.contentsOfDirectory(atPath: dir.path).filter { $0 != "library.json" }.sorted()) ?? []
    }

    func testNoFileStartsEmpty() {
        XCTAssertEqual(file.load(), .empty)
    }

    func testSavedLibraryLoadsBack() throws {
        let lib = LabelLibrary(saved: [LabelDesign(name: "Pantry", segments: [.text("Flour")])])
        try file.save(lib)
        XCTAssertEqual(file.load(), .loaded(lib))
    }

    func testUnreadableFileIsMovedAsideNotOverwritten() throws {
        let junk = Data("{ not a library".utf8)
        try junk.write(to: file.url)
        let now = Date(timeIntervalSinceReferenceDate: 788_000_000)

        guard case .unreadable(let movedTo?, _) = file.load(now: now) else { return XCTFail("expected the file to be moved aside") }
        XCTAssertEqual(try Data(contentsOf: movedTo), junk)
        XCTAssertTrue(movedTo.lastPathComponent.hasPrefix("library.unreadable-"))
        XCTAssertFalse(FileManager.default.fileExists(atPath: file.url.path))

        // Saving afterwards starts a new file and leaves the unreadable one alone.
        try file.save(LabelLibrary())
        XCTAssertEqual(try Data(contentsOf: movedTo), junk)
    }

    func testSecondUnreadableFileGetsItsOwnName() throws {
        let now = Date(timeIntervalSinceReferenceDate: 788_000_000)
        try Data("bad 1".utf8).write(to: file.url)
        _ = file.load(now: now)
        try Data("bad 2".utf8).write(to: file.url)
        _ = file.load(now: now)
        XCTAssertEqual(otherFiles.count, 2)
    }

    /// A library saved by today's app (December 2026). If a change to the model can't read it,
    /// people's labels would be lost on upgrade: make new fields optional or give them a default.
    func testTodaysFileFormatStillLoads() throws {
        let url = try XCTUnwrap(Bundle.module.url(forResource: "library-2026-12", withExtension: "json", subdirectory: "Fixtures"))
        let lib = try JSONDecoder().decode(LabelLibrary.self, from: Data(contentsOf: url))
        XCTAssertEqual(lib.saved.count, LabelDesign.templates.count + 1)
        XCTAssertEqual(lib.saved.map(\.displayName).first, "Name Tag")
        XCTAssertEqual(lib.saved.last?.displayName, "Garage")
        XCTAssertEqual(lib.history.count, 1)
    }
}

import XCTest
@testable import LetraTagKit

final class FontSizeTests: XCTestCase {
    func testPointsToDotsWithDefaultCalibration() {
        let r = RenderSettings()   // 7.87 columns/mm, stretch 2 → 3.935 rows/mm
        // 72 pt is one inch: 25.4 mm × 3.935 rows/mm.
        XCTAssertEqual(r.dots(fromPoints: 72), 99.949, accuracy: 0.001)
        XCTAssertEqual(r.dots(fromPoints: 14), 19.434, accuracy: 0.001)
    }

    func testConversionFollowsCalibration() {
        let r = RenderSettings(columnsPerMM: 8, stretch: 2)   // 4 rows/mm
        XCTAssertEqual(r.dots(fromPoints: 72), 101.6, accuracy: 0.0001)
    }

    func testRoundTripLeavesStoredSizeUnchanged() {
        let r = RenderSettings()
        for dots in [4.0, 12, 20, 40] {
            XCTAssertEqual(r.dots(fromPoints: r.points(fromDots: dots)), dots, accuracy: 1e-9)
        }
    }

    /// The size is still saved in head rows, so labels saved before the change load, and print, at the same size.
    func testSavedSizeStaysInHeadRows() throws {
        var seg = Segment.text("Pantry")
        seg.fontSize = 20
        let design = LabelDesign(name: "Pantry", segments: [seg])
        let json = String(decoding: try JSONEncoder().encode(design), as: UTF8.self)
        XCTAssertTrue(json.contains("\"fontSize\":20"), json)
        let loaded = try JSONDecoder().decode(LabelDesign.self, from: Data(json.utf8))
        XCTAssertEqual(loaded.segments[0].fontSize, 20)
    }
}

import XCTest
@testable import LetraTagKit

/// The Pointed, Edged and picture frame styles (issue #34).
final class FrameStyleTests: XCTestCase {
    private func render(_ frame: FrameStyle, text: String = "Kitchen") -> RenderResult {
        LabelRenderer.render(LabelDesign(name: "", segments: [.text(text)], frame: frame))
    }

    /// The first and last ink column in a row, or nil for a blank row.
    private func inkEnds(_ b: LabelBitmap, row: Int) -> (first: Int, last: Int)? {
        let cols = (0..<b.width).filter { b[$0, row] }
        return cols.isEmpty ? nil : (cols.first!, cols.last!)
    }

    func testNewStylesRenderCleanly() {
        for style in [FrameStyle.pointed, .edged, .train, .monorail, .hearts, .flowers, .alligator] {
            let result = render(style)
            XCTAssertTrue(result.warnings.isEmpty, "\(style): \(result.warnings)")
            XCTAssertNotEqual(result.bitmap, render(.none).bitmap, "\(style) should draw something")
        }
    }

    func testPointedEndsComeToAPoint() {
        let b = render(.pointed).bitmap
        let top = inkEnds(b, row: 0)!, middle = inkEnds(b, row: b.height / 2)!
        // The middle row reaches further out at both ends than the top edge.
        XCTAssertLessThan(middle.first, top.first - 4)
        XCTAssertGreaterThan(middle.last, top.last + 4)
    }

    func testEdgedEndsZigzag() {
        let b = render(.edged).bitmap
        // Down the left end, the outermost ink moves in and out several times.
        let firsts = (1..<(b.height - 1)).compactMap { inkEnds(b, row: $0)?.first }
        var turns = 0
        for i in 1..<(firsts.count - 1) where (firsts[i] - firsts[i - 1]) * (firsts[i + 1] - firsts[i]) < 0 { turns += 1 }
        XCTAssertGreaterThanOrEqual(turns, 3, "\(firsts)")
    }

    func testPictureFramesLeaveRoomForThePictures() {
        let box = render(.box).bitmap.width
        for style in FrameStyle.allCases.filter({ $0.endPictures != nil }) {
            XCTAssertGreaterThan(render(style).bitmap.width, box + 20, "\(style)")
        }
    }

    func testPictureFramesDrawLinesAlongTheTopAndBottom() {
        let b = render(.hearts).bitmap
        let mid = b.width / 2
        XCTAssertTrue((0..<3).contains { b[mid, $0] }, "top line")
        XCTAssertTrue(((b.height - 3)..<b.height).contains { b[mid, $0] }, "bottom line")
    }

    func testPictureFramesDiffer() {
        let pictures = FrameStyle.allCases.filter { $0.endPictures != nil }.map { render($0).bitmap }
        XCTAssertEqual(Set(pictures.map(\.pixels)).count, pictures.count)
    }

    func testTrainHasACarriageAtTheStartAndALocomotiveAtTheEnd() {
        // The two ends are different pictures, not one picture and its mirror image.
        let b = render(.train).bitmap
        let first = (0..<b.width).first { c in (0..<b.height).contains { b[c, $0] } }!
        let last = (0..<b.width).last { c in (0..<b.height).contains { b[c, $0] } }!
        var start: [Bool] = [], end: [Bool] = []
        for row in 0..<b.height {
            for i in 0..<30 { start.append(b[first + i, row]); end.append(b[last - i, row]) }
        }
        XCTAssertNotEqual(start, end)
    }

    // MARK: Train

    func testTrainRunsOnATrackAlongTheBottomOnly() {
        let b = render(.train).bitmap
        let span = inkSpan(b)
        // The track: one unbroken line under the engine, the text and the caboose.
        let bottom = (0..<b.width).map { b[$0, b.height - 1] }
        XCTAssertEqual(zip(bottom, [false] + bottom).filter { $0 && !$1 }.count, 1)
        XCTAssertEqual(bottom.firstIndex(of: true), span.lowerBound)
        XCTAssertEqual(bottom.lastIndex(of: true), span.upperBound)
        // No line along the top between the engine and the caboose.
        XCTAssertFalse(b[(span.lowerBound + span.upperBound) / 2, 0])
    }

    func testTrainHasWheelsOnTheTrack() {
        // Just above the track, the engine's wheels leave gaps between them.
        let b = render(.train).bitmap
        let span = inkSpan(b)
        let row = (span.lowerBound..<(span.lowerBound + 100)).map { b[$0, b.height - 3] }
        XCTAssertGreaterThanOrEqual(zip(row, [false] + row).filter { $0 && !$1 }.count, 3)
    }

    // MARK: Monorail

    func testMonorailHasACabAtEachEndFacingOutward() {
        // The same cab at both ends, the end one a mirror image.
        let b = render(.monorail).bitmap
        let span = inkSpan(b)
        var start: [Bool] = [], end: [Bool] = []
        for row in 0..<(b.height - 4) {
            for i in 0..<40 { start.append(b[span.lowerBound + i, row]); end.append(b[span.upperBound - i, row]) }
        }
        let differing = zip(start, end).filter { $0 != $1 }.count
        XCTAssertGreaterThan(start.filter { $0 }.count, 200, "a cab should be drawn")
        XCTAssertLessThan(differing, start.count / 20, "the end cab should mirror the start cab")
    }

    func testMonorailRidesABeamAlongTheBottom() {
        let b = render(.monorail).bitmap
        let span = inkSpan(b)
        // A beam several rows thick under the whole label, and no line along the top.
        for row in (b.height - 3)..<b.height {
            XCTAssertTrue(span.allSatisfy { b[$0, row] }, "row \(row) of the beam has a gap")
        }
        XCTAssertFalse(b[(span.lowerBound + span.upperBound) / 2, 0])
    }

    // MARK: Alligator

    /// The columns from the first ink to the last.
    private func inkSpan(_ b: LabelBitmap) -> ClosedRange<Int> {
        let cols = (0..<b.width).filter { c in (0..<b.height).contains { b[c, $0] } }
        return cols.first!...cols.last!
    }

    func testAlligatorHasAHeadAtTheStartAndATailAtTheEnd() {
        let b = render(.alligator).bitmap
        let span = inkSpan(b)
        var start: [Bool] = [], end: [Bool] = []
        for row in 0..<b.height {
            for i in 0..<30 { start.append(b[span.lowerBound + i, row]); end.append(b[span.upperBound - i, row]) }
        }
        XCTAssertNotEqual(start, end)
    }

    func testAlligatorMouthIsOpen() {
        // Somewhere near the snout, a column has jaw above and below with a gap between.
        let b = render(.alligator).bitmap
        let span = inkSpan(b)
        let open = (span.lowerBound..<(span.lowerBound + 30)).contains { col in
            let ink = (0..<b.height).map { b[col, $0] }
            guard let top = ink.firstIndex(of: true), let bottom = ink.lastIndex(of: true), bottom - top > 6 else { return false }
            return ink[top...bottom].filter { !$0 }.count >= 3
        }
        XCTAssertTrue(open)
    }

    func testAlligatorBellyRunsFromHeadToTail() {
        // The bottom line is the alligator's belly: one unbroken run of ink.
        let b = render(.alligator).bitmap
        let row = b.height - 1
        let ink = (0..<b.width).map { b[$0, row] }
        let runs = zip(ink, [false] + ink).filter { $0 && !$1 }.count
        XCTAssertEqual(runs, 1)
        XCTAssertGreaterThan(ink.filter { $0 }.count, b.width / 2)
    }

    func testSavedFramesStillLoad() throws {
        let json = #"{"name":"Old","segments":[],"frame":"rounded"}"#
        // Only the frame matters here; decode just that key through the enum.
        struct Frame: Decodable { var frame: FrameStyle }
        XCTAssertEqual(try JSONDecoder().decode(Frame.self, from: Data(json.utf8)).frame, .rounded)
        for style in FrameStyle.allCases {
            let data = try JSONEncoder().encode(style)
            XCTAssertEqual(try JSONDecoder().decode(FrameStyle.self, from: data), style)
        }
    }
}

import XCTest
@testable import LetraTagKit

final class ElementPositionTests: XCTestCase {
    private let settings = RenderSettings()   // 7.87 columns per mm

    /// Two spacers with a 2 mm margin and 1 mm spacing: widths are exact, so the columns can be worked out by hand.
    private func design(mirror: Bool = false) -> LabelDesign {
        var d = LabelDesign(name: "Spans", segments: [.spacer(10), .text(""), .spacer(5)])
        d.marginMM = 2
        d.segmentSpacingMM = 1
        d.frame = .none
        d.mirror = mirror
        return d
    }

    private func cols(_ mm: Double) -> Int { Int((mm * settings.columnsPerMM).rounded()) }

    func testReportsEachDrawnElementsColumns() {
        let d = design()
        let r = LabelRenderer.render(d, settings: settings)

        // The empty text Element draws nothing, so it has no position.
        XCTAssertEqual(r.elementColumns.map(\.id), [d.segments[0].id, d.segments[2].id])
        XCTAssertEqual(r.elementColumns[0].columns, cols(2)..<cols(12))
        XCTAssertEqual(r.elementColumns[1].columns, cols(13)..<cols(18))
        XCTAssertLessThanOrEqual(abs(r.bitmap.width - cols(20)), 1)
    }

    func testMirroredLabelReportsFlippedColumns() {
        let d = design(mirror: true)
        let r = LabelRenderer.render(d, settings: settings)
        let w = r.bitmap.width

        // Listed left to right as printed, so the last Element comes first.
        XCTAssertEqual(r.elementColumns.map(\.id), [d.segments[2].id, d.segments[0].id])
        XCTAssertEqual(r.elementColumns[1].columns, (w - cols(12))..<(w - cols(2)))
        XCTAssertEqual(r.elementColumns[0].columns, (w - cols(18))..<(w - cols(13)))
    }

    func testFindsTheElementAtAColumn() {
        let d = design()
        let r = LabelRenderer.render(d, settings: settings)

        XCTAssertEqual(r.element(atColumn: cols(5)), d.segments[0].id)
        XCTAssertEqual(r.element(atColumn: cols(15)), d.segments[2].id)
        XCTAssertNil(r.element(atColumn: cols(1)), "margin")
        XCTAssertNil(r.element(atColumn: cols(12.5)), "gap between Elements")
        XCTAssertNil(r.element(atColumn: r.bitmap.width + 10), "past the end")
    }
}

private extension Segment {
    static func spacer(_ mm: Double) -> Segment {
        var seg = Segment(type: .spacer); seg.widthMM = mm; return seg
    }
}

import AppKit
import XCTest
@testable import LetraTagKit

/// The symbols offered in the Symbol Element's grid (issue #35).
final class SymbolCatalogTests: XCTestCase {
    private var all: [String] { SymbolCatalog.categories.flatMap(\.symbols) }

    func testEverySymbolExists() {
        for name in all {
            XCTAssertNotNil(NSImage(systemSymbolName: name, accessibilityDescription: nil), name)
        }
    }

    func testNoSymbolIsListedTwice() {
        XCTAssertEqual(all.count, Set(all).count, "\(Dictionary(grouping: all, by: { $0 }).filter { $1.count > 1 }.keys)")
    }

    func testTheGridStillHasEverySymbolItHadBefore() {
        let before = [
            "star.fill", "heart.fill", "bolt.fill", "exclamationmark.triangle.fill", "checkmark.circle.fill", "xmark.octagon.fill",
            "house.fill", "phone.fill", "envelope.fill", "wifi", "cable.connector", "powerplug.fill",
            "lightbulb.fill", "flame.fill", "snowflake", "leaf.fill", "drop.fill", "sun.max.fill",
            "moon.fill", "cloud.fill", "gift.fill", "birthday.cake.fill", "cart.fill", "tag.fill",
            "folder.fill", "doc.fill", "book.fill", "paperclip", "scissors", "pencil",
            "wrench.and.screwdriver.fill", "hammer.fill", "key.fill", "lock.fill", "trash.fill", "archivebox.fill",
            "fork.knife", "cup.and.saucer.fill", "carrot.fill", "pills.fill", "cross.case.fill", "pawprint.fill",
            "music.note", "gamecontroller.fill", "tv.fill", "desktopcomputer", "printer.fill", "camera.fill",
            "car.fill", "bicycle", "airplane", "globe", "mappin", "flag.fill",
            // "recycle" was here, but it isn't an SF Symbol, so its button was blank. The recycling arrows replace it.
            "arrow.up", "arrow.down", "arrow.left", "arrow.right", "arrow.up.arrow.down", "arrow.3.trianglepath",
            "person.fill", "person.2.fill", "figure.child", "hand.thumbsup.fill", "face.smiling", "crown.fill",
        ]
        XCTAssertEqual(Set(before).subtracting(all), [])
    }

    func testTheGridHasDYMOsCommonSymbols() {
        // The SF Symbols that match pictures in DYMO's LetraTag symbol table, as listed in #35.
        let dymo = [
            "info.circle.fill", "hand.point.up.fill", "hand.point.left.fill", "hand.point.right.fill", "hand.thumbsdown.fill",
            "wineglass.fill", "megaphone.fill", "trophy.fill", "hourglass", "pin.fill", "keyboard", "computermouse.fill",
            "laptopcomputer", "opticaldisc.fill", "clock.fill", "calendar", "minus.circle.fill", "umbrella.fill", "figure.roll",
            "figure.stand", "figure.stand.dress", "truck.box.fill", "train.side.front.car", "motorcycle.fill", "sailboat.fill",
            "football.fill", "soccerball", "baseball.fill", "figure.golf", "figure.run", "figure.hockey", "figure.outdoor.cycle",
            "cat.fill", "dog.fill", "fish.fill", "movieclapper.fill", "doc.on.doc.fill", "cabinet.fill", "chart.xyaxis.line",
        ]
        XCTAssertEqual(Set(dymo).subtracting(all), [])
    }

    func testSearchMatchesNamesAndCategories() {
        XCTAssertTrue(SymbolCatalog.search("dog").flatMap(\.symbols).contains("dog.fill"))
        XCTAssertEqual(SymbolCatalog.search("animals").map(\.name), ["Animals"])
        XCTAssertTrue(SymbolCatalog.search("zzz-nothing").isEmpty)
        XCTAssertEqual(SymbolCatalog.search("  ").map(\.name), SymbolCatalog.categories.map(\.name))
    }

    func testSearchFindsSymbolsByEverydayWords() {
        let expected = ["wheelchair": "figure.roll", "fragile": "wineglass.fill", "no entry": "minus.circle.fill",
                        "flower": "camera.macro", "recycl": "arrow.3.trianglepath"]
        for (word, symbol) in expected {
            XCTAssertTrue(SymbolCatalog.search(word).flatMap(\.symbols).contains(symbol), word)
        }
    }

    func testEveryKeywordIsForASymbolInTheGrid() {
        XCTAssertEqual(Set(SymbolCatalog.keywords.keys).subtracting(all), [])
    }
}

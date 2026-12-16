import AppKit
import XCTest
@testable import LetraTagKit

/// The symbols offered in the Symbol Element's grid (issue #35).
final class SymbolCatalogTests: XCTestCase {
    private var all: [String] { SymbolCatalog.categories.flatMap(\.symbols) }

    func testEverySymbolExists() {
        for name in all {
            XCTAssertNotNil(SymbolCatalog.image(name), name)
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

/// Friendly names for symbols, shown in place of SF Symbol names.
final class SymbolNameTests: XCTestCase {
    private var all: [String] { SymbolCatalog.categories.flatMap(\.symbols) }

    func testEveryGridSymbolHasItsOwnFriendlyName() {
        let names = all.map(SymbolCatalog.friendlyName)
        for (symbol, name) in zip(all, names) {
            XCTAssertNotEqual(name, symbol)
            XCTAssertFalse(name.contains("."), "\(symbol) → \(name)")
            XCTAssertEqual(name.first.map { $0.isUppercase }, true, "\(symbol) → \(name)")
        }
        XCTAssertEqual(Set(names).count, names.count, "two grid symbols share a name")
    }

    func testChosenNames() {
        XCTAssertEqual(SymbolCatalog.friendlyName("figure.roll"), "Wheelchair")
        XCTAssertEqual(SymbolCatalog.friendlyName("camera.macro"), "Flower")
        XCTAssertEqual(SymbolCatalog.friendlyName("exclamationmark.triangle.fill"), "Warning")
    }

    func testOtherSymbolsGetATidiedName() {
        XCTAssertEqual(SymbolCatalog.friendlyName("square.and.arrow.up.fill"), "Square and arrow up")
        XCTAssertEqual(SymbolCatalog.friendlyName("bolt.horizontal"), "Bolt horizontal")
        XCTAssertEqual(SymbolCatalog.friendlyName(""), "")
    }

    func testSearchMatchesFriendlyNames() {
        XCTAssertTrue(SymbolCatalog.search("warning").flatMap(\.symbols).contains("exclamationmark.triangle.fill"))
    }

    func testElementsShowTheFriendlyName() {
        XCTAssertEqual(Segment.symbol("figure.roll").displaySummary, "Wheelchair")
        XCTAssertEqual(Segment.text("Hi").displaySummary, "Hi")
        // Saved-label matching still uses the exact symbol.
        XCTAssertEqual(Segment.symbol("figure.roll").summary, "figure.roll")
    }

    func testHalloweenSymbolsAreTapeLabelsOwn() {
        let halloween = ["tapelabel.ghost", "tapelabel.jackolantern", "tapelabel.skull", "tapelabel.bat", "tapelabel.spider",
                         "tapelabel.witchhat", "tapelabel.tombstone", "tapelabel.candy"]
        XCTAssertEqual(SymbolCatalog.search("halloween").flatMap(\.symbols), halloween)
        XCTAssertTrue(SymbolCatalog.bundled.isSuperset(of: halloween))
        let expected = ["boo": "tapelabel.ghost", "pumpkin": "tapelabel.jackolantern", "skeleton": "tapelabel.skull",
                        "vampire": "tapelabel.bat", "creepy": "tapelabel.spider", "witch": "tapelabel.witchhat",
                        "grave": "tapelabel.tombstone", "sweet": "tapelabel.candy"]
        for (word, symbol) in expected {
            XCTAssertTrue(SymbolCatalog.search(word).flatMap(\.symbols).contains(symbol), word)
        }
        XCTAssertEqual(halloween.map(SymbolCatalog.friendlyName),
                       ["Ghost", "Jack-o'-lantern", "Skull", "Bat", "Spider", "Witch's hat", "Tombstone", "Candy"])
        for name in SymbolCatalog.bundled {
            // Not an SF Symbol, now or if Apple adds one by that name: the "tapelabel." prefix keeps them apart.
            XCTAssertNil(NSImage(systemSymbolName: name, accessibilityDescription: nil), name)
        }
    }

    func testChristmasSymbols() {
        let ours = ["tapelabel.tree", "tapelabel.santa", "tapelabel.present", "tapelabel.snowman", "tapelabel.stocking",
                    "tapelabel.candycane", "tapelabel.bauble", "tapelabel.gingerbread"]
        let christmas = SymbolCatalog.categories.first { $0.name == "Christmas" }?.symbols
        XCTAssertEqual(christmas, ours + ["bell.fill"])
        XCTAssertEqual(SymbolCatalog.bundled, Set(ours).union(SymbolCatalog.search("halloween").flatMap(\.symbols)))
        XCTAssertEqual(christmas?.map(SymbolCatalog.friendlyName),
                       ["Christmas tree", "Santa", "Present", "Snowman", "Stocking", "Candy cane", "Bauble", "Gingerbread man", "Bell"])
        let expected = ["father christmas": "tapelabel.santa", "claus": "tapelabel.santa", "st nick": "tapelabel.santa",
                        "fir": "tapelabel.tree", "gift": "tapelabel.present", "ornament": "tapelabel.bauble",
                        "peppermint": "tapelabel.candycane", "cookie": "tapelabel.gingerbread", "jingle": "bell.fill"]
        for (word, symbol) in expected {
            XCTAssertTrue(SymbolCatalog.search(word).flatMap(\.symbols).contains(symbol), word)
        }
        // Christmas pictures already elsewhere in the grid are found by "christmas" too, in their own categories.
        let found = SymbolCatalog.search("christmas")
        XCTAssertEqual(found.first { $0.name == "Christmas" }?.symbols, christmas)
        for symbol in ["snowflake", "star.fill", "gift.fill"] {
            XCTAssertTrue(found.contains { $0.name != "Christmas" && $0.symbols.contains(symbol) }, symbol)
        }
    }
}

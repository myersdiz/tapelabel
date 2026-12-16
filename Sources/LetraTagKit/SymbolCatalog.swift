import AppKit

/// The Symbols offered in the Symbol Element's grid, grouped as people look for them.
/// Most are SF Symbols; a few are TapeLabel's own (see `bundled`). Any other SF Symbol name still works when typed.
public enum SymbolCatalog {
    public struct Category: Identifiable, Equatable, Sendable {
        public var name: String
        public var symbols: [String]
        public var id: String { name }
    }

    public static let categories: [Category] = [
        Category(name: "Signs", symbols: [
            "exclamationmark.triangle.fill", "xmark.octagon.fill", "minus.circle.fill", "info.circle.fill",
            "checkmark.circle.fill", "checkmark", "xmark", "wineglass.fill", "flame.fill", "bolt.fill", "arrow.3.trianglepath",
            "flag.fill", "mappin", "star.fill", "heart.fill", "crown.fill",
        ]),
        Category(name: "Arrows", symbols: [
            "arrow.up", "arrow.down", "arrow.left", "arrow.right", "arrow.up.arrow.down", "hand.point.up.fill",
            "hand.point.left.fill", "hand.point.right.fill",
        ]),
        Category(name: "People", symbols: [
            "person.fill", "person.2.fill", "figure.child", "figure.stand", "figure.stand.dress", "figure.roll",
            "hand.thumbsup.fill", "hand.thumbsdown.fill", "face.smiling",
        ]),
        Category(name: "Home & Office", symbols: [
            "house.fill", "phone.fill", "envelope.fill", "folder.fill", "doc.fill", "doc.on.doc.fill", "cabinet.fill",
            "book.fill", "paperclip", "pin.fill", "scissors", "pencil", "archivebox.fill", "trash.fill", "key.fill",
            "lock.fill", "calendar", "clock.fill", "hourglass", "lightbulb.fill", "chart.xyaxis.line",
            "megaphone.fill", "trophy.fill", "gift.fill", "birthday.cake.fill", "cart.fill", "tag.fill",
        ]),
        Category(name: "Tech", symbols: [
            "wifi", "cable.connector", "powerplug.fill", "desktopcomputer", "laptopcomputer", "keyboard",
            "computermouse.fill", "printer.fill", "tv.fill", "camera.fill", "opticaldisc.fill", "gamecontroller.fill",
            "music.note", "movieclapper.fill",
        ]),
        Category(name: "Tools", symbols: [
            "wrench.and.screwdriver.fill", "hammer.fill", "screwdriver.fill",
        ]),
        Category(name: "Food & Health", symbols: [
            "fork.knife", "cup.and.saucer.fill", "mug.fill", "wineglass", "carrot.fill", "pills.fill",
            "cross.case.fill",
        ]),
        Category(name: "Weather & Nature", symbols: [
            "sun.max.fill", "moon.fill", "cloud.fill", "umbrella.fill", "snowflake", "drop.fill", "leaf.fill",
            "camera.macro",
        ]),
        Category(name: "Travel & Sport", symbols: [
            "car.fill", "truck.box.fill", "train.side.front.car", "motorcycle.fill", "bicycle", "airplane",
            "sailboat.fill", "globe", "football.fill", "soccerball", "baseball.fill", "figure.golf", "figure.run",
            "figure.hockey", "figure.outdoor.cycle",
        ]),
        Category(name: "Animals", symbols: [
            "pawprint.fill", "cat.fill", "dog.fill", "fish.fill", "bird.fill", "hare.fill", "tortoise.fill",
            "ladybug.fill", "lizard.fill",
        ]),
        Category(name: "Halloween", symbols: [
            "tapelabel.ghost", "tapelabel.jackolantern", "tapelabel.skull", "tapelabel.bat", "tapelabel.spider",
            "tapelabel.witchhat", "tapelabel.tombstone", "tapelabel.candy",
        ]),
        Category(name: "Christmas", symbols: [
            "tapelabel.tree", "tapelabel.santa", "tapelabel.present", "tapelabel.snowman", "tapelabel.stocking",
            "tapelabel.candycane", "tapelabel.bauble", "tapelabel.gingerbread", "bell.fill",
        ]),
    ]

    /// Everyday words for symbols whose SF Symbols name doesn't say what they show, as found in DYMO's table.
    public static let keywords: [String: String] = [
        "minus.circle.fill": "no entry stop",
        "wineglass.fill": "fragile glass",
        "flame.fill": "fire flammable",
        "bolt.fill": "electric lightning danger",
        "arrow.3.trianglepath": "recycle recycling",
        "mappin": "location place",
        "hand.point.up.fill": "finger hand",
        "figure.roll": "wheelchair accessible disabled",
        "figure.stand": "man men toilet restroom",
        "figure.stand.dress": "woman women toilet restroom",
        "face.smiling": "smiley happy",
        "cabinet.fill": "filing cabinet",
        "pin.fill": "pushpin drawing pin",
        "chart.xyaxis.line": "graph chart",
        "megaphone.fill": "loudspeaker announcement",
        "powerplug.fill": "power socket",
        "cable.connector": "charger usb",
        "desktopcomputer": "computer monitor",
        "opticaldisc.fill": "cd dvd disc",
        "movieclapper.fill": "film movie clapperboard",
        "music.note": "music song",
        "cup.and.saucer.fill": "coffee tea",
        "mug.fill": "coffee tea",
        "wineglass": "wine drink",
        "fork.knife": "food kitchen eat",
        "pills.fill": "medicine",
        "cross.case.fill": "first aid medical",
        "camera.macro": "flower tulip",
        "drop.fill": "water",
        "truck.box.fill": "lorry delivery",
        "train.side.front.car": "train railway",
        "sailboat.fill": "boat ship",
        "figure.outdoor.cycle": "cycling bike",
        "figure.run": "running",
        "pawprint.fill": "pet paw",
        "hare.fill": "rabbit bunny",
        "tortoise.fill": "turtle",
        "ladybug.fill": "bug insect",
        "lizard.fill": "reptile",
        "archivebox.fill": "storage box",
        "tag.fill": "price label",
        "tapelabel.ghost": "boo halloween spooky spirit",
        "tapelabel.jackolantern": "pumpkin halloween spooky carved lantern",
        "tapelabel.skull": "skeleton bones halloween spooky",
        "tapelabel.bat": "vampire halloween spooky night flying",
        "tapelabel.spider": "spider halloween spooky creepy",
        "tapelabel.witchhat": "witch hat halloween spooky magic",
        "tapelabel.tombstone": "grave gravestone headstone rip halloween spooky",
        "tapelabel.candy": "candy sweet treat trick halloween",
        "snowflake": "snow winter christmas",
        "star.fill": "christmas",
        "gift.fill": "present christmas birthday",
        "tapelabel.tree": "christmas xmas fir pine",
        "tapelabel.santa": "father christmas st nick saint nicholas claus xmas",
        "tapelabel.present": "gift wrapped christmas xmas",
        "tapelabel.snowman": "snow winter christmas xmas",
        "tapelabel.stocking": "sock fireplace christmas xmas",
        "tapelabel.candycane": "sweet peppermint christmas xmas",
        "tapelabel.bauble": "ornament decoration christmas xmas",
        "tapelabel.gingerbread": "cookie biscuit christmas xmas",
        "bell.fill": "jingle christmas xmas",
    ]

    /// The categories with only the symbols whose SF Symbols name, friendly name or everyday words contain `query`, or every symbol in a category
    /// whose name does. A blank query returns every category. Categories left empty are dropped.
    public static func search(_ query: String) -> [Category] {
        let q = query.trimmingCharacters(in: .whitespaces).lowercased()
        guard !q.isEmpty else { return categories }
        return categories.compactMap { category in
            if category.name.lowercased().contains(q) { return category }
            let matches = category.symbols.filter {
                [$0, friendlyName($0), keywords[$0] ?? ""].joined(separator: " ").lowercased().contains(q)
            }
            return matches.isEmpty ? nil : Category(name: category.name, symbols: matches)
        }
    }
}

public extension SymbolCatalog {
    /// A name to show people for an SF Symbol: a chosen one for symbols in the grid,
    /// otherwise its SF Symbols name tidied ("square.and.arrow.up.fill" → "Square and arrow up").
    static func friendlyName(_ symbol: String) -> String {
        if let name = names[symbol] { return name }
        let words = symbol.split(separator: ".").filter { $0 != "fill" }.joined(separator: " ")
        return words.prefix(1).uppercased() + words.dropFirst()
    }

    /// The chosen names for the grid's symbols, by what they show on a label.
    private static let names: [String: String] = [
        "exclamationmark.triangle.fill": "Warning",
        "xmark.octagon.fill": "Stop",
        "minus.circle.fill": "No entry",
        "info.circle.fill": "Information",
        "checkmark.circle.fill": "Check in circle",
        "checkmark": "Check mark",
        "xmark": "Cross",
        "wineglass.fill": "Fragile",
        "flame.fill": "Flame",
        "bolt.fill": "Lightning",
        "arrow.3.trianglepath": "Recycle",
        "flag.fill": "Flag",
        "mappin": "Map pin",
        "star.fill": "Star",
        "heart.fill": "Heart",
        "crown.fill": "Crown",
        "arrow.up": "Up arrow",
        "arrow.down": "Down arrow",
        "arrow.left": "Left arrow",
        "arrow.right": "Right arrow",
        "arrow.up.arrow.down": "Up and down arrows",
        "hand.point.up.fill": "Pointing up",
        "hand.point.left.fill": "Pointing left",
        "hand.point.right.fill": "Pointing right",
        "person.fill": "Person",
        "person.2.fill": "Two people",
        "figure.child": "Child",
        "figure.stand": "Man",
        "figure.stand.dress": "Woman",
        "figure.roll": "Wheelchair",
        "hand.thumbsup.fill": "Thumbs up",
        "hand.thumbsdown.fill": "Thumbs down",
        "face.smiling": "Smiley",
        "house.fill": "House",
        "phone.fill": "Phone",
        "envelope.fill": "Envelope",
        "folder.fill": "Folder",
        "doc.fill": "Document",
        "doc.on.doc.fill": "Documents",
        "cabinet.fill": "Filing cabinet",
        "book.fill": "Book",
        "paperclip": "Paper clip",
        "pin.fill": "Pushpin",
        "scissors": "Scissors",
        "pencil": "Pencil",
        "archivebox.fill": "Storage box",
        "trash.fill": "Trash",
        "key.fill": "Key",
        "lock.fill": "Lock",
        "calendar": "Calendar",
        "clock.fill": "Clock",
        "hourglass": "Hourglass",
        "lightbulb.fill": "Light bulb",
        "chart.xyaxis.line": "Chart",
        "megaphone.fill": "Megaphone",
        "trophy.fill": "Trophy",
        "gift.fill": "Gift",
        "birthday.cake.fill": "Birthday cake",
        "cart.fill": "Shopping cart",
        "tag.fill": "Tag",
        "wifi": "Wi-Fi",
        "cable.connector": "Cable",
        "powerplug.fill": "Power plug",
        "desktopcomputer": "Desktop computer",
        "laptopcomputer": "Laptop",
        "keyboard": "Keyboard",
        "computermouse.fill": "Mouse",
        "printer.fill": "Printer",
        "tv.fill": "TV",
        "camera.fill": "Camera",
        "opticaldisc.fill": "CD",
        "gamecontroller.fill": "Game controller",
        "music.note": "Music note",
        "movieclapper.fill": "Clapperboard",
        "wrench.and.screwdriver.fill": "Tools",
        "hammer.fill": "Hammer",
        "screwdriver.fill": "Screwdriver",
        "fork.knife": "Fork and knife",
        "cup.and.saucer.fill": "Cup and saucer",
        "mug.fill": "Mug",
        "wineglass": "Wine glass",
        "carrot.fill": "Carrot",
        "pills.fill": "Pills",
        "cross.case.fill": "First aid",
        "sun.max.fill": "Sun",
        "moon.fill": "Moon",
        "cloud.fill": "Cloud",
        "umbrella.fill": "Umbrella",
        "snowflake": "Snowflake",
        "drop.fill": "Water drop",
        "leaf.fill": "Leaf",
        "camera.macro": "Flower",
        "car.fill": "Car",
        "truck.box.fill": "Truck",
        "train.side.front.car": "Train",
        "motorcycle.fill": "Motorcycle",
        "bicycle": "Bicycle",
        "airplane": "Airplane",
        "sailboat.fill": "Sailboat",
        "globe": "Globe",
        "football.fill": "Football",
        "soccerball": "Soccer ball",
        "baseball.fill": "Baseball",
        "figure.golf": "Golf",
        "figure.run": "Running",
        "figure.hockey": "Hockey",
        "figure.outdoor.cycle": "Cycling",
        "pawprint.fill": "Paw print",
        "cat.fill": "Cat",
        "dog.fill": "Dog",
        "fish.fill": "Fish",
        "bird.fill": "Bird",
        "hare.fill": "Rabbit",
        "tortoise.fill": "Tortoise",
        "ladybug.fill": "Ladybug",
        "lizard.fill": "Lizard",
        "tapelabel.ghost": "Ghost",
        "tapelabel.jackolantern": "Jack-o'-lantern",
        "tapelabel.skull": "Skull",
        "tapelabel.bat": "Bat",
        "tapelabel.spider": "Spider",
        "tapelabel.witchhat": "Witch's hat",
        "tapelabel.tombstone": "Tombstone",
        "tapelabel.candy": "Candy",
        "tapelabel.tree": "Christmas tree",
        "tapelabel.santa": "Santa",
        "tapelabel.present": "Present",
        "tapelabel.snowman": "Snowman",
        "tapelabel.stocking": "Stocking",
        "tapelabel.candycane": "Candy cane",
        "tapelabel.bauble": "Bauble",
        "tapelabel.gingerbread": "Gingerbread man",
        "bell.fill": "Bell",
    ]
}

public extension SymbolCatalog {
    /// Symbols SF Symbols lacks, drawn for TapeLabel (scripts/make-symbols.swift) and shipped in the kit's asset catalog.
    /// Their names start with "tapelabel." so they never clash with a symbol Apple adds later.
    static var bundled: Set<String> { Set(categories.flatMap(\.symbols).filter { $0.hasPrefix("tapelabel.") }) }

    /// The kit's resources. Found next to the app's other resources in TapeLabel.app, and next to the executable
    /// or test bundle in a SwiftPM build. (SwiftPM's own `Bundle.module` looks in the .app's root, where
    /// code signing won't allow it.)
    static let resourceBundle: Bundle? = {
        let name = "TapeLabel_LetraTagKit.bundle"
        let places = [Bundle.main.resourceURL, Bundle.main.bundleURL, Bundle(for: BundleMarker.self).bundleURL.deletingLastPathComponent()]
        return places.compactMap { $0?.appendingPathComponent(name) }.lazy.compactMap { Bundle(url: $0) }.first
    }()

    /// The picture for a Symbol name, Apple's or TapeLabel's own; nil if there's no such symbol.
    static func image(_ name: String) -> NSImage? {
        if bundled.contains(name) {
            return resourceBundle.flatMap { NSImage(symbolName: name, bundle: $0, variableValue: 1) }
        }
        return NSImage(systemSymbolName: name, accessibilityDescription: nil)
    }
}

private final class BundleMarker {}

public extension Segment {
    /// What the Element shows, for people: like `summary`, but symbols by their friendly name.
    var displaySummary: String { type == .symbol ? SymbolCatalog.friendlyName(symbolName) : summary }
}

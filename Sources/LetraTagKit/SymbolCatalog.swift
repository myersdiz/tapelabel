import Foundation

/// The SF Symbols offered in the Symbol Element's grid, grouped as people look for them.
/// Any other SF Symbol name still works when typed.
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
    ]

    /// The categories with only the symbols whose name or everyday words contain `query`, or every symbol in a category
    /// whose name does. A blank query returns every category. Categories left empty are dropped.
    public static func search(_ query: String) -> [Category] {
        let q = query.trimmingCharacters(in: .whitespaces).lowercased()
        guard !q.isEmpty else { return categories }
        return categories.compactMap { category in
            if category.name.lowercased().contains(q) { return category }
            let matches = category.symbols.filter { ($0 + " " + (keywords[$0] ?? "")).lowercased().contains(q) }
            return matches.isEmpty ? nil : Category(name: category.name, symbols: matches)
        }
    }
}

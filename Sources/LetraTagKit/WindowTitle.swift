import Foundation

/// The window title for the open Label: its name, marked "(new)" until it's in My Labels.
public enum WindowTitle {
    public static let newMarker = " (new)"

    public static func text(name: String, isNew: Bool) -> String {
        isNew ? name + newMarker : name
    }

    /// The name typed into the window title, without the "(new)" marker the title showed.
    public static func name(from title: String) -> String {
        let trimmed = title.trimmingCharacters(in: .whitespaces)
        return trimmed.hasSuffix(newMarker) ? String(trimmed.dropLast(newMarker.count)) : trimmed
    }
}

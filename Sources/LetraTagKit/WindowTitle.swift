import Foundation

/// The window title for the open Label: its name, marked "(new)" until it's in My Labels.
public enum WindowTitle {
    public static func text(name: String, isNew: Bool) -> String {
        isNew ? name + " (new)" : name
    }
}

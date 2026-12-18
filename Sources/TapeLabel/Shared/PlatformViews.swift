import SwiftUI
#if os(macOS)
import AppKit
#else
import UIKit
#endif

// Small differences between the Mac and iPhone apps, so the views that use them can be shared.

extension Color {
    /// The background of a text box.
    static var textBoxBackground: Color {
        #if os(macOS)
        Color(nsColor: .textBackgroundColor)
        #else
        Color(uiColor: .tertiarySystemFill)
        #endif
    }
}

enum PlatformActions {
    /// Selects everything in the text box that has the cursor.
    @MainActor static func selectAllText() {
        #if os(macOS)
        NSApp.sendAction(#selector(NSText.selectAll(_:)), to: nil, from: nil)
        #else
        UIApplication.shared.sendAction(#selector(UIResponder.selectAll(_:)), to: nil, from: nil, for: nil)
        #endif
    }
}

extension View {
    /// For codes, URLs and names that must stay exactly as typed: no capitals or corrections from the iPhone keyboard.
    func exactInput() -> some View {
        #if os(macOS)
        self
        #else
        textInputAutocapitalization(.never).autocorrectionDisabled()
        #endif
    }

    /// Keeps buttons that share a Form row separate. On iPhone, a tap on the row would otherwise press them all.
    func separateRowButtons() -> some View {
        #if os(macOS)
        self
        #else
        buttonStyle(.bordered)
        #endif
    }
}

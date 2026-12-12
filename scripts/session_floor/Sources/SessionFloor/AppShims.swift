//
//  The app symbols the linked iOS files name and this script never reaches.
//  They exist only so the app's own files compile unchanged outside the app.
//

import SwiftUI
import DredfitCore

/// On macOS SwiftUI exports a `Pattern` of its own and SetFacts.swift imports
/// both modules; a declaration in this module outranks both imports, so the
/// app's file reads `Pattern` as the engine's, as it does on iOS.
typealias Pattern = DredfitCore.Pattern

/// SetFacts.swift ends with a SwiftUI label that names the theme and the font.
enum Theme {
    static var accentText: Color { fatalError("the script draws nothing") }
}

extension View {
    func dredfitFont(_ size: CGFloat, weight: Font.Weight = .regular) -> some View {
        font(.system(size: size, weight: weight))
    }
}

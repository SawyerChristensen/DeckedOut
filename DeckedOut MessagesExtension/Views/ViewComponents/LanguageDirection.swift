//
//  LanguageDirection.swift
//  DeckedOut
//
//  A game's table is a diagram and keeps its left and right in every language, so each game's root view
//  sets the layout direction to left to right. What opens over the table to be read (the rules, the
//  result) is not part of the diagram: it goes back to the way the app's language reads.
//

import SwiftUI

extension LayoutDirection {
    /// The way the language the app is shown in reads, whatever the views above have set.
    static let ofAppLanguage: LayoutDirection = {
        let language = Locale.Language(identifier: Bundle.main.preferredLocalizations.first ?? "en")
        return language.characterDirection == .rightToLeft ? .rightToLeft : .leftToRight
    }()
}

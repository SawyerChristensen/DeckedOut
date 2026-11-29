//
//  Accessibility.swift
//  DeckedOut
//
//  Created by Sawyer Christensen on 11/29/26.
//

import SwiftUI

extension View {
    /// Out of VoiceOver's reach while `hidden`, and otherwise just as it would be without this.
    ///
    /// SwiftUI's own `accessibilityHidden(false)` isn't nothing: it brings back everything under it
    /// that was hidden — the decorations that asked to be skipped, and the views faded out to nothing
    /// with them. A container in between stops it there, and changes nothing else: what's in it is
    /// read just as before. (In step with PocketPoker, which found this the hard way.)
    func accessibilityHidden(while hidden: Bool) -> some View {
        accessibilityElement(children: .contain)
            .accessibilityHidden(hidden)
    }
}

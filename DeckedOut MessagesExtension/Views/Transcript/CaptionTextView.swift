//
//  CaptionTextView.swift
//  DeckedOut
//
//  Created by Sawyer Christensen on 2/23/26.
//

import SwiftUI
import Combine

extension EnvironmentValues {
    /// Set on everything drawn into a `BubblePicture`: no caption bar (Messages puts the message's own caption under
    /// the picture), and nothing that listens to the phone or runs on a clock.
    @Entry var isBubblePicture = false

    /// Whose deck a `BubblePicture`'s cards are from, by its back: the next player's, since the picture is of their
    /// table. Nil everywhere else, where a card with no back of its own is from this player's equipped deck.
    @Entry var pictureDeck: String? = nil
}

struct CaptionTextView: View { //this is currently but not as originally designed. currently, multiline view does not actually force multiple lines. what it does do is get rid of the mirroring in front of the text so that it is at least visually balanced in larger accessibility settings. it doesnt need to be changed, but multiline view triggers without actually forcing a multiline view
    let isWaiting: Bool
    let altText: String //if we are not waiting...
    /// Set when `altText` is already a resolved, localized string (e.g. a name-interpolated
    /// caption) rather than a String Catalog key, so it's rendered verbatim instead of looked up.
    var altTextIsLocalized: Bool = false
    /// Overrides the `altText.contains("won")` heuristic used to decide whether this is a final
    /// (game-over) caption. Callers passing a pre-localized `altText` must set this, since the
    /// heuristic only works on the raw English key.
    var isFinalOverride: Bool? = nil
    @State private var dotCount = 0
    @Environment(\.isBubblePicture) private var isBubblePicture
    let timer = Timer.publish(every: 0.6, on: .main, in: .common).autoconnect()

    private var isFinal: Bool { isFinalOverride ?? altText.contains("won") }

    var body: some View {
        if !isBubblePicture { caption } //Messages puts the message's own caption under its picture
    }

    private var caption: some View {
        Group {
            if isWaiting && !isFinal {
                ViewThatFits(in: .horizontal) {
                    singleLineView //try this first, if it doesnt fit...

                    multiLineView //switch to this
                }
            } else if altTextIsLocalized {
                Text(verbatim: altText) //already localized upstream
            } else {
                Text(LocalizedStringKey(altText)) //localize the altText
            }
        }
        .font(.body)
        .dynamicTypeSize(...DynamicTypeSize.accessibility2) // the largest at which the longest word ("dell'avversario", "motstanderen") still fits a bubble whole
        .fontWeight(.medium)
        .multilineTextAlignment(.center) // a long caption wraps in a narrow bubble
        .foregroundColor(.primary)
        .padding(.top, 6)
        .padding(.bottom, 12)
        .frame(maxWidth: .infinity)
        .background(Color(UIColor.secondarySystemBackground))
        .onReceive(timer) { _ in
            if isWaiting { dotCount = (dotCount + 1) % 4 }
        }
    }
        
    private var singleLineView: some View {
        (
            Text("...")
                .foregroundColor(.clear)
            + Text("Waiting for opponent")
            + Text(String(repeating: ".", count: dotCount))
            + Text(String(repeating: ".", count: 3 - dotCount))
                .foregroundColor(.clear)
        )
        .lineLimit(1)
    }
    
    private var multiLineView: some View { //note: not actually multi-line yet! basically just a "largeTextView" that balances the text better in higher text sizes
        (// (No Mirror Dots)
            Text("Waiting for opponent")
            + Text(String(repeating: ".", count: dotCount))
            // We still keep the right-hand buffer so the text doesn't
            // "jump" horizontally while animating on the last line.
            + Text(String(repeating: ".", count: 3 - dotCount))
                .foregroundColor(.clear)
        )
        .lineLimit(nil)
    }
}

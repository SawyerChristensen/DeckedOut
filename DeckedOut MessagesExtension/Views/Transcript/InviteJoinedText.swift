//
//  InviteJoinedText.swift
//  DeckedOut
//
//  Created by Sawyer Christensen on 12/28/26.
//

import SwiftUI

/// "Joined: 2 / 4" over an invite's hand while a group's game still has seats to fill, halfway between the bubble's
/// top edge and the middle of the hand. For the top of the hand's 150 points.
struct InviteJoinedText: View {
    let joined: Int
    let seats: Int

    /// What the hand leaves free over its middle card: it's 120 tall in 150, and moved 40 down. An even hand has its two
    /// middle cards a little lower.
    private static let room: CGFloat = 56

    var body: some View {
        Text("Joined: \(joined) / \(seats)")
            .font(.system(.title3, design: .serif, weight: .semibold))
            .foregroundStyle(.white.shadow(.drop(color: .black.opacity(0.33), radius: 1.5, y: 1.5))) //the menu's
            .lineLimit(1)
            .minimumScaleFactor(0.6)
            .dynamicTypeSize(...DynamicTypeSize.accessibility1) //past this it would lie on the cards
            .padding(.horizontal, 10)
            .frame(height: Self.room)
    }
}

//
//  EuchreRootView.swift
//  DeckedOut
//
//  Created by Sawyer Christensen on 9/20/26.
//

import Foundation
import SwiftUI

struct EuchreRootView: View {
    @ObservedObject var game: EuchreManager

    init(game: EuchreManager) {
        self.game = game
    }

    var body: some View {
        TableShapeReader { screen }
    }

    @ViewBuilder
    private var screen: some View {
        if game.needsToJoin || game.isSettlingAfterJoin {
            JoinGameView(
                game: game,
                needsToJoin: game.needsToJoin,
                currentPlayers: game.joinedSeatCount,
                maxPlayers: game.seats.count
            )
            .overlay(alignment: .bottom) { teamsNote }

        } else {
            EuchreGameView()
                .environmentObject(game)
                .id(game.sessionID) // Rebuild the whole game subtree when a new session loads
                .environment(\.layoutDirection, .leftToRight) // the table is a spatial diagram (seats, hands, flights); it keeps its layout in right-to-left languages
                .tableNotices(for: game) // update needed / can't be read / move wasn't sent: the same for every table game
        }
    }

    /// Partners sit across from each other, and seats are taken in the order people join, so the order decides the
    /// teams. Said where the choice is still open: under the Join button, beside the count of who is in.
    private var teamsNote: some View {
        Text(verbatim: EuchreManager.teamsNote)
            .font(.system(.footnote, design: .serif, weight: .semibold))
            .foregroundStyle(.white.opacity(0.8))
            .multilineTextAlignment(.center)
            .lineLimit(3)
            .minimumScaleFactor(0.7)
            .dynamicTypeSize(...DynamicTypeSize.xxxLarge) //as on the invite: past this the longer translations no longer fit their lines
            .padding(.horizontal, 24)
            .padding(.bottom, 14)
    }
}

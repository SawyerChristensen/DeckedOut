//
//  SpadesRootView.swift
//  DeckedOut
//
//  Created by Sawyer Christensen on 9/20/26.
//

import Foundation
import SwiftUI

struct SpadesRootView: View {
    @ObservedObject var game: SpadesManager

    init(game: SpadesManager) {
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
            SpadesGameView()
                .environmentObject(game)
                .id(game.sessionID) // Rebuild the whole game subtree when a new session loads
                .environment(\.layoutDirection, .leftToRight) // the table is a spatial diagram (seats, hands, flights); it keeps its layout in right-to-left languages
                .tableNotices(for: game) // update needed / can't be read / move wasn't sent: the same for every table game
        }
    }

    /// Partners sit across from each other, and seats are taken in the order people join, so the order decides the
    /// teams. Said where the choice is still open: under the Join button, beside the count of who is in.
    private var teamsNote: some View {
        Text(verbatim: SpadesManager.teamsNote)
            .font(.system(.footnote, design: .serif, weight: .semibold))
            .foregroundStyle(.white.opacity(0.8))
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
            .dynamicTypeSize(...DynamicTypeSize.accessibility3) //five lines at most, clear of the count above it
            .padding(.horizontal, 24)
            .padding(.bottom, 14)
    }
}

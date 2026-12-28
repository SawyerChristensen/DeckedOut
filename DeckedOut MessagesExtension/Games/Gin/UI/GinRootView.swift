//
//  GinRootView.swift
//  DeckedOut
//
//  Created by Sawyer Christensen on 11/26/25.
//

import Foundation
import SwiftUI

struct GinRootView: View {
    @ObservedObject var game: GinRummyManager

    init(game: GinRummyManager) {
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
                currentPlayers: game.seats.filter { $0 != GinRummyManager.unclaimedSeat }.count,
                maxPlayers: game.seats.count
            )

        } else {
            GinGameView()
                .environmentObject(game)
                .id(game.sessionID) // Rebuild the whole game subtree when a new session loads
                .environment(\.layoutDirection, .leftToRight) // the table is a spatial diagram (seats, hands, flights); it keeps its layout in right-to-left languages
        }
    }
}

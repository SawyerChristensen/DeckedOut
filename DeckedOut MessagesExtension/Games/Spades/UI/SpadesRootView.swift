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
        if game.needsToJoin || game.isSettlingAfterJoin {
            JoinGameView(
                game: game,
                needsToJoin: game.needsToJoin,
                currentPlayers: game.seats.filter { $0 != SpadesManager.unclaimedSeat }.count,
                maxPlayers: game.seats.count
            )

        } else {
            SpadesGameView()
                .environmentObject(game)
                .id(game.sessionID) // Rebuild the whole game subtree when a new session loads
        }
    }
}

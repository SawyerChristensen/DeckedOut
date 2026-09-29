//
//  WhotRootView.swift
//  DeckedOut
//
//  Created by Sawyer Christensen on 9/29/26.
//

import Foundation
import SwiftUI

struct WhotRootView: View {
    @ObservedObject var game: WhotManager

    init(game: WhotManager) {
        self.game = game
    }

    var body: some View {
        if game.needsToJoin || game.isSettlingAfterJoin {
            JoinGameView(
                game: game,
                needsToJoin: game.needsToJoin,
                currentPlayers: game.seats.filter { $0 != WhotManager.unclaimedSeat }.count,
                maxPlayers: game.seats.count
            )

        } else {
            WhotGameView()
                .environmentObject(game)
                .id(game.sessionID) // Rebuild the whole game subtree when a new session loads
        }
    }
}

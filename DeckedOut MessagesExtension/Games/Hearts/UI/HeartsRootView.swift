//
//  HeartsRootView.swift
//  DeckedOut
//
//  Created by Sawyer Christensen on 9/20/26.
//

import Foundation
import SwiftUI

struct HeartsRootView: View {
    @ObservedObject var game: HeartsManager

    init(game: HeartsManager) {
        self.game = game
    }

    var body: some View {
        if game.needsToJoin || game.isSettlingAfterJoin {
            JoinGameView(
                game: game,
                needsToJoin: game.needsToJoin,
                currentPlayers: game.seats.filter { $0 != HeartsManager.unclaimedSeat }.count,
                maxPlayers: game.seats.count
            )

        } else {
            HeartsGameView()
                .environmentObject(game)
                .id(game.sessionID) // Rebuild the whole game subtree when a new session loads
        }
    }
}

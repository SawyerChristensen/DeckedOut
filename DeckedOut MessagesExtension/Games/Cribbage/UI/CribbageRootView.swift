//
//  CribbageRootView.swift
//  DeckedOut
//
//  Created by Sawyer Christensen on 9/11/26.
//

import Foundation
import SwiftUI

struct CribbageRootView: View {
    @ObservedObject var game: CribbageManager

    init(game: CribbageManager) {
        self.game = game
    }

    var body: some View {
        if game.needsToJoin || game.isSettlingAfterJoin {
            JoinGameView(
                game: game,
                needsToJoin: game.needsToJoin,
                currentPlayers: game.seats.filter { $0 != CribbageManager.unclaimedSeat }.count,
                maxPlayers: game.seats.count
            )

        } else {
            CribbageGameView()
                .environmentObject(game)
                .id(game.sessionID) // Rebuild the whole game subtree when a new session loads
        }
    }
}

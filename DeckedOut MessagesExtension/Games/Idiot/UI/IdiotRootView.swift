//
//  IdiotRootView.swift
//  DeckedOut
//
//  Created by Sawyer Christensen on 9/20/26.
//

import Foundation
import SwiftUI

struct IdiotRootView: View {
    @ObservedObject var game: IdiotManager

    init(game: IdiotManager) {
        self.game = game
    }

    var body: some View {
        if game.needsToJoin || game.isSettlingAfterJoin {
            JoinGameView(
                game: game,
                needsToJoin: game.needsToJoin,
                currentPlayers: game.seats.filter { $0 != IdiotManager.unclaimedSeat }.count,
                maxPlayers: game.seats.count
            )

        } else {
            IdiotGameView()
                .environmentObject(game)
                .id(game.sessionID) // Rebuild the whole game subtree when a new session loads
                .environment(\.layoutDirection, .leftToRight) // the table is a spatial diagram (seats, hands, flights); it keeps its layout in right-to-left languages
        }
    }
}

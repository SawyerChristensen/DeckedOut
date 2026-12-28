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

        } else {
            HeartsGameView()
                .environmentObject(game)
                .id(game.sessionID) // Rebuild the whole game subtree when a new session loads
                .environment(\.layoutDirection, .leftToRight) // the table is a spatial diagram (seats, hands, flights); it keeps its layout in right-to-left languages
                .tableNotices(for: game) // update needed / can't be read / move wasn't sent: the same for every table game
        }
    }
}

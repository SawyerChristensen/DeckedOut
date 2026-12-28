//
//  CribbageTranscript.swift
//  DeckedOut
//
//  The Cribbage bubble in the conversation. It reads the message's payload once and decides what to draw:
//  the invite until the game has begun, the table once it has, and a plain notice if it can't be read.
//

import SwiftUI

struct CribbageTranscript: View {
    private let state: CribbageV2GameState?
    private let localParticipantID: UUID
    private let onHeightChange: ((CGFloat) -> Void)?

    init(stateData: Data, isFromMe: Bool, localParticipantID: UUID, onHeightChange: ((CGFloat) -> Void)? = nil) {
        // A payload whose table doesn't hold together is treated as unreadable, so nothing below can index out of range.
        let decoded = (try? JSONDecoder().decode(CribbageV2GameState.self, from: stateData)).flatMap { $0.isWellFormed ? $0 : nil }
        self.state = decoded
        // Head to head (a two-person chat) a device knows its seat from who sent the message, not from its identifier.
        self.localParticipantID = decoded?.localIdentity(for: localParticipantID, isFromMe: isFromMe) ?? localParticipantID
        self.onHeightChange = onHeightChange
    }

    var body: some View {
        if let state {
            // A group's invite has seats to fill. Head to head there is no lobby, so the invite is the message nobody has answered yet.
            if state.showsInvite {
                CribbageTranscriptInvite(gameState: state, onHeightChange: onHeightChange) // Game invite view
            } else { // Everyone is in: the table
                CribbageTranscriptV2(gameState: state, localParticipantID: localParticipantID, onHeightChange: onHeightChange)
            }
        } else {
            Text("Error loading match data.") // Fallback UI in case the data is corrupted or decoding fails
                .padding()
        }
    }
}

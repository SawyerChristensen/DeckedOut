//
//  HeartsTranscript.swift
//  DeckedOut
//
//  The Hearts bubble in the conversation. It reads the message's payload once and decides what to draw:
//  the invite while seats are open, the table once everyone is in, and a notice on the felt if it can't be read.
//

import SwiftUI

struct HeartsTranscript: View {
    private let state: HeartsV2GameState?
    private let needsUpdate: Bool
    private let localParticipantID: UUID
    private let onHeightChange: ((CGFloat) -> Void)?

    private struct VersionProbe: Decodable { let schemaVersion: Int? }

    init(stateData: Data, isFromMe: Bool, localParticipantID: UUID, onHeightChange: ((CGFloat) -> Void)? = nil) {
        // A payload whose table doesn't hold together is treated as unreadable, so nothing below can index out of range.
        let decoded = (try? JSONDecoder().decode(HeartsV2GameState.self, from: stateData)).flatMap { $0.isWellFormed ? $0 : nil }
        self.state = decoded
        // Unreadable because a newer version of the app wrote it: the bubble can at least say what to do about it.
        let version = (try? JSONDecoder().decode(VersionProbe.self, from: stateData))?.schemaVersion ?? 0
        self.needsUpdate = decoded == nil && version > HeartsTable.schemaVersion
        // Head to head (a two-person chat) a device knows its seat from who sent the message, not from its identifier.
        self.localParticipantID = decoded?.localIdentity(for: localParticipantID, isFromMe: isFromMe) ?? localParticipantID
        self.onHeightChange = onHeightChange
    }

    var body: some View {
        if let state {
            if state.showsInvite {
                HeartsTranscriptInvite(gameState: state, onHeightChange: onHeightChange) // Game invite view
            } else { // Everyone is in: the table
                HeartsTranscriptV2(gameState: state, localParticipantID: localParticipantID, onHeightChange: onHeightChange)
            }
        } else {
            HeartsTranscriptNotice(needsUpdate: needsUpdate, onHeightChange: onHeightChange)
        }
    }
}

/// The bubble for a message that can't be read (damaged, or written by a newer version of the app): the same felt
/// and size as any other Hearts bubble, saying which it is. Tapping it opens the table, which says the same.
private struct HeartsTranscriptNotice: View {
    let needsUpdate: Bool
    var onHeightChange: ((CGFloat) -> Void)? = nil

    private var message: Text {
        needsUpdate
            ? Text("Update the app to keep playing", comment: "Notice over the table when a game message came from a newer version of the app")
            : Text("Error loading match data.")
    }

    var body: some View {
        VStack(spacing: 10) {
            Image(systemName: needsUpdate ? "arrow.down.circle" : "exclamationmark.triangle")
                .font(.system(size: 40, weight: .semibold))
                .foregroundStyle(.white.opacity(0.85))
                .accessibilityHidden(true)
            message
                .font(.system(.headline, design: .serif, weight: .semibold))
                .foregroundStyle(.white)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 24)
        .frame(maxWidth: .infinity, minHeight: 190)
        .background( //for measuring & reporting the view height
            GeometryReader { geometry in
                Color.clear
                    .onAppear {
                        onHeightChange?(geometry.size.height)
                    }
                    .onChange(of: geometry.size.height) { _, newHeight in
                        onHeightChange?(newHeight)
                    }
            }
        )
        .background(FeltBackgroundView())
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
    }
}

import SwiftUI

enum SpadesPictures: GamePictures {
    private static let spades = SpadesManager.shared
    static var game: any (GameEngine & GroupChatCapable & TableSimPlayable) { spades }
    static let type = GameType.spades
    static let chats = [5]
    @ViewBuilder static func table() -> some View {
        if showsBubble, let message = newestMessage {
            bubble(message, isFromMe: false, participant: spades.localParticipantID ?? UUID())
                .fixedSize(horizontal: false, vertical: true)
                .frame(width: 270)
        } else {
            SpadesRootView(game: spades)
        }
    }
    static func bubble(_ data: Data, isFromMe: Bool, participant: UUID) -> some View {
        SpadesTranscript(stateData: data, isFromMe: isFromMe, localParticipantID: participant)
    }
    /// For the bubbles only this game has: the message on the table's screen as its sender sent it, in place of the table.
    private static var showsBubble = false
    private static var newestMessage: Data? {
        guard let session = spades.sessionID, let kept = SessionRecords.data(forKey: "\(spades.gameType.rawValue)_newest_\(session.uuidString)"),
              let state = (try? JSONSerialization.jsonObject(with: kept) as? [String: Any])?["state"] else { return nil }
        return try? JSONSerialization.data(withJSONObject: state)
    }
    static func putAwayPanels() { spades.owedHandResult.map(spades.handResultWasShown) }

    private static var shown: SpadesTable { spades.displayTable }
    private static var cardsInTrick: Int { shown.currentTrick.compactMap { $0 }.count }

    static let pictures: [Picture] = [
        Picture(label: "Bidding, nothing picked", when: { spades.phase == .biddingPhase && spades.pendingBid == nil && shown.bids.compactMap { $0 }.count == 2 }),
        Picture(label: "Bidding, four picked", when: { spades.phase == .biddingPhase && spades.pendingBid == nil && shown.handNumber > 0 },
                taps: { spades.selectPendingBid(.tricks(4)) }, undo: { spades.pendingBid = nil }),
        Picture(label: "Bidding, nil picked", when: { spades.phase == .biddingPhase && spades.pendingBid == nil && shown.bids.compactMap { $0 }.count == 3 },
                taps: { spades.selectPendingBid(.nilBid) }, undo: { spades.pendingBid = nil }),
        Picture(label: "Another seat's bid", who: .waiting, when: { shown.phase == .bidding && shown.bids[spades.viewerSeat] != nil }),
        Picture(label: "Your turn, leading", when: { spades.phase == .playPhase && cardsInTrick == 0 && !shown.spadesBroken }),
        Picture(label: "Your turn, three cards in the trick", when: { spades.phase == .playPhase && cardsInTrick == 3 && shown.handNumber > 0 && shown.tricksWon.allSatisfy { $0 > 0 } }),
        Picture(label: "Another seat's turn", who: .waiting, when: { shown.phase == .playing && cardsInTrick == 2 && shown.handNumber > 1 }),
        Picture(label: "Someone bid nil", who: .waiting, when: { shown.phase == .playing && shown.bids.contains(.nilBid) && cardsInTrick == 3 }),
        Picture(label: "Watching", who: .watching, when: { shown.phase == .playing && cardsInTrick == 3 && shown.handNumber > 0 }),
        Picture(label: "Moves being shown", who: .playing, seconds: 0.35, when: { spades.pendingSteps.count > 3 && shown.phase == .playing }),
        Picture(label: "Hand results", who: .playing, seconds: 1.3, when: { scored { $0.allSatisfy { $0.nilPoints == 0 } } }),
        Picture(label: "Hand results, a nil bid", who: .playing, seconds: 1.3, when: { scored { $0.contains { $0.nilPoints != 0 } } }),
        Picture(label: "Hand results, ten bags", who: .playing, seconds: 1.3, when: { scored { $0.contains { $0.sandbagPenalty != 0 } } }),
        Picture(label: "Bubble, someone watching the bids", who: .watching, when: { shown.phase == .bidding && shown.handNumber > 0 }, taps: { showsBubble = true }, undo: { showsBubble = false }),
        Picture(label: "Bubble, someone watching between two tricks", who: .watching, when: { shown.phase == .playing && cardsInTrick == 0 && shown.tricksWon.reduce(0, +) > 3 }, taps: { showsBubble = true }, undo: { showsBubble = false }),
    ] + [13, 10, 7].map { count in
        Picture(label: "Bubble, painted cards, \(count) of them", when: { spades.displayedPlayerHand.count == count && spades.turnDecisions.isEmpty && newestMessage != nil }, taps: { showsBubble = true; CurrentTheme.shared.setDrawsFronts(false) },
                undo: { showsBubble = false; CurrentTheme.shared.setDrawsFronts(true) })
    }

    private static func scored(_ matches: ([SpadesHandResult]) -> Bool) -> Bool {
        if case .handScored(let results)? = spades.pendingSteps.first?.step.event { return matches(results) }
        return false
    }
}

import SwiftUI

enum WhotPictures: GamePictures {
    private static let whot = WhotManager.shared
    static var game: any (GameEngine & GroupChatCapable & TableSimPlayable) { whot }
    static let type = GameType.whot
    static let chats = [6, 2]
    static func table() -> some View { WhotRootView(game: whot) }
    static func bubble(_ data: Data, isFromMe: Bool, participant: UUID) -> some View {
        WhotTranscript(stateData: data, isFromMe: isFromMe, localParticipantID: participant)
    }
    static func putAwayPanels() { whot.clearNotice() }

    private static var shown: WhotTable { whot.displayTable }
    private static var isPlaying: Bool { whot.phase == .playPhase && whot.selectedCard == nil && !whot.mustDrawForViewer }
    private static func legal(whotCard: Bool) -> WhotCard? {
        guard isPlaying, whot.displayedHand.count > 1 else { return nil }
        return whot.displayedHand.first { whot.legalCardIDs.contains($0.id) && $0.isWhot == whotCard }
    }
    private static func plays(_ matches: (WhotTable) -> Bool) -> Bool {
        if case .played? = event { return whot.pendingSteps.first.map { matches($0.step.after) } ?? false }
        return false
    }

    static let pictures: [Picture] = [
        Picture(label: "Your turn, the first card", when: { isPlaying && shown.discard.isEmpty }),
        Picture(label: "Your turn", when: { isPlaying && shown.discard.count > 2 && shown.pendingPenalty == nil }),
        Picture(label: "A card raised", when: { legal(whotCard: false) != nil && !shown.discard.isEmpty }, taps: { legal(whotCard: false).map(whot.selectCard) }, undo: { whot.cancelSelection() }),
        Picture(label: "A Whot raised, no shape picked", when: { legal(whotCard: true) != nil }, taps: { legal(whotCard: true).map(whot.selectCard) }, undo: { whot.cancelSelection() }),
        Picture(label: "A Whot raised, triangle picked", when: { legal(whotCard: true) != nil },
                taps: { legal(whotCard: true).map(whot.selectCard); whot.chooseCalledSuit(.triangle) }, undo: { whot.cancelSelection() }),
        Picture(label: "Nothing to play: draw", when: { whot.mustDrawForViewer && whot.penaltyOnViewer == nil }),
        Picture(label: "Cards owed for a Pick Two or Three", when: { whot.penaltyOnViewer != nil }),
        Picture(label: "A move that ends the game: the market can't cover it", when: { whot.nextTapEndsGameOnCount }),
        Picture(label: "A big hand", when: { whot.phase == .playPhase && whot.displayedHand.count > 11 }),
        Picture(label: "Another seat's turn", who: .waiting, when: { shown.phase == .playing && shown.discard.count > 3 }),
        Picture(label: "Another seat's turn, a shape called", who: .waiting, when: { shown.phase == .playing && shown.topCard?.isWhot == true && shown.calledSuit != nil }),
        Picture(label: "Watching", who: .watching, when: { shown.phase == .playing && shown.discard.count > 3 }),
        Picture(label: "Moves being shown", who: .playing, seconds: 0.35, when: { whot.pendingSteps.count > 4 }),
        Picture(label: "Seats passed over", who: .playing, seconds: 0.35, when: { if case .skipped? = event { return true } else { return false } }),
        Picture(label: "General Market", who: .playing, seconds: 0.6, when: { if case .generalMarketDrawn? = event { return true } else { return false } }),
        Picture(label: "Down to the last card", who: .playing, seconds: 1.0, when: { plays { $0.hands.contains { $0.count == 1 } } }),
        Picture(label: "The market turned over", who: .playing, seconds: 0.4, when: { if case .marketReshuffled? = event { return true } else { return false } }),
        Picture(label: "End: the market ran out", who: .over, when: { shown.endedOnCount }),
        Picture(label: "End: a tie on the count", who: .over, when: { true }, taps: showTie), // too rare to wait for
        Picture(label: "Your turn, two people", people: 2, when: { isPlaying && shown.discard.count > 2 }),
        Picture(label: "Waiting, two people", who: .waiting, people: 2, when: { shown.phase == .playing && shown.discard.count > 2 }),
    ]

    private static var event: WhotEvent? { whot.pendingSteps.first?.step.event }

    /// A finished game of five, dealt by hand: the count ties three ways, so both of the tie-breaks are told, and the
    /// winner is the seat with the longest name.
    private static func showTie() {
        func card(_ suit: WhotSuit?, _ number: Int, _ nth: Int = 0) -> WhotCard { WhotCard.canonicalDeck.filter { $0.suit == suit && $0.number == number }[nth] }
        let big = [card(.circle, 14), card(.triangle, 14), card(.cross, 14), card(.square, 14)]
        let hands = [[card(.circle, 7), card(.circle, 10), card(.star, 4)], big, [card(.triangle, 8), card(.triangle, 13)],
                     [card(.circle, 8), card(.cross, 13)], [card(nil, 20, 0), card(nil, 20, 1), card(nil, 20, 2)]]
        let top = card(.triangle, 2), held = Set((hands.joined() + [top]).map(\.id))
        var table = WhotTable(seed: 1, playerCount: 5, phase: .gameOver, hands: hands, stock: [], discard: WhotCard.canonicalDeck.filter { !held.contains($0.id) } + [top],
                              calledSuit: top.suit, pendingPenalty: nil, currentSeat: 0, winningSeat: 0, marketRefillsLeft: 0)
        table.winningSeat = table.countWinner(turnOf: 0)
        let me = UUID()
        let state = WhotV2GameState(sessionID: UUID(), turnNumber: 30, seats: [me] + (1..<5).map { _ in UUID() }, seatCardBacks: Array(repeating: "cardBackRed", count: 5), table: table, senderSeat: 4, chatSize: 5)
        guard state.isWellFormed, let data = try? JSONEncoder().encode(state) else { fail("the tie isn't a table of Whot") }
        whot.loadState(from: data, isPlayersTurn: true, localParticipantID: me, is1v1: false, conversationID: "tie", isExplicitChange: true)
        while whot.simCommitNextStep() {}
        whot.simQueueDidEmpty()
    }
}

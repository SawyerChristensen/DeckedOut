import SwiftUI

enum YanivPictures: GamePictures {
    private static let yaniv = YanivManager.shared
    static var game: any (GameEngine & GroupChatCapable & TableSimPlayable) { yaniv }
    static let type = GameType.yaniv
    static let chats = [6, 2]
    static func table() -> some View { YanivRootView(game: yaniv) }
    static func bubble(_ data: Data, isFromMe: Bool, participant: UUID) -> some View {
        YanivTranscript(stateData: data, isFromMe: isFromMe, localParticipantID: participant)
    }
    static func putAwayPanels() { yaniv.roundResultToShow.map(yaniv.roundResultWasShown) }

    private static var shown: YanivTable { yaniv.displayTable }
    private static var isPlaying: Bool { yaniv.phase == .playPhase && yaniv.selectedCardIDs.isEmpty && !yaniv.callAwaitingDiscard }
    /// Cards of one rank in the hand, at least `count` of them.
    private static func set(_ count: Int) -> [YanivCard] {
        guard isPlaying else { return [] }
        let hand = yaniv.displayedHand
        return hand.compactMap { card in card.card.map { rank in hand.filter { $0.card?.rank == rank.rank } } }.first { $0.count >= count } ?? []
    }
    private static func raise(_ cards: [YanivCard]) { cards.forEach(yaniv.toggleSelection) }
    /// Two cards that no discard holds together.
    private static var mismatch: [YanivCard] {
        guard isPlaying, let first = yaniv.displayedHand.first, let other = yaniv.displayedHand.first(where: { !YanivManager.canComplete([first, $0], from: yaniv.displayedHand) && $0.id != first.id }) else { return [] }
        return [first, other]
    }

    static let pictures: [Picture] = [
        Picture(label: "Your turn", when: { isPlaying && !yaniv.canCallYanivForViewer }),
        Picture(label: "A pair raised, no draw picked", when: { !set(2).isEmpty }, taps: { raise(set(2)) }, undo: { yaniv.cancelSelection(haptic: false) }),
        Picture(label: "Three raised, drawing from the stock", when: { !set(3).isEmpty }, taps: { raise(set(3)); yaniv.chooseDrawSource(.stock) }, undo: { yaniv.cancelSelection(haptic: false) }),
        Picture(label: "A card raised, drawing from the pile", when: { isPlaying && shown.lastPlay.count > 1 }, taps: { raise([yaniv.displayedHand[0]]); yaniv.chooseDrawSource(.pickupLast) }, undo: { yaniv.cancelSelection(haptic: false) }),
        Picture(label: "Two raised that don't go together", when: { !mismatch.isEmpty }, taps: { raise(mismatch) }, undo: { yaniv.cancelSelection(haptic: false) }),
        Picture(label: "Low enough to call Yaniv", when: { isPlaying && yaniv.canCallYanivForViewer }),
        Picture(label: "Called and won, first turn of the next round", when: { yaniv.phase == .playPhase && yaniv.selectedCardIDs.isEmpty && yaniv.callAwaitingDiscard }),
        Picture(label: "Another seat's turn", who: .waiting, when: { shown.phase == .playing && shown.roundNumber > 1 && shown.lastPlay.count > 1 && !yaniv.isEliminated }),
        Picture(label: "Out of the game", who: .waiting, when: { yaniv.isEliminated }),
        Picture(label: "Watching", who: .watching, when: { shown.phase == .playing && shown.lastPlay.count > 1 }),
        Picture(label: "Moves being shown", who: .playing, seconds: 0.35, when: { yaniv.pendingSteps.count > 3 }),
        Picture(label: "Round results", who: .playing, seconds: 1.6, when: { scored { !$0.isAsaf } }),
        Picture(label: "Round results, Asaf", who: .playing, seconds: 1.6, when: { scored { $0.isAsaf } }),
        Picture(label: "Round results, someone is out", who: .playing, seconds: 1.6, when: { scored { !$0.newlyEliminated.isEmpty } }),
        Picture(label: "Your turn, two people", people: 2, when: { isPlaying }),
        Picture(label: "Waiting, two people", who: .waiting, people: 2, when: { shown.phase == .playing && shown.roundNumber > 1 }),
        Picture(label: "Round results, two people", who: .playing, people: 2, seconds: 1.6, when: { scored { _ in true } }),
    ]

    private static func scored(_ matches: (YanivRoundResult) -> Bool) -> Bool {
        if case .roundScored(let result)? = yaniv.pendingSteps.first?.step.event { return matches(result) }
        return false
    }
}

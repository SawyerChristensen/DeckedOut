import SwiftUI

enum EuchrePictures: GamePictures {
    private static let euchre = EuchreManager.shared
    static var game: any (GameEngine & GroupChatCapable & TableSimPlayable) { euchre }
    static let type = GameType.euchre
    static let chats = [5]
    static func table() -> some View { EuchreRootView(game: euchre) }
    static func bubble(_ data: Data, isFromMe: Bool, participant: UUID) -> some View {
        EuchreTranscript(stateData: data, isFromMe: isFromMe, localParticipantID: participant)
    }
    static func putAwayPanels() { euchre.owedHandResult.map(euchre.handResultWasShown) }

    private static var shown: EuchreTable { euchre.displayTable }
    private static var cardsInTrick: Int { shown.currentTrick.compactMap { $0 }.count }
    private static var isBidding: Bool { euchre.phase == .biddingPhase && !euchre.pendingAlone }

    static let pictures: [Picture] = [
        Picture(label: "Bidding, first round", when: { isBidding && shown.phase == .biddingRound1 && !euchre.isDealer }),
        Picture(label: "Bidding, first round, you deal", when: { isBidding && shown.phase == .biddingRound1 && euchre.isDealer }),
        Picture(label: "Bidding, first round, going alone", when: { isBidding && shown.phase == .biddingRound1 && shown.handNumber > 0 },
                taps: { euchre.toggleAlone() }, undo: { euchre.toggleAlone() }),
        Picture(label: "Bidding, second round", when: { isBidding && shown.phase == .biddingRound2 }),
        Picture(label: "Another seat's bid", who: .waiting, when: { shown.phase == .biddingRound2 }),
        Picture(label: "Discarding, nothing picked", when: { euchre.phase == .discardPhase && euchre.pendingDiscard == nil }),
        Picture(label: "Discarding, one picked", when: { euchre.phase == .discardPhase && euchre.pendingDiscard == nil },
                taps: { euchre.selectDiscard(euchre.displayedPlayerHand[2]) }, undo: { euchre.selectDiscard(euchre.displayedPlayerHand[2]) }),
        Picture(label: "Your turn, three cards in the trick", when: { euchre.phase == .playPhase && cardsInTrick == 3 && shown.trickNumber > 0 && shown.handNumber > 0 }),
        Picture(label: "A card that can't be played was tapped", when: { euchre.phase == .playPhase && euchre.playableCardIDs.count < euchre.displayedPlayerHand.count },
                taps: { euchre.displayedPlayerHand.first { !euchre.playableCardIDs.contains($0.id) }.map(euchre.play) },
                undo: { euchre.clearFollowSuitHint() }),
        Picture(label: "Another seat's turn", who: .waiting, when: { shown.phase == .playing && cardsInTrick == 2 && !shown.alone }),
        Picture(label: "Partner plays alone", who: .waiting, when: { shown.phase == .playing && euchre.viewerIsSittingOut && cardsInTrick > 0 }),
        Picture(label: "Watching", who: .watching, when: { shown.phase == .playing && cardsInTrick == 3 }),
        Picture(label: "Moves being shown", who: .playing, seconds: 0.35, when: { euchre.pendingSteps.count > 3 && shown.phase == .playing }),
        Picture(label: "Hand thrown in", who: .playing, seconds: 0.5, when: { euchre.pendingSteps.first?.step.event == .thrownIn }),
        Picture(label: "Hand results, made it", who: .playing, seconds: 1.3, when: { scored { !$0.euchred } }),
        Picture(label: "Hand results, euchred", who: .playing, seconds: 1.3, when: { scored { $0.euchred } }),
    ]

    private static func scored(_ matches: (EuchreHandResult) -> Bool) -> Bool {
        if case .handScored(let result)? = euchre.pendingSteps.first?.step.event { return matches(result) }
        return false
    }
}

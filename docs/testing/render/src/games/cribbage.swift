import SwiftUI

enum CribbagePictures: GamePictures {
    private static let cribbage = CribbageManager.shared
    static var game: any (GameEngine & GroupChatCapable & TableSimPlayable) { cribbage }
    static let type = GameType.cribbage
    static let chats = [5, 3, 2]
    static func table() -> some View { CribbageRootView(game: cribbage) }
    static func bubble(_ data: Data, isFromMe: Bool, participant: UUID) -> some View {
        CribbageTranscript(stateData: data, isFromMe: isFromMe, localParticipantID: participant)
    }
    static func putAwayPanels() { if cribbage.owedCount != nil { cribbage.countWasShown() } }

    private static var shown: CribbageTable { cribbage.displayTable }
    private static var isPlaying: Bool { cribbage.phase == .playPhase && cribbage.raisedCardID == nil }
    private static func pick(_ count: Int) { cribbage.displayedPlayerHand.prefix(count).forEach(cribbage.toggleCribSelection) }

    static let pictures: [Picture] = [
        Picture(label: "Discarding, nothing picked", when: { cribbage.phase == .discardPhase && cribbage.selectedForCrib.isEmpty }),
        Picture(label: "Discarding, one picked", when: { cribbage.phase == .discardPhase && cribbage.selectedForCrib.isEmpty }, taps: { pick(1) }, undo: { pick(1) }),
        Picture(label: "Discarded, waiting for the others", who: .waiting, when: { shown.phase == .discarding && !shown.keptHands[cribbage.viewerSeat].isEmpty }),
        Picture(label: "Your turn", when: { isPlaying && shown.countCards.count > 2 && shown.handNumber > 0 }),
        Picture(label: "Your turn, some cards can't be played", when: { isPlaying && (1..<cribbage.displayedPlayerHand.count).contains(cribbage.playableCardIDs.count) }),
        Picture(label: "Your turn, a card raised", when: { isPlaying && shown.countCards.count > 1 },
                taps: { cribbage.displayedPlayerHand.first { cribbage.playableCardIDs.contains($0.id) }.map(cribbage.raise) }),
        Picture(label: "Another seat's turn", who: .waiting, when: { shown.phase == .pegging && shown.countCards.count > 1 && shown.handNumber > 0 }),
        Picture(label: "A dealer at the side to act", who: .waiting, when: { shown.phase == .pegging && shown.actor == shown.dealer && cribbage.mySeat != nil && (shown.dealer - cribbage.viewerSeat + 4) % 4 == 3 }),
        Picture(label: "Your turn, six cards on the count", when: { isPlaying && shown.countCards.count == 6 }),
        Picture(label: "Seven cards on the count", who: .waiting, when: { shown.phase == .pegging && shown.countCards.count >= 7 }),
        Picture(label: "Watching", who: .watching, when: { shown.phase == .pegging && shown.countCards.count > 1 }),
        Picture(label: "Moves being shown", who: .playing, seconds: 0.35, when: { cribbage.pendingSteps.count > 3 && shown.phase == .pegging }),
        Picture(label: "A card that scores", who: .playing, seconds: 0.9, when: { if case .played(_, _, _, let score)? = event { return score.total > 1 } else { return false } }),
        Picture(label: "Go", who: .playing, seconds: 0.5, when: { if case .go? = event { return true } else { return false } }),
        Picture(label: "Counting a hand", who: .playing, seconds: 1.3, when: { if case .showHand(_, _, let score)? = event { return score.total > 5 } else { return false } }),
        Picture(label: "Counting a hand worth nothing", who: .playing, seconds: 1.3, when: { if case .showHand(_, _, let score)? = event { return score.total == 0 } else { return false } }),
        Picture(label: "Counting the crib", who: .playing, seconds: 1.3, when: { if case .showCrib(_, _, let score)? = event { return score.total > 3 } else { return false } }),
        Picture(label: "Your turn, three people", people: 3, when: { isPlaying && shown.countCards.count > 2 }),
        Picture(label: "Discarding, two picked, two people", people: 2, when: { cribbage.phase == .discardPhase && cribbage.selectedForCrib.isEmpty }, taps: { pick(2) }, undo: { pick(2) }),
        Picture(label: "Your turn, two people", people: 2, when: { isPlaying && shown.countCards.count > 1 && shown.handNumber > 1 }),
        Picture(label: "Waiting, two people", who: .waiting, people: 2, when: { shown.phase == .pegging && shown.countCards.count > 1 }),
        Picture(label: "Counting a hand, two people", who: .playing, people: 2, seconds: 1.3, when: { if case .showHand(_, _, let score)? = event { return score.total > 5 } else { return false } }),
    ]

    private static var event: CribbageEvent? { cribbage.pendingSteps.first?.step.event }
}

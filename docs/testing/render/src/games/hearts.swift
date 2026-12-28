import SwiftUI

enum HeartsPictures: GamePictures {
    private static let hearts = HeartsManager.shared
    static var game: any (GameEngine & GroupChatCapable & TableSimPlayable) { hearts }
    static let type = GameType.hearts
    static let chats = [5]
    @ViewBuilder static func table() -> some View {
        if showsBubble, let message = newestMessage {
            bubble(message, isFromMe: false, participant: hearts.localParticipantID ?? UUID())
                .fixedSize(horizontal: false, vertical: true)
                .frame(width: 270)
        } else {
            HeartsRootView(game: hearts)
        }
    }
    static func bubble(_ data: Data, isFromMe: Bool, participant: UUID) -> some View {
        HeartsTranscript(stateData: data, isFromMe: isFromMe, localParticipantID: participant)
    }
    /// For the bubbles only this game has: the message on the table's screen as its sender sent it, in place of the table.
    private static var showsBubble = false
    private static var newestMessage: Data? {
        guard let session = hearts.sessionID, let kept = SessionRecords.data(forKey: "\(hearts.gameType.rawValue)_newest_\(session.uuidString)"),
              let state = (try? JSONSerialization.jsonObject(with: kept) as? [String: Any])?["state"] else { return nil }
        return try? JSONSerialization.data(withJSONObject: state)
    }
    static func putAwayPanels() { hearts.owedHandResult.map(hearts.handResultWasShown) }

    private static var shown: HeartsTable { hearts.displayTable }
    private static var cardsInTrick: Int { shown.currentTrick.compactMap { $0 }.count }

    static let pictures: [Picture] = [
        Picture(label: "Passing, nothing picked", when: { hearts.phase == .passingPhase && hearts.pendingPass.isEmpty }),
        Picture(label: "Passing, three picked", when: { hearts.phase == .passingPhase && hearts.pendingPass.isEmpty },
                taps: { hearts.displayedPlayerHand.prefix(6).suffix(3).forEach(hearts.togglePassCard) },
                undo: { hearts.pendingPass.forEach(hearts.togglePassCard) }),
        Picture(label: "Passed, waiting for the others", who: .waiting, when: { shown.phase == .passing && shown.passes[hearts.viewerSeat] != nil }),
        Picture(label: "Your turn, cards just received", when: { hearts.phase == .playPhase && shown.trickNumber == 0 && !hearts.receivedCardIDs.isEmpty }),
        Picture(label: "Your turn, three cards in the trick", when: { hearts.phase == .playPhase && cardsInTrick == 3 && shown.trickNumber > 2 && shown.handNumber > 0 }),
        Picture(label: "A card that can't be played was tapped", when: { hearts.phase == .playPhase && cardsInTrick > 0 && hearts.playableCardIDs.count < hearts.displayedPlayerHand.count },
                taps: { hearts.displayedPlayerHand.first { !hearts.playableCardIDs.contains($0.id) }.map(hearts.play) },
                undo: { hearts.clearRefusedPlay() }),
        Picture(label: "Another seat's turn", who: .waiting, when: { shown.phase == .playing && cardsInTrick == 2 && shown.trickNumber < 4 && shown.handNumber > 0 }),
        Picture(label: "A hand with no pass", who: .waiting, when: { shown.phase == .playing && hearts.holdNote != nil }),
        Picture(label: "Watching", who: .watching, when: { shown.phase == .playing && cardsInTrick == 3 && shown.trickNumber > 1 }),
        Picture(label: "Moves being shown", who: .playing, seconds: 0.35, when: { hearts.pendingSteps.count > 3 && shown.phase == .playing }),
        Picture(label: "Hand results", who: .playing, seconds: 1.3, when: { scored { $0.moonShooter == nil } }),
        Picture(label: "Hand results, shot the moon", who: .playing, seconds: 1.3, when: { scored { $0.moonShooter != nil } }),
        Picture(label: "Bubble, someone watching the pass", who: .watching, when: { shown.phase == .passing && shown.handNumber > 0 }, taps: { showsBubble = true }, undo: { showsBubble = false }),
        Picture(label: "Bubble, someone watching between two tricks", who: .watching, when: { shown.phase == .playing && cardsInTrick == 0 && shown.trickNumber > 3 }, taps: { showsBubble = true }, undo: { showsBubble = false }),
    ]

    private static func scored(_ matches: (HeartsHandResult) -> Bool) -> Bool {
        if case .handScored(let result)? = hearts.pendingSteps.first?.step.event { return matches(result) }
        return false
    }
}

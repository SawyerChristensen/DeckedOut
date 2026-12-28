import SwiftUI

enum IdiotPictures: GamePictures {
    private static let idiot = IdiotManager.shared
    static var game: any (GameEngine & GroupChatCapable & TableSimPlayable) { idiot }
    static let type = GameType.idiot
    static let chats = [6, 2]
    static func table() -> some View { IdiotRootView(game: idiot) }
    static func bubble(_ data: Data, isFromMe: Bool, participant: UUID) -> some View {
        IdiotTranscript(stateData: data, isFromMe: isFromMe, localParticipantID: participant)
    }
    static func rules() -> RulesView { RulesView(gameType: .idiot, idiotVariant: variant) }

    private static let variant = IdiotManager.variantForNewGames
    private static var shown: IdiotTable { idiot.displayTable }
    private static var isSwapping: Bool { idiot.phase == .swapPhase && idiot.swapPick == nil && idiot.swapArrangement == nil }
    private static var isPlaying: Bool { idiot.phase == .playPhase && idiot.selectedCards.isEmpty && !idiot.isPickUpArmed }
    private static var isPlayingHand: Bool { isPlaying && idiot.viewerZone == .hand && !idiot.mustPickUp && shown.pile.count > 1 }
    /// Cards of one rank that could be raised together.
    private static var pair: [Card] {
        let legal = idiot.displayedPlayerHand.filter { idiot.legalCardIDs.contains($0.id) }
        return legal.map { card in legal.filter { $0.rank == card.rank } }.first { $0.count > 1 } ?? []
    }

    static let pictures: [Picture] = [
        Picture(label: "Swapping, nothing picked", when: { isSwapping }),
        Picture(label: "Swapping, one picked", when: { isSwapping },
                taps: { idiot.tap(idiot.displayedPlayerHand[1], zone: .hand) }, undo: { idiot.tap(idiot.displayedPlayerHand[1], zone: .hand) }),
        Picture(label: "Swapping, two changed places", when: { isSwapping },
                taps: { idiot.tap(idiot.displayedPlayerHand[1], zone: .hand); idiot.tap(idiot.displayedPlayerFaceUp[0], zone: .faceUp) }),
        Picture(label: "Ready, waiting for the others", who: .waiting, when: { shown.phase == .swapping && shown.ready[idiot.viewerSeat] }),
        Picture(label: "Your turn", when: { isPlayingHand }),
        Picture(label: "Your turn, two raised", when: { isPlayingHand && !pair.isEmpty }, taps: { pair.forEach { idiot.tap($0, zone: .hand) } }),
        Picture(label: "Nothing to play: pick up", when: { isPlaying && idiot.viewerZone == .hand && idiot.mustPickUp }),
        Picture(label: "A big hand", when: { isPlaying && idiot.displayedPlayerHand.count > 12 }),
        Picture(label: "Playing the cards face up", when: { isPlaying && idiot.viewerZone == .faceUp && !idiot.mustPickUp }),
        Picture(label: "Another seat's turn", who: .waiting, when: { shown.phase == .playing && shown.pile.count > 3 && idiot.viewerZone == .hand }),
        Picture(label: "Out of the game", who: .waiting, when: { shown.phase == .playing && shown.finishOrder.contains(idiot.viewerSeat) }),
        Picture(label: "Watching", who: .watching, when: { shown.phase == .playing && shown.pile.count > 2 }),
        Picture(label: "Moves being shown", who: .playing, seconds: 0.35, when: { idiot.pendingSteps.count > 4 && shown.phase == .playing }),
        Picture(label: "The pile burned", who: .playing, seconds: 0.22, when: { if case .burned? = event { return true } else { return false } }),
        Picture(label: "Your turn, two people", people: 2, when: { isPlayingHand }),
        Picture(label: "Waiting, two people", who: .waiting, people: 2, when: { shown.phase == .playing && shown.pile.count > 2 && shown.stock.isEmpty }),
    ] + (variant == .vandtia ? [
        Picture(label: "Picking up by choice, first tap", when: { isPlayingHand && idiot.canPickUp }, taps: { idiot.pickUp() }),
    ] : [
        Picture(label: "Playing blind", when: { isPlaying && idiot.canPlayBlind && shown.pile.count > 0 }),
    ])

    private static var event: IdiotEvent? { idiot.pendingSteps.first?.step.event }
}

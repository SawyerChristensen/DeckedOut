import SwiftUI

enum ScopaPictures: GamePictures {
    private static let scopa = ScopaManager.shared
    static var game: any (GameEngine & GroupChatCapable & TableSimPlayable) { scopa }
    static let type = GameType.scopa
    static let chats = [5, 3, 2]
    static func table() -> some View { ScopaRootView(game: scopa) }
    static func bubble(_ data: Data, isFromMe: Bool, participant: UUID) -> some View {
        ScopaTranscript(stateData: data, isFromMe: isFromMe, localParticipantID: participant)
    }
    static func putAwayPanels() { scopa.owedRoundResult.map { scopa.roundResultsWereRead(round: $0.round) } }

    private static var shown: ScopaTable { scopa.displayTable }
    private static var isPlaying: Bool { scopa.phase == .playPhase && scopa.selectedHandCard == nil }
    /// The first card of the hand whose captures are as asked.
    private static func card(_ matches: ([[Card]]) -> Bool) -> Card? {
        guard isPlaying else { return nil }
        return scopa.displayedHand.first { matches(shown.captureOptions(for: $0)) }
    }
    private static func takesOne(_ options: [[Card]]) -> Bool { options.count == 1 && options[0].count > 1 }
    private static func takesNone(_ options: [[Card]]) -> Bool { options == [[]] }
    private static func takesEither(_ options: [[Card]]) -> Bool { options.count > 1 }

    static let pictures: [Picture] = [
        Picture(label: "Your turn", when: { isPlaying && shown.tableCards.count > 2 && shown.roundNumber > 0 }),
        Picture(label: "A card raised that captures", when: { card(takesOne) != nil }, taps: { card(takesOne).map(scopa.tapHand) }, undo: { scopa.cancelSelection(haptic: false) }),
        Picture(label: "A card raised that stays on the table", when: { card(takesNone) != nil }, taps: { card(takesNone).map(scopa.tapHand) }, undo: { scopa.cancelSelection(haptic: false) }),
        Picture(label: "A card raised, a choice of captures", when: { card(takesEither) != nil }, taps: { card(takesEither).map(scopa.tapHand) }, undo: { scopa.cancelSelection(haptic: false) }),
        Picture(label: "A choice of captures, one picked", when: { card(takesEither) != nil },
                taps: { card(takesEither).map(scopa.tapHand); shown.tableCards.first { scopa.highlightedTableCards.contains($0.id) }.map(scopa.tapTable) },
                undo: { scopa.cancelSelection(haptic: false) }),
        Picture(label: "A full table", when: { isPlaying && shown.tableCards.count > 7 }),
        Picture(label: "Another seat's turn", who: .waiting, when: { shown.phase == .playing && shown.tableCards.count > 1 && shown.roundNumber > 0 && shown.scope.contains { $0 > 0 } }),
        Picture(label: "Watching", who: .watching, when: { shown.phase == .playing && shown.tableCards.count > 1 && shown.captured.allSatisfy { !$0.isEmpty } }),
        Picture(label: "A scopa", who: .playing, seconds: 0.75, when: { if case .captured(_, _, _, true)? = event { return true } else { return false } }),
        Picture(label: "Moves being shown", who: .playing, seconds: 0.35, when: { scopa.pendingSteps.count > 3 && shown.phase == .playing }),
        Picture(label: "Round results", who: .playing, seconds: 1.3, when: { if case .roundScored? = event { return true } else { return false } }),
        Picture(label: "Your turn, three people", people: 3, when: { isPlaying && shown.tableCards.count > 2 }),
        Picture(label: "Round results, three people", who: .playing, people: 3, seconds: 1.3, when: { if case .roundScored? = event { return true } else { return false } }),
        Picture(label: "Your turn, two people", people: 2, when: { isPlaying && shown.tableCards.count > 2 && shown.captured.allSatisfy { !$0.isEmpty } }),
        Picture(label: "Waiting, two people", who: .waiting, people: 2, when: { shown.phase == .playing && shown.tableCards.count > 1 }),
        Picture(label: "Round results, two people", who: .playing, people: 2, seconds: 1.3, when: { if case .roundScored? = event { return true } else { return false } }),
    ]

    private static var event: ScopaEvent? { scopa.pendingSteps.first?.step.event }
}

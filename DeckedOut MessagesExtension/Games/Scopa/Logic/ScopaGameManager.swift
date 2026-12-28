//
//  ScopaGameManager.swift
//  DeckedOut
//

import Foundation
import UIKit

// MARK: The Game Engine
/// Scopa on top of `TableSession`, which loads and sends the payloads, runs the lobby and owns the animation queue.
/// This class adds what only Scopa knows: what its views display and what the player can tap.
/// The rules live entirely in `ScopaTable`; this class never decides legality itself.
final class ScopaManager: TableSession<ScopaTable> {
    static let shared = ScopaManager()

    @Published var selectedHandCard: Card? = nil //the hand card picked to play, not played until confirmed. Local only
    @Published var selectedTableCards: [Card] = [] //the table cards picked to capture with it. Local only
    @Published private(set) var refusedTapCount: Int = 0 //bumped on every tap that did nothing, so the hint can be seen to say why

    private var moveSummary: String? = nil
    private var lastPlay: (decision: ScopaDecision, steps: [ScopaStep])? = nil //what this device played last, and what it did
    private var liveStepIDs: Set<Int> = [] //the steps the player's own taps have queued on this visit, until each is shown
    private var isCommittingLiveStep = false

    private init() {
        super.init(placeholder: ScopaTable.newGame(playerCount: 2, seed: 0))
    }

    // MARK: - What the session asks of the game

    override var gameType: GameType { .scopa }

    /// Two to four seats, as many as the conversation has people: two or three play for themselves, four pair up.
    /// In a bigger conversation the first four to join play and the rest watch.
    override func seatCount(forChatOf people: Int) -> Int? { min(max(people, 2), 4) }
    override func newTable(seatCount: Int, seed: UInt64) -> ScopaTable { .newGame(playerCount: seatCount, seed: seed) }
    override func seatWon(_ seat: Int, in table: ScopaTable) -> Bool { table.winningTeam == table.team(of: seat) }

    override func recordWin(sessionID: UUID) {
        WinTracker.shared.recordWinOnce(for: "Scopa", sessionID: sessionID)
        GameCenterManager.shared.reportWin(firstWin: .firstWinScopa)
    }

    override func didRevealGameEnd(didWin: Bool) {
        SoundManager.instance.playGameEnd(didWin: didWin)
    }

    override func didCommit(_ step: ScopaStep) {
        switch step.event {
        case .trailed, .captured:
            SoundManager.instance.playCardSlap()
            HapticManager.instance.playCardSlap()
        case .roundBegan, .dealt, .sweptRemaining:
            SoundManager.instance.playCardDeal()
        case .roundScored, .gameOver:
            break //a round's panel is going up now: it stays owed until it is put away (`owedRoundResult`)
        }
        announcements(for: step, isLive: isCommittingLiveStep).forEach(Self.postAnnouncement)
    }

    /// Notes whether the step is one the player's own tap queued during this visit, for what `didCommit` says about
    /// it: a card just played needs no telling, the same card played back on a later open does.
    override func commitStep(id: Int) {
        isCommittingLiveStep = pendingSteps.first?.id == id && liveStepIDs.remove(id) != nil
        super.commitStep(id: id)
        isCommittingLiveStep = false
    }

    override func didLoad(keepingInput: Bool) {
        // A raised card survives a message arriving for the game on screen, as far as it is still a play the player can make.
        if !keepingInput || !selectionIsValid(card: selectedHandCard, captures: selectedTableCards) {
            selectedHandCard = nil
            selectedTableCards = []
        }
        if !keepingInput {
            lastPlay = nil
            liveStepIDs = [] //a bubble being opened starts the queue over: nothing in it is the player's doing on this visit
        }
    }

    override func didPerform(_ decision: ScopaDecision, steps: [ScopaStep]) {
        lastPlay = (decision, steps)
        liveStepIDs.formUnion(pendingSteps.suffix(steps.count).map(\.id)) //the steps this play has just queued
    }

    override func willSend() {
        // The turn's last play is what the message says: a seat that ends a round and opens the next plays twice.
        moveSummary = lastPlay.map { Self.moveSummary(for: $0.decision, steps: $0.steps) }
        lastPlay = nil
    }

    /// "Played 7 of Diamonds": what every notification of a move says, so a group isn't told "Your turn" hundreds of times.
    override var lastMoveSummary: String? { moveSummary }

    // A card raised but not played, and the table cards picked with it, survive closing the extension.
    private struct RaisedCard: Codable {
        let card: Card
        let captures: [Card]
    }

    override func stashExtra() -> Data? {
        guard let card = selectedHandCard else { return nil }
        return try? JSONEncoder().encode(RaisedCard(card: card, captures: selectedTableCards))
    }

    override func restoreStashExtra(_ data: Data?) {
        guard let data, let raised = try? JSONDecoder().decode(RaisedCard.self, from: data),
              selectionIsValid(card: raised.card, captures: raised.captures) else { return }
        selectedHandCard = raised.card
        selectedTableCards = raised.captures
    }

    /// Skip jumps over a results panel like everything else; the round's results are then put up once the table
    /// has settled (`owedRoundResult`), since what a round scored isn't an animation.
    override func skipPendingSteps() {
        super.skipPendingSteps()
        liveStepIDs = []
        turnAnnouncements.forEach(Self.postAnnouncement)
    }

    enum TurnPhase {
        case animationPhase // Steps are still animating
        case playPhase      // The viewer's turn to play a card and choose what it captures
        case idlePhase      // Someone else's decision, or watching / joining / waiting for players
        case gameEndPhase   // The game is over and every step has been shown
    }

    var phase: TurnPhase {
        switch moment {
        case .idle: return .idlePhase
        case .animating: return .animationPhase
        case .over: return .gameEndPhase
        case .deciding: return .playPhase
        }
    }

    // MARK: - Display state (views read only these)

    var playerCount: Int { displayTable.playerCount }

    /// The viewer's team index (a seat's own index unless four players pair up).
    var viewerTeam: Int { displayTable.team(of: viewerSeat) }
    /// The viewer's partner in a four-player game (the seat across), else nil.
    var partnerSeat: Int? { playerCount == 4 ? (viewerSeat + 2) % 4 : nil }

    /// The other seats in table order, clockwise from the viewer (1-3 of them).
    var opponentSeats: [Int] { (1..<max(playerCount, 1)).map { (viewerSeat + $0) % playerCount } }

    /// Names the deal the hands on screen are from: the round, and how much of the deck is left to deal. A hand's
    /// cards are dealt in again whenever it changes, so a card that comes back to the same seat in a later deal
    /// arrives with the others instead of standing where it was.
    var dealKey: Int { displayTable.roundNumber * 100 + displayTable.stock.count }

    /// Always shown sorted by suit, then rank, so the hand never reshuffles under the player's finger.
    var displayedHand: [Card] {
        guard let seat = mySeat, displayTable.hands.indices.contains(seat) else { return [] }
        return displayTable.hands[seat].sorted { ($0.suit.rawValue, $0.rank.rawValue) < ($1.suit.rawValue, $1.rank.rawValue) }
    }

    /// The legal capture sets for the selected hand card (`[[]]` = it must be trailed). Empty with nothing selected.
    var legalOptionsForSelection: [[Card]] {
        guard phase == .playPhase, let card = selectedHandCard else { return [] }
        return displayTable.captureOptions(for: card)
    }

    /// Table cards that can still be added to the current selection and lead to a legal capture.
    var highlightedTableCards: Set<Int> {
        let chosen = Set(selectedTableCards.map(\.id))
        var ids = Set<Int>()
        for option in legalOptionsForSelection where chosen.isSubset(of: option.map(\.id)) {
            ids.formUnion(option.map(\.id))
        }
        return ids.subtracting(chosen)
    }

    /// True when the selected table cards are exactly one of the legal options, so Play can go ahead.
    /// A card that has to be trailed is legal with no table card picked.
    var isSelectionPlayable: Bool {
        let picked = selectedTableCards.map(\.id).sorted()
        return legalOptionsForSelection.contains { $0.map(\.id).sorted() == picked }
    }

    /// True when the selected card has no capture and will stay on the table.
    var selectionMustTrail: Bool { legalOptionsForSelection == [[]] }

    /// The cards a side has captured this round. Partners share a pile, as they do at a real table, so at four
    /// players a seat's plate counts its partner's captures too.
    func pile(forSeat seat: Int) -> [Card] {
        let table = displayTable
        return table.captured.indices.filter { table.team(of: $0) == table.team(of: seat) }.flatMap { table.captured[$0] }
    }

    /// The scopas a side has made this round.
    func scopas(forSeat seat: Int) -> Int {
        let table = displayTable
        return table.scope.indices.filter { table.team(of: $0) == table.team(of: seat) }.reduce(0) { $0 + table.scope[$1] }
    }

    // MARK: - GameEngine (authoritative, for MessagesViewController's send-time captions only)

    override var playerHand: [Card] {
        guard let seat = mySeat, table.hands.indices.contains(seat) else { return [] }
        return table.hands[seat]
    }

    // MARK: - Player actions

    /// A tap on one of the viewer's hand cards: picks it (or drops the pick). When only one capture is legal,
    /// the table cards it takes are picked with it.
    func tapHand(_ card: Card) {
        guard phase == .playPhase, displayedHand.contains(card) else {
            refuseTap()
            return
        }
        if selectedHandCard == card {
            cancelSelection()
            return
        }
        selectedHandCard = card
        let options = displayTable.captureOptions(for: card)
        selectedTableCards = options.count == 1 ? options[0] : []
        HapticManager.instance.playCardReorder()
        Self.postAnnouncement(selectionHint)
    }

    /// A tap on a table card: adds it to the capture or removes it. A card of another capture than the one being
    /// picked changes the pick over to it (another card of the same value, or a different sum), keeping the cards
    /// already picked that go with it too. Refused only when no legal capture of the raised card includes it.
    func tapTable(_ card: Card) {
        guard phase == .playPhase, selectedHandCard != nil, displayTable.tableCards.contains(card) else {
            refuseTap()
            return
        }
        let options = legalOptionsForSelection
        if let index = selectedTableCards.firstIndex(of: card) {
            selectedTableCards.remove(at: index)
        } else if highlightedTableCards.contains(card.id) {
            selectedTableCards.append(card)
        } else if options.contains(where: { $0.contains(card) }) {
            var kept: [Card] = []
            for other in selectedTableCards where options.contains(where: { option in (kept + [other, card]).allSatisfy(option.contains) }) {
                kept.append(other)
            }
            selectedTableCards = kept + [card]
        } else {
            refuseTap()
            return
        }
        HapticManager.instance.playCardReorder()
    }

    func confirmPlay() {
        guard phase == .playPhase, let card = selectedHandCard, isSelectionPlayable else {
            refuseTap()
            return
        }
        let captures = selectedTableCards
        cancelSelection(haptic: false)
        if !perform(ScopaDecision(card: card, captures: captures)) {
            selectedHandCard = card
            selectedTableCards = captures
        }
    }

    func cancelSelection(haptic: Bool = true) {
        guard selectedHandCard != nil || !selectedTableCards.isEmpty else { return }
        selectedHandCard = nil
        selectedTableCards = []
        if haptic { HapticManager.instance.playCardReorder() }
    }

    /// A tap that can't do anything: the error buzz, and the hint line says (and VoiceOver repeats) what can be done.
    private func refuseTap() {
        HapticManager.instance.playErrorFeedback()
        refusedTapCount += 1
        Self.postAnnouncement(selectionHint)
    }

    /// Whether `card` is one the local player could raise right now, with `captures` picked so far towards a legal capture.
    private func selectionIsValid(card: Card?, captures: [Card]) -> Bool {
        guard let card else { return captures.isEmpty }
        guard let seat = mySeat, table.actor == seat, table.hands.indices.contains(seat), table.hands[seat].contains(card) else { return false }
        let picked = Set(captures.map(\.id))
        return picked.count == captures.count && table.captureOptions(for: card).contains { picked.isSubset(of: $0.map(\.id)) }
    }

    // MARK: - A round's results, until they've been read

    private func readRoundsKey(_ sessionID: UUID) -> String { "\(gameType.rawValue)_shownRounds_\(sessionID.uuidString)" }

    /// How many of the game's rounds have had their results put away by the player on this device, counted from the first.
    private func readRoundCount(_ sessionID: UUID) -> Int {
        SessionRecords.data(forKey: readRoundsKey(sessionID)).flatMap { String(data: $0, encoding: .utf8) }.flatMap { Int($0) } ?? 0
    }

    /// The player has put away the results of round `number` (1-based).
    func roundResultsWereRead(round number: Int) {
        guard let sessionID, readRoundCount(sessionID) < number else { return }
        SessionRecords.set(Data(String(number).utf8), forKey: readRoundsKey(sessionID))
    }

    /// The results of the last round scored on screen, with its number (1-based), while the player on this device
    /// has yet to put them away: they closed with the panel up (its step has landed, so nothing queues it again),
    /// skipped past it, or came back after more turns than a message carries. The view puts the panel up before
    /// anything newer and calls `roundResultsWereRead(round:)` when it is put away, so a round is never lost to a
    /// close and, once put away, never comes back by itself.
    ///
    /// Between a round's last card and the next deal it is owed from the moment the round's own step has landed,
    /// which is when the deal or the end of the game is next in line: before that, the step brings the panel, and
    /// what the table remembers is still the round before. Nothing is owed once the game is over: Skip at the very
    /// end goes straight to the win screen, which has the totals, and the score board brings the round back.
    var owedRoundResult: (round: Int, result: ScopaRoundResult)? {
        guard let sessionID, lobbyIsFull, let result = displayTable.lastRound else { return nil }
        let round: Int
        switch displayTable.phase {
        case .playing: round = displayTable.roundNumber
        case .roundOver:
            switch pendingSteps.first?.step.event {
            case .roundBegan?, .gameOver?: round = displayTable.roundNumber + 1
            default: return nil
            }
        case .gameOver: return nil
        }
        return readRoundCount(sessionID) < round ? (round, result) : nil
    }
}

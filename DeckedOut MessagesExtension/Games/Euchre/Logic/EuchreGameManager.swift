//
//  EuchreGameManager.swift
//  DeckedOut
//

import Foundation
import UIKit

// MARK: The Game Engine
/// Euchre on top of `TableSession`, which loads and sends the payloads, runs the lobby and owns the animation queue.
/// This class adds what only Euchre knows: what its views display and what the player can tap.
/// The rules live entirely in `EuchreTable`; nothing here scores anything itself.
final class EuchreManager: TableSession<EuchreTable> {
    static let shared = EuchreManager()

    @Published var pendingAlone: Bool = false //the "Go alone" toggle on the bid bar; sent with the next call, then cleared
    @Published var pendingDiscard: Card? = nil //the card picked on the discard bar, not sent until confirmed
    @Published private(set) var showsFollowSuitHint: Bool = false //the player tapped a card the trick doesn't allow: the status line says why for a moment
    @Published private(set) var refusedPlayCount: Int = 0 //bumped on every refused card, so the same hint can be timed afresh

    private var lastPerformedSteps: [EuchreStep] = [] //what the newest local decision did: the move summary reads it
    private var moveSummary: String? = nil
    /// What the player's own taps have queued and the table has still to show, oldest first, and the queue they
    /// were put in. A step of the player's own seat that isn't among them has come back from a message: the
    /// extension closed before their move had played out, and the next open shows what was left of it, which
    /// can begin anywhere in the turn (at the trick it took, at the deal that followed, at the dealer's pickup).
    private var tappedSteps: [EuchreStep] = []
    private var tappedStepsQueue: Int = 0

    /// The last scored hand, until its results panel has had its time on screen. The panel stays up long after the
    /// step that scored the hand has landed, and a step that has landed doesn't come back: a player who closes with
    /// the panel up, or skips past the step, would never be told who made it or who was euchred. So it is kept on
    /// file too, from the moment the step lands until the view calls `handResultWasShown(_:)`.
    @Published private(set) var unshownHandResult: EuchreHandResult? = nil

    /// The scored hand whose panel goes up before anything newer is shown. Every scored hand changes the score, so
    /// the score on the table says whether it is still the last one: a newer hand has a panel of its own, and a
    /// table from before this hand was scored has yet to get there. A finished game has the win screen.
    var owedHandResult: EuchreHandResult? {
        guard let result = unshownHandResult, !displayTable.isOver, displayTable.scores == result.scoresAfter else { return nil }
        return result
    }

    private init() {
        super.init(placeholder: EuchreTable.newGame(seed: 0))
    }

    // MARK: - What the session asks of the game

    override var gameType: GameType { .euchre }

    /// Exactly four seats in two partnerships, so it takes a conversation of at least four people.
    override func seatCount(forChatOf people: Int) -> Int? { people >= 4 ? 4 : nil }
    override func newTable(seatCount: Int, seed: UInt64) -> EuchreTable { .newGame(seed: seed) }
    override func seatWon(_ seat: Int, in table: EuchreTable) -> Bool { table.winningTeam == table.team(of: seat) }

    override func recordWin(sessionID: UUID) {
        WinTracker.shared.recordWinOnce(for: "Euchre", sessionID: sessionID)
        GameCenterManager.shared.reportWin(firstWin: .firstWinEuchre)
    }

    override func didRevealGameEnd(didWin: Bool) {
        SoundManager.instance.playGameEnd(didWin: didWin)
    }

    override func didCommit(_ step: EuchreStep) {
        var felt = false
        switch step.event {
        case .played:
            SoundManager.instance.playCardSlap()
            HapticManager.instance.playCardSlap()
            felt = true
        case .pickedUp, .discarded:
            SoundManager.instance.playCardSlap() //a card changed places here too
        case .trickWon:
            HapticManager.instance.playCardReorder()
            felt = true
        case .handScored(let result):
            keepHandResult(result)
        case .newDeal:
            SoundManager.instance.playCardDeal()
        default:
            break
        }
        // A tick the moment the table turns to the player (the queue has emptied onto their bid, discard or play),
        // unless the step that brought it was felt already.
        if !felt, pendingSteps.isEmpty, moment == .deciding { HapticManager.instance.playCardReorder() }

        // A tap landing as it was made isn't read back to whoever made it. The same step shown again on a later
        // open is: by then it is news of the table like any other seat's, and it is where the account picks up.
        let wasJustTapped = tappedStepsQueue == stepsResetGeneration && tappedSteps.first == step
        if wasJustTapped { tappedSteps.removeFirst() }
        announcements(for: step, justTapped: wasJustTapped).forEach(Self.postAnnouncement)
    }

    override func didLoad(keepingInput: Bool) {
        pendingAlone = false
        pendingDiscard = nil
        showsFollowSuitHint = false
        lastPerformedSteps = []
        guard !keepingInput else { return }
        moveSummary = nil //another message is on screen now: a move sent again from it has only the standard caption
        unshownHandResult = savedHandResult()
    }

    override func didPerform(_ decision: EuchreDecision, steps: [EuchreStep]) {
        lastPerformedSteps = steps
        if tappedStepsQueue != stepsResetGeneration { //the queue was replaced or skipped since: nothing tapped is left in it
            tappedSteps = []
            tappedStepsQueue = stepsResetGeneration
        }
        tappedSteps += steps
        forgetHandResult() //the player has moved on to the next hand
    }

    /// Skip jumps over a results panel like everything else, but the new totals alone don't say who made the hand or
    /// who was euchred: the last hand skipped is still owed its panel. The end of the game has the win screen instead.
    override func skipPendingSteps() {
        if let last = pendingSteps.last?.step.after {
            for pending in pendingSteps {
                if case .handScored(let result) = pending.step.event { keepHandResult(result) }
            }
            if last.isOver { forgetHandResult() }
        }
        super.skipPendingSteps()
    }

    // MARK: - A scored hand's results

    private func handResultKey(_ sessionID: UUID) -> String { "euchre_handResult_\(sessionID.uuidString)" }

    private func savedHandResult() -> EuchreHandResult? {
        sessionID.flatMap { SessionRecords.data(forKey: handResultKey($0)) }.flatMap { try? JSONDecoder().decode(EuchreHandResult.self, from: $0) }
    }

    private func keepHandResult(_ result: EuchreHandResult) {
        unshownHandResult = result
        guard let sessionID, let data = try? JSONEncoder().encode(result) else { return }
        SessionRecords.set(data, forKey: handResultKey(sessionID))
    }

    private func forgetHandResult() {
        guard unshownHandResult != nil else { return }
        unshownHandResult = nil
        if let sessionID { SessionRecords.remove(handResultKey(sessionID)) }
    }

    /// The panel for `result` has had its time on screen, or the player sent it away.
    func handResultWasShown(_ result: EuchreHandResult) {
        guard unshownHandResult == result else { return }
        forgetHandResult()
    }

    override func willSend() {
        moveSummary = Self.moveSummary(of: turnDecisions, lastSteps: lastPerformedSteps)
    }

    override var lastMoveSummary: String? { moveSummary }

    // The bid bar's toggle and a discard picked but not confirmed survive closing the extension.
    private struct PendingInput: Codable {
        let alone: Bool
        let discard: Card?
    }

    override func stashExtra() -> Data? {
        guard pendingAlone || pendingDiscard != nil else { return nil }
        return try? JSONEncoder().encode(PendingInput(alone: pendingAlone, discard: pendingDiscard))
    }

    override func restoreStashExtra(_ data: Data?) {
        guard let data, let input = try? JSONDecoder().decode(PendingInput.self, from: data),
              let seat = mySeat, table.actor == seat, table.hands.indices.contains(seat) else { return }
        switch table.phase {
        case .biddingRound1, .biddingRound2:
            pendingAlone = input.alone
        case .dealerDiscard:
            if let card = input.discard, table.hands[seat].contains(card) { pendingDiscard = card }
        case .playing, .gameOver:
            break
        }
    }

    enum TurnPhase {
        case animationPhase // Steps are still animating
        case biddingPhase   // Waiting for the user to pass or call trump (either round)
        case discardPhase   // Waiting for the dealer (the user) to discard after picking up the up-card
        case playPhase      // Waiting for the user to play a card to the trick
        case idlePhase      // Someone else's decision, or watching / joining / waiting for players
        case gameEndPhase   // The game is over and every step has been shown
    }

    var phase: TurnPhase {
        switch moment {
        case .idle: return .idlePhase
        case .animating: return .animationPhase
        case .over: return .gameEndPhase
        case .deciding:
            switch displayTable.phase {
            case .biddingRound1, .biddingRound2: return .biddingPhase
            case .dealerDiscard:                 return .discardPhase
            case .playing:                       return .playPhase
            case .gameOver:                      return .gameEndPhase
            }
        }
    }

    // MARK: - Display state (views read only these)

    var leftOpponentSeat: Int { (viewerSeat + 1) % 4 }
    var acrossOpponentSeat: Int { (viewerSeat + 2) % 4 }
    var rightOpponentSeat: Int { (viewerSeat + 3) % 4 }

    var myTeam: Int { viewerSeat % 2 }
    var partnerSeat: Int { (viewerSeat + 2) % 4 }

    var isDealer: Bool { mySeat != nil && displayTable.dealer == viewerSeat }
    /// The table is waiting on this seat: its plate is ringed. Nobody is to act while a seat is still open.
    func isToAct(_ seat: Int) -> Bool { lobbyIsFull && displayTable.actor == seat }
    var trumpSuit: Suit? { displayTable.trump }
    var makerSeat: Int? { displayTable.maker }
    /// True while the viewer's partner is playing alone: this hand they only watch.
    var viewerIsSittingOut: Bool { mySeat != nil && displayTable.sitOut == viewerSeat }

    /// The two running team totals, indexed by team (seat % 2).
    var teamScores: [Int] { displayTable.scores }
    var myTeamScore: Int { displayTable.scores.indices.contains(myTeam) ? displayTable.scores[myTeam] : 0 }
    var opponentTeamScore: Int { displayTable.scores.indices.contains(1 - myTeam) ? displayTable.scores[1 - myTeam] : 0 }

    /// Always shown sorted: suit, then rank high to low with Ace high. Once trump is named the trump suit comes first
    /// and the left bower sorts with it (right bower, left bower, then A K Q 10 9), so the hand reads the way it plays.
    var displayedPlayerHand: [Card] {
        guard let seat = mySeat, displayTable.hands.indices.contains(seat) else { return [] }
        return sortedForDisplay(displayTable.hands[seat])
    }

    private func sortedForDisplay(_ cards: [Card]) -> [Card] {
        let table = displayTable
        func suitOrder(_ card: Card) -> Int {
            let suit = table.effectiveSuit(of: card)
            return suit == table.trump ? -1 : suit.rawValue
        }
        func strength(_ card: Card) -> Int {
            guard let trump = table.trump else { return EuchreTable.euchreStrength(card.rank) }
            if EuchreTable.isRightBower(card, trump: trump) { return 100 }
            if EuchreTable.isLeftBower(card, trump: trump) { return 99 }
            return EuchreTable.euchreStrength(card.rank)
        }
        return cards.sorted { (suitOrder($0), strength($1)) < (suitOrder($1), strength($0)) }
    }

    /// Where `card` will sit in the shown hand once it has joined it, counted from the left. The hand is always
    /// sorted, so the up-card the dealer takes has its place before it lands, and its flight ends there.
    func placeInDisplayedHand(of card: Card) -> Int {
        let hand = displayedPlayerHand
        return sortedForDisplay(hand + [card]).firstIndex(of: card) ?? hand.count
    }

    /// Names the deal on screen, and the seat it is seen from. It changes with every new hand, and the fans deal
    /// their cards in again when it does. The cards alone can't say so: a seat that sat a lone hand out still
    /// holds its five, everyone holds theirs when a hand is thrown in, and any of them may be dealt to the same
    /// seat again. (Hand numbers stay under `EuchreTable.handLimit`.)
    var dealKey: Int { displayTable.handNumber * 4 + viewerSeat }

    var playableCardIDs: Set<Int> {
        guard phase == .playPhase else { return [] }
        return Set(displayTable.legalPlays(forSeat: viewerSeat).map(\.id))
    }

    // MARK: - GameEngine (authoritative, for MessagesViewController's send-time captions only)

    override var playerHand: [Card] {
        guard let seat = mySeat, table.hands.indices.contains(seat) else { return [] }
        return table.hands[seat]
    }

    // MARK: - Player actions

    func pass() {
        guard phase == .biddingPhase else {
            HapticManager.instance.playErrorFeedback()
            return
        }
        pendingAlone = false
        perform(.pass)
    }

    /// Calls `suit` as trump (round 1: the up-card's suit; round 2: any other), going alone if the toggle is on.
    func call(_ suit: Suit) {
        guard phase == .biddingPhase, displayTable.legalCalls(forSeat: viewerSeat).contains(suit) else {
            HapticManager.instance.playErrorFeedback()
            return
        }
        let alone = pendingAlone
        pendingAlone = false
        perform(.call(suit: suit, alone: alone))
    }

    /// Switches the bid bar's "Go alone" on or off; it rides with whichever call is made next.
    func toggleAlone() {
        guard phase == .biddingPhase else {
            HapticManager.instance.playErrorFeedback()
            return
        }
        pendingAlone.toggle()
        HapticManager.instance.playCardReorder()
    }

    /// Picks the card to discard after the pickup, or takes the pick back.
    func selectDiscard(_ card: Card) {
        guard phase == .discardPhase else {
            HapticManager.instance.playErrorFeedback()
            return
        }
        pendingDiscard = (pendingDiscard?.id == card.id) ? nil : card
        HapticManager.instance.playCardReorder()
    }

    func confirmDiscard() {
        guard let card = pendingDiscard, phase == .discardPhase else {
            HapticManager.instance.playErrorFeedback()
            return
        }
        pendingDiscard = nil
        perform(.discard(card))
    }

    func play(_ card: Card) {
        guard phase == .playPhase else {
            HapticManager.instance.playErrorFeedback()
            return
        }
        guard playableCardIDs.contains(card.id) else {
            // The only cards a player holds and can't play are those off the suit led while they hold it. With the
            // left bower counting as trump that isn't always the suit printed on the card, so say so.
            HapticManager.instance.playErrorFeedback()
            showsFollowSuitHint = true
            refusedPlayCount += 1
            Self.postAnnouncement(Self.followSuitHint)
            return
        }
        showsFollowSuitHint = false
        perform(.play(card))
    }

    /// The hint for a refused card has been up long enough.
    func clearFollowSuitHint() {
        showsFollowSuitHint = false
    }
}

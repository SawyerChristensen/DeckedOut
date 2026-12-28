//
//  SpadesGameManager.swift
//  DeckedOut
//

import Foundation
import UIKit

/// A scored hand as its results panel tells it: what each team made of the hand, and the table right after the
/// scoring, which still carries that hand's bids and tricks.
struct SpadesScoredHand: Codable, Equatable {
    let results: [SpadesHandResult]
    let after: SpadesTable

    var handNumber: Int { after.handNumber }
    /// Whether one read back from a record has everything the panel indexes into.
    var isWellFormed: Bool { results.count == 2 && after.bids.count == 4 && after.tricksWon.count == 4 }

    init(results: [SpadesHandResult], after: SpadesTable) {
        self.results = results
        self.after = after
    }

    /// Nil unless `step` is the scoring of a hand.
    init?(_ step: SpadesStep) {
        guard case .handScored(let results) = step.event else { return nil }
        self.init(results: results, after: step.after)
    }
}

// MARK: The Game Engine
/// Spades on top of `TableSession`, which loads and sends the payloads, runs the lobby and owns the animation queue.
/// This class adds what only Spades knows: what its views display and what the player can tap.
/// The rules live entirely in `SpadesTable`; nothing here scores anything itself.
final class SpadesManager: TableSession<SpadesTable> {
    static let shared = SpadesManager()

    @Published var pendingBid: SpadesBid? = nil //the bid being dialed in on the bid sheet, not sent until confirmed

    /// What the turn just sent did, and which message it belongs to, so it can never be told of a later one. (The same
    /// message sent again takes the game's standard caption: `outgoingMoveSummary`.)
    private var sentMoveSummary: (sessionID: UUID, turnNumber: Int, text: String)? = nil

    /// The last hand scored on this device whose results panel has not had its time yet. The panel goes up as the
    /// scoring step lands, and a step that has landed is never queued again, so without this a panel the extension
    /// closed on, one that sat under "Your move wasn't sent.", or one that Skip jumped over would not be read at all.
    /// On file for the game until the view says the panel was shown (`handResultWasShown`).
    private(set) var unshownHandResult: SpadesScoredHand? = nil

    private init() {
        super.init(placeholder: SpadesTable.newGame(seed: 0))
    }

    // MARK: - What the session asks of the game

    override var gameType: GameType { .spades }

    /// Exactly four seats in two partnerships, so it takes a conversation of at least four people.
    override func seatCount(forChatOf people: Int) -> Int? { people >= 4 ? 4 : nil }
    override func newTable(seatCount: Int, seed: UInt64) -> SpadesTable { .newGame(seed: seed) }
    override func seatWon(_ seat: Int, in table: SpadesTable) -> Bool { table.winningTeam == table.team(ofSeat: seat) }

    override func recordWin(sessionID: UUID) {
        WinTracker.shared.recordWinOnce(for: "Spades", sessionID: sessionID)
        GameCenterManager.shared.reportWin(firstWin: .firstWinSpades)
    }

    override func didRevealGameEnd(didWin: Bool) {
        SoundManager.instance.playGameEnd(didWin: didWin)
    }

    override func didCommit(_ step: SpadesStep) {
        switch step.event {
        case .played:
            SoundManager.instance.playCardSlap()
            HapticManager.instance.playCardSlap()
        case .newDeal:
            SoundManager.instance.playCardDeal()
        case .handScored:
            keepUnshown(SpadesScoredHand(step)) //its panel goes up with this; until that has had its time, it is owed
        default:
            break
        }
        Self.postAnnouncement(announcement(for: step))
    }

    /// Skip jumps over the announcements like everything else; what is left to say is how the game stands now.
    /// The last hand scored among the steps it jumps over still gets its panel afterwards: the new scores alone
    /// don't say who was set or why a hundred points went. The end of the game has the win screen instead.
    override func skipPendingSteps() {
        guard let last = pendingSteps.last else { return }
        if last.step.after.isOver {
            keepUnshown(nil)
        } else if let scored = pendingSteps.reversed().lazy.compactMap({ SpadesScoredHand($0.step) }).first {
            keepUnshown(scored)
        }
        super.skipPendingSteps()
        Self.postAnnouncement(announcementAfterSkip)
    }

    override func didLoad(keepingInput: Bool) {
        // A bid being dialed in is kept only while it is still this player's bid to make.
        if !(keepingInput && mySeat != nil && table.canBid(viewerSeat)) { pendingBid = nil }
        unshownHandResult = savedUnshownHandResult()
    }

    // MARK: - The hand result still owed

    private func handResultKey(_ sessionID: UUID) -> String { "\(gameType.rawValue)_handResult_\(sessionID.uuidString)" }

    private func keepUnshown(_ scored: SpadesScoredHand?) {
        unshownHandResult = scored
        guard let sessionID else { return }
        if let scored, let data = try? JSONEncoder().encode(scored) {
            SessionRecords.set(data, forKey: handResultKey(sessionID))
        } else {
            SessionRecords.remove(handResultKey(sessionID))
        }
    }

    /// The note on file, while the game as loaded is still in that hand or the one after it. A later game state
    /// makes it stale; an earlier one is an older bubble, and the note is still good for the newest.
    private func savedUnshownHandResult() -> SpadesScoredHand? {
        guard let sessionID, let data = SessionRecords.data(forKey: handResultKey(sessionID)) else { return nil }
        guard let scored = try? JSONDecoder().decode(SpadesScoredHand.self, from: data), scored.isWellFormed,
              scored.after.seed == table.seed, table.handNumber <= scored.handNumber + 1 else {
            SessionRecords.remove(handResultKey(sessionID))
            return nil
        }
        return table.handNumber >= scored.handNumber ? scored : nil
    }

    /// The scored hand whose panel the view has to put up of its own accord: the scoring is behind the table on
    /// screen, and no step still waiting is going to show it.
    var owedHandResult: SpadesScoredHand? {
        guard let scored = unshownHandResult, !displayTable.isOver else { return nil }
        let scoringIsOnScreen = displayTable.handNumber == scored.handNumber
            && displayTable.hands.allSatisfy(\.isEmpty) && displayTable.currentTrick.allSatisfy { $0 == nil }
        guard scoringIsOnScreen || displayTable.handNumber == scored.handNumber + 1 else { return nil }
        let stepIsWaiting = pendingSteps.contains { SpadesScoredHand($0.step)?.handNumber == scored.handNumber }
        return stepIsWaiting ? nil : scored
    }

    /// The view's word that the hand's panel had its time: its dwell ended, it was tapped away, or the player
    /// moved on with it up. A panel the extension closed on is not reported, and comes back.
    func handResultWasShown(_ scored: SpadesScoredHand) {
        guard scored == unshownHandResult else { return }
        keepUnshown(nil)
    }

    override func willSend() {
        guard let sessionID, let summary = moveSummary(for: turnDecisions) else {
            sentMoveSummary = nil
            return
        }
        sentMoveSummary = (sessionID, turnNumber + 1, summary)
    }

    /// The whole group's notification for every move, so it says what the move was rather than "Your turn".
    override var lastMoveSummary: String? {
        guard let sent = sentMoveSummary, sent.sessionID == sessionID, sent.turnNumber == turnNumber else { return nil }
        return sent.text
    }

    // A bid picked but not confirmed survives closing the extension.
    override func stashExtra() -> Data? {
        pendingBid.flatMap { try? JSONEncoder().encode($0) }
    }

    override func restoreStashExtra(_ data: Data?) {
        guard let data, let bid = try? JSONDecoder().decode(SpadesBid.self, from: data),
              mySeat != nil, table.canBid(viewerSeat), Self.bidOptions.contains(bid) else { return }
        pendingBid = bid
    }

    enum TurnPhase {
        case animationPhase // Steps are still animating
        case biddingPhase   // Waiting for the user to bid
        case playPhase      // Waiting for the user to play a card to the trick
        case idlePhase      // Someone else's decision, or watching / joining / waiting for players
        case gameEndPhase   // The game is over and every step has been shown
    }

    var phase: TurnPhase {
        switch moment {
        case .idle: return .idlePhase
        case .animating: return .animationPhase
        case .over: return .gameEndPhase
        case .deciding: return displayTable.phase == .bidding ? .biddingPhase : .playPhase
        }
    }

    // MARK: - Display state (views read only these)

    var myTeam: Int { viewerSeat % 2 }
    var partnerSeat: Int { (viewerSeat + 2) % 4 }
    var leftOpponentSeat: Int { (viewerSeat + 1) % 4 }
    var rightOpponentSeat: Int { (viewerSeat + 3) % 4 }

    /// Everything a seat can bid: Nil, then 1 to 13.
    static let bidOptions: [SpadesBid] = [.nilBid] + (1...13).map { SpadesBid.tricks($0) }

    /// Always shown sorted: suit, then rank high to low with Ace high (Spades has no reason to keep the dealt order).
    var displayedPlayerHand: [Card] {
        guard let seat = mySeat, displayTable.hands.indices.contains(seat) else { return [] }
        func strength(_ card: Card) -> Int { card.rank == .ace ? 13 : card.rank.rawValue }
        return displayTable.hands[seat].sorted { ($0.suit.rawValue, strength($1)) < ($1.suit.rawValue, strength($0)) }
    }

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

    func selectPendingBid(_ bid: SpadesBid) {
        guard phase == .biddingPhase, Self.bidOptions.contains(bid) else {
            HapticManager.instance.playErrorFeedback()
            return
        }
        pendingBid = bid
        HapticManager.instance.playCardReorder()
    }

    func confirmBid() {
        guard let bid = pendingBid, phase == .biddingPhase else {
            HapticManager.instance.playErrorFeedback()
            return
        }
        pendingBid = nil
        perform(.bid(bid))
    }

    func play(_ card: Card) {
        guard phase == .playPhase, playableCardIDs.contains(card.id) else {
            HapticManager.instance.playErrorFeedback()
            return
        }
        perform(.play(card))
    }
}

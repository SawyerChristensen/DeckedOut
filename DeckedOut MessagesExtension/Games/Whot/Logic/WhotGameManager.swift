//
//  WhotGameManager.swift
//  DeckedOut
//

import Foundation
import UIKit

/// Something that just happened at the table which the cards alone don't say. The game view shows it for a moment.
enum WhotNotice: Equatable {
    case skipped(seats: [Int])   // an 8 passed over these seats
    case holdOn                  // the viewer's own 1: they play again
    case lastCard(seat: Int)     // a seat is down to one card
    case marketRefilled          // the played cards were turned over into a new market
    case marketRanOut            // the market couldn't give a card that was owed: the hands are counted
}

// MARK: The Game Engine
/// Whot on top of `TableSession`, which loads and sends the payloads, runs the lobby and owns the animation queue.
/// This class adds what only Whot knows: what its views display and what the player can tap.
/// The rules live entirely in `WhotTable`; this class never decides legality itself.
final class WhotManager: TableSession<WhotTable> {
    static let shared = WhotManager()

    @Published var selectedCard: WhotCard? = nil          // the raised card, not played until confirmed. Local only
    @Published var pendingCalledSuit: WhotSuit? = nil     // the shape picked for a raised Whot. Local only
    /// The latest thing worth saying over the table. The view shows it for a moment, then calls `clearNotice()`.
    @Published private(set) var notice: WhotNotice? = nil
    @Published private(set) var noticeCount: Int = 0      // bumped with every notice, so the same one can be timed afresh

    private var moveSummary: String? = nil
    private var lastDrawCount: Int = 0 //cards the local player's latest decision drew, for the summary of a turn that ends in a draw

    /// The steps the player's own taps have queued during this visit. A card they have just played lands without
    /// being told. The same step coming back from a payload (the extension closed before it was shown, as it does
    /// on every send with VoiceOver on) is told like anyone else's.
    private var liveStepIDs: Set<Int> = []
    private var isCommittingLiveStep = false

    private init() {
        super.init(placeholder: WhotTable.newGame(playerCount: 2, seed: 0))
    }

    // MARK: - What the session asks of the game

    override var gameType: GameType { .whot }

    /// Two to five seats: one for everyone in the conversation, and in a bigger one the first five to join play.
    override func seatCount(forChatOf people: Int) -> Int? { min(max(people, 2), 5) }
    override func newTable(seatCount: Int, seed: UInt64) -> WhotTable { .newGame(playerCount: seatCount, seed: seed) }
    override func seatWon(_ seat: Int, in table: WhotTable) -> Bool { table.winningSeat == seat }

    override func recordWin(sessionID: UUID) {
        WinTracker.shared.recordWinOnce(for: "Whot", sessionID: sessionID)
        GameCenterManager.shared.reportWin(firstWin: .firstWinWhot)
    }

    override func didRevealGameEnd(didWin: Bool) {
        SoundManager.instance.playGameEnd(didWin: didWin)
    }

    override func didCommit(_ step: WhotStep) {
        switch step.event {
        case .played:
            SoundManager.instance.playCardSlap()
            HapticManager.instance.playCardSlap()
        case .skipped(let seats):
            if let mySeat, seats.contains(mySeat) { HapticManager.instance.playCardReorder() } //being passed over is felt, not only seen
        case .dealt, .drew, .generalMarketDrawn, .marketReshuffled:
            SoundManager.instance.playCardDeal()
        case .marketRanOut, .gameOver:
            break //the base reveals the end of the game, with its own sound
        }
        if let notice = notice(for: step) {
            self.notice = notice
            noticeCount += 1
        }
        announcements(for: step, isLive: isCommittingLiveStep).forEach(Self.postAnnouncement)
    }

    /// Notes whether the step is one the player's own tap queued during this visit, for what `didCommit` says about it.
    override func commitStep(id: Int) {
        isCommittingLiveStep = pendingSteps.first?.id == id && liveStepIDs.remove(id) != nil
        super.commitStep(id: id)
        isCommittingLiveStep = false
    }

    override func didLoad(keepingInput: Bool) {
        if !keepingInput {
            notice = nil
            liveStepIDs = [] //a bubble being opened starts the queue over: nothing in it is the player's doing on this visit
        }
        // A raised card survives a message arriving for the game on screen, as long as it can still be played.
        if keepingInput, let card = selectedCard, let seat = mySeat, table.actor == seat, table.isLegal(card, by: seat) { return }
        selectedCard = nil
        pendingCalledSuit = nil
    }

    override func didPerform(_ decision: WhotDecision, steps: [WhotStep]) {
        liveStepIDs.formUnion(pendingSteps.suffix(steps.count).map(\.id)) //the steps this decision has just queued
        lastDrawCount = steps.reduce(0) { total, step in
            if case .drew(let seat, let count) = step.event, seat == mySeat { return total + count }
            return total
        }
    }

    override func willSend() {
        moveSummary = moveSummary(for: turnDecisions, drew: lastDrawCount, after: table)
    }

    /// "Played Circle 7": what every notification of a move says, so a group isn't told "Your turn" for every card.
    override var lastMoveSummary: String? { moveSummary }

    // A card raised but not played (and the shape picked for a Whot) survives closing the extension.
    private struct RaisedCard: Codable {
        let card: WhotCard
        let calledSuit: WhotSuit?
    }

    override func stashExtra() -> Data? {
        guard let card = selectedCard else { return nil }
        return try? JSONEncoder().encode(RaisedCard(card: card, calledSuit: pendingCalledSuit))
    }

    override func restoreStashExtra(_ data: Data?) {
        guard let data, let raised = try? JSONDecoder().decode(RaisedCard.self, from: data),
              let seat = mySeat, table.actor == seat, table.isLegal(raised.card, by: seat) else { return }
        selectedCard = raised.card
        pendingCalledSuit = raised.card.isWhot ? raised.calledSuit : nil
    }

    #if DEBUG
    /// What the table harness compares before a close and after the reopen. Read from what the table shows (the
    /// raised card, the shape named for it) and not from `stashExtra()`, which the base compares by default: a stash
    /// that left one of them out would otherwise be the same on both sides.
    override var simPendingInput: Data? {
        guard let card = selectedCard else { return nil }
        return try? JSONEncoder().encode(["raised": card.id, "shape": pendingCalledSuit?.rawValue ?? -1])
    }
    #endif

    /// Skip jumps over the animations, not over what they would have told the player: being passed over by an 8, a
    /// last card, the market turned over. The latest of those still true is said once the table has settled, and
    /// VoiceOver hears where the skip landed: the player's turn, or who won and how the hands counted.
    override func skipPendingSteps() {
        let skipped = pendingSteps.map(\.step)
        guard !skipped.isEmpty else { return }
        liveStepIDs = []
        super.skipPendingSteps()
        notice = notice(afterSkipping: skipped)
        if notice != nil { noticeCount += 1 }
        announcementsAfterSkip.forEach(Self.postAnnouncement)
    }

    enum TurnPhase {
        case animationPhase // Steps are still animating
        case playPhase      // The viewer's turn to play or draw
        case idlePhase      // Someone else's decision, or watching / joining / waiting for players
        case gameEndPhase   // The game is over and every step has been shown
    }

    var phase: TurnPhase {
        switch moment {
        case .idle: return .idlePhase
        case .animating: return .animationPhase
        case .deciding: return .playPhase
        case .over: return .gameEndPhase
        }
    }

    // MARK: - Display state (views read only these)

    var playerCount: Int { displayTable.playerCount }

    /// The other seats in table order, clockwise from the viewer (1-4 of them).
    var opponentSeats: [Int] { (1..<max(playerCount, 1)).map { (viewerSeat + $0) % playerCount } }

    /// Always shown sorted: suit (a Whot card sorts last), then number. Fixed sort, no manual reordering.
    var displayedHand: [WhotCard] {
        guard let seat = mySeat, displayTable.hands.indices.contains(seat) else { return [] }
        return Self.sorted(displayTable.hands[seat])
    }

    static func sorted(_ hand: [WhotCard]) -> [WhotCard] {
        hand.sorted { ($0.suit?.rawValue ?? Int.max, $0.number, $0.id) < ($1.suit?.rawValue ?? Int.max, $1.number, $1.id) }
    }

    /// Cards in the viewer's hand the pile allows right now. Empty outside the viewer's play turn.
    var legalCardIDs: Set<Int> {
        guard phase == .playPhase else { return [] }
        return Set(displayTable.legalPlays(forSeat: viewerSeat).map(\.id))
    }

    var mustDrawForViewer: Bool { phase == .playPhase && displayTable.mustDraw(forSeat: viewerSeat) }

    /// What the viewer owes for a Pick Two or Pick Three aimed at them; nil when nothing is.
    var penaltyOnViewer: WhotPenalty? { phase == .playPhase ? displayTable.pendingPenalty : nil }

    /// A raised Whot needs a shape named before it can be played, unless it is the player's last card: nothing is
    /// played on that one.
    var raisedCardNeedsShape: Bool {
        guard let card = selectedCard, card.isWhot else { return false }
        return displayedHand.count > 1
    }

    /// The card the player has just played, until it has landed. The hand keeps it raised, so that its flight takes
    /// off from where it stood when Play was tapped. (Not for a turn that is played back: nothing was raised then.)
    var cardLeavingHand: WhotCard? {
        guard let first = pendingSteps.first, liveStepIDs.contains(first.id), case .played(let seat, let card, _) = first.step.event, seat == mySeat else { return nil }
        return card
    }

    var canConfirmPlay: Bool {
        phase == .playPhase && selectedCard != nil && (!raisedCardNeedsShape || pendingCalledSuit != nil)
    }

    /// What the viewer is about to do would leave the market owing a card it can't give, which ends the game on the
    /// count: the draw they have to make, or the raised 14 with too few cards left for everyone else. Found by
    /// trying the move on a copy of the table, so it can't disagree with the rules.
    var nextTapEndsGameOnCount: Bool {
        guard phase == .playPhase else { return false }
        let decision: WhotDecision
        if let card = selectedCard {
            guard card.number == 14 else { return false }
            decision = .play(card: card, calledSuit: nil)
        } else if mustDrawForViewer {
            decision = .draw
        } else {
            return false
        }
        var trial = displayTable
        guard (try? trial.apply(decision, by: viewerSeat)) != nil else { return false }
        return trial.endedOnCount
    }

    // MARK: - Player actions

    /// A tap on a hand card: raises a legal one, and lowers the raised one again. Raising a Whot doesn't confirm the
    /// play: the shape picker opens, and `confirmPlay()` waits for `chooseCalledSuit(_:)`.
    func selectCard(_ card: WhotCard) {
        guard phase == .playPhase, legalCardIDs.contains(card.id) else {
            HapticManager.instance.playErrorFeedback()
            return
        }
        if selectedCard?.id == card.id {
            cancelSelection()
        } else {
            selectedCard = card
            pendingCalledSuit = nil
        }
        HapticManager.instance.playCardReorder()
    }

    /// Picks the suit a raised Whot card calls. Only meaningful while a Whot is selected.
    func chooseCalledSuit(_ suit: WhotSuit) {
        guard phase == .playPhase, selectedCard?.isWhot == true else { return }
        pendingCalledSuit = suit
        HapticManager.instance.playCardReorder()
    }

    /// Plays the raised card. A raised Whot needs `pendingCalledSuit` set first, unless it is the last card.
    func confirmPlay() {
        guard canConfirmPlay, let card = selectedCard else {
            HapticManager.instance.playErrorFeedback()
            return
        }
        let calledSuit = raisedCardNeedsShape ? pendingCalledSuit : nil
        selectedCard = nil
        pendingCalledSuit = nil
        perform(.play(card: card, calledSuit: calledSuit))
    }

    func drawCard() {
        guard mustDrawForViewer else {
            HapticManager.instance.playErrorFeedback()
            return
        }
        selectedCard = nil
        pendingCalledSuit = nil
        perform(.draw)
    }

    func cancelSelection() {
        selectedCard = nil
        pendingCalledSuit = nil
    }

    // MARK: - Notices

    /// The notice has been up long enough.
    func clearNotice() {
        notice = nil
    }
}

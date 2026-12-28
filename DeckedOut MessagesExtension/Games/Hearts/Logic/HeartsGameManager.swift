//
//  HeartsGameManager.swift
//  DeckedOut
//

import Foundation
import UIKit

// MARK: The Game Engine
/// Hearts on top of `TableSession`, which loads and sends the payloads, runs the lobby and owns the animation queue.
/// This class adds what only Hearts knows: what its views display and what the player can tap.
/// The rules live entirely in `HeartsTable`; nothing here scores anything itself.
final class HeartsManager: TableSession<HeartsTable> {
    static let shared = HeartsManager()

    @Published var pendingPass: [Card] = [] //the 0-3 cards picked on the pass bar, not sent until confirmed
    /// Why the card the player last tapped wasn't played. The view shows it for a moment and clears it.
    @Published private(set) var refusedPlay: HeartsPlayRefusal? = nil
    @Published private(set) var refusedPlayCount: Int = 0 //bumped on every refused card, so the same hint can be timed afresh
    @Published private(set) var refusedPassCount: Int = 0 //bumped when a fourth card is tapped for the pass: the counter shakes
    /// A scored hand whose results this device still owes its player: the step that scored it has landed, or was
    /// skipped past, and its panel has not yet been up with nothing over it. Kept on file as well, so closing the
    /// extension doesn't lose it. The view calls `handResultWasShown(_:)` once the panel has been up.
    @Published private(set) var unshownHandResult: HeartsHandResult? = nil

    /// The kept results that nothing else is about to show: the view puts their panel up before anything newer,
    /// once no notice is in the way. While the step that scored the hand is itself waiting in the queue, that step
    /// puts the panel up, in its place after the last trick. That only settles who shows the panel. Whether it is
    /// owed is the record's business alone: a turn is played back from the first step that had not been seen, so
    /// a player who closed with the panel up finds its step behind them and the results still on file.
    var owedHandResult: HeartsHandResult? {
        guard let result = unshownHandResult else { return nil }
        let isQueued = pendingSteps.contains { pending in
            if case .handScored(let queued) = pending.step.event { return queued == result }
            return false
        }
        return isQueued ? nil : result
    }

    /// The steps the player's own taps queued during this visit, by id. The player knows which card they just
    /// played, so it lands without being told. The same step coming back from a payload (the extension closed
    /// before it was shown) is told like anyone else's.
    private var liveStepIDs: Set<Int> = []
    private var isCommittingLiveStep = false

    private var moveSummary: String? = nil

    private init() {
        super.init(placeholder: HeartsTable.newGame(seed: 0))
    }

    // MARK: - What the session asks of the game

    override var gameType: GameType { .hearts }

    /// Exactly four seats, so it takes a conversation of at least four people.
    override func seatCount(forChatOf people: Int) -> Int? { people >= 4 ? 4 : nil }
    override func newTable(seatCount: Int, seed: UInt64) -> HeartsTable { .newGame(seed: seed) }
    override func seatWon(_ seat: Int, in table: HeartsTable) -> Bool { table.winningSeat == seat }

    override func recordWin(sessionID: UUID) {
        WinTracker.shared.recordWinOnce(for: "Hearts", sessionID: sessionID)
        GameCenterManager.shared.reportWin(firstWin: .firstWinHearts)
    }

    override func didRevealGameEnd(didWin: Bool) {
        SoundManager.instance.playGameEnd(didWin: didWin)
    }

    override func didCommit(_ step: HeartsStep) {
        switch step.event {
        case .passed, .exchanged:
            HapticManager.instance.playCardReorder() //cards changing hands: a tick
        case .played:
            SoundManager.instance.playCardSlap()
            HapticManager.instance.playCardSlap()
        case .trickWon(_, _, let points):
            // The Queen of Spades changing hands is the hand's big moment: a thump for her trick, a tick for any other.
            if points >= 13 { HapticManager.instance.playCardSlap() } else { HapticManager.instance.playCardReorder() }
        case .handScored(let result):
            // Its panel is going up now, and from here the results are owed, on file, until the view says the panel
            // has been up with nothing over it. Whoever closes on the panel finds its step behind them on the next
            // open (their own turn played back and a catch-up both go on from the first step not yet seen), and a
            // "Your move wasn't sent." notice can be over the table already, or come up while the panel is: nobody
            // reads a panel under that. The game's last hand is no different: the end screen waits for its panel.
            saveHandResult(result, forHand: step.after.handNumber + 1)
            unshownHandResult = result
            if result.moonShooter != nil { HapticManager.instance.playCardSlap() }
        case .newDeal:
            SoundManager.instance.playCardDeal()
        case .gameWon:
            break //the base reveals the end of the game, with its own sound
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
        // A pass being picked survives a message arriving for the game on screen, as far as its cards are still the player's to pass.
        if keepingInput, let seat = mySeat, table.phase == .passing, table.actor == seat {
            pendingPass = pendingPass.filter { table.hands[seat].contains($0) }
        } else {
            pendingPass = []
        }
        refusedPlay = nil
        if !keepingInput { liveStepIDs = [] } //a bubble being opened starts the queue over: nothing in it is the player's doing on this visit

        // Results kept from a hand whose panel was cut short or skipped past are still worth showing while the hand after
        // it is being played, or once the game it ended is over. A message arriving for the game on screen changes nothing
        // about them: they are either set already (a skip, or their step has landed) or still on their way through the queue.
        let record = sessionID.flatMap(handResultRecord)
        let next = Self.handAfterLastScored(in: table)
        if let record, record.handNumber == next {
            if !keepingInput { unshownHandResult = record.result }
        } else if let record, record.handNumber > next {
            // Ahead of what was loaded: the turn that ended the hand isn't in this message. Either nothing has been
            // sent yet (the player is first to act in the next hand as well) and the turn is in the mid-turn stash, which
            // `restoreStashExtra` takes up from there, or this is an older bubble, and the results wait for the right one.
            unshownHandResult = nil
        } else {
            forgetHandResult()
        }
    }

    override func didPerform(_ decision: HeartsDecision, steps: [HeartsStep]) {
        refusedPlay = nil
        liveStepIDs.formUnion(pendingSteps.suffix(steps.count).map(\.id)) //the steps this decision has just queued
    }

    override func willSend() {
        moveSummary = moveSummary(for: turnDecisions)
    }

    /// "Played Queen of Spades": what every notification of a move says, so a group isn't told "Your turn" hundreds of times.
    override var lastMoveSummary: String? { moveSummary }

    // A pass picked but not confirmed survives closing the extension.
    override func stashExtra() -> Data? {
        pendingPass.isEmpty ? nil : try? JSONEncoder().encode(pendingPass)
    }

    override func restoreStashExtra(_ data: Data?) {
        // The stashed turn is back on the table. If it ended a hand, that hand's results are owed again unless the
        // panel had its time before the extension closed (`didLoad` could not tell yet: the table was a hand behind).
        if let record = sessionID.flatMap(handResultRecord), record.handNumber == Self.handAfterLastScored(in: table) {
            unshownHandResult = record.result
        }
        guard let data, let picked = try? JSONDecoder().decode([Card].self, from: data),
              let seat = mySeat, table.phase == .passing, table.actor == seat else { return }
        var seen = Set<Int>()
        pendingPass = Array(picked.filter { table.hands[seat].contains($0) && seen.insert($0.id).inserted }.prefix(3))
    }

    /// Skip jumps over a results panel like everything else, but what a hand cost isn't an animation: it is kept
    /// and shown once the table has settled. A skip to the end of the game goes to its end screen, which has the totals.
    override func skipPendingSteps() {
        if let final = pendingSteps.last?.step.after {
            if final.isOver {
                forgetHandResult()
            } else if let result = Self.lastHandResult(in: pendingSteps.map(\.step)) {
                saveHandResult(result, forHand: final.handNumber)
                unshownHandResult = result
            }
        }
        liveStepIDs = []
        super.skipPendingSteps()
        turnAnnouncements.forEach(Self.postAnnouncement)
    }

    enum TurnPhase {
        case animationPhase // Steps are still animating
        case passingPhase   // Waiting for the user to pick the 3 cards to pass
        case playPhase      // Waiting for the user to play a card to the trick
        case idlePhase      // Someone else's decision, or watching / joining / waiting for players
        case gameEndPhase   // The game is over and every step has been shown
    }

    var phase: TurnPhase {
        switch moment {
        case .idle: return .idlePhase
        case .animating: return .animationPhase
        case .over: return .gameEndPhase
        case .deciding: return displayTable.phase == .passing ? .passingPhase : .playPhase
        }
    }

    // MARK: - Display state (views read only these)

    var leftOpponentSeat: Int { (viewerSeat + 1) % 4 }
    var acrossOpponentSeat: Int { (viewerSeat + 2) % 4 }
    var rightOpponentSeat: Int { (viewerSeat + 3) % 4 }

    var passDirection: HeartsPassDirection { displayTable.passDirection }
    /// The seat the viewer's 3 passed cards go to; nil on a hold hand.
    var passTargetSeat: Int? { displayTable.passTarget(fromSeat: viewerSeat) }

    /// The four running totals, indexed by seat.
    var scores: [Int] { displayTable.scores }
    var myScore: Int { displayTable.scores.indices.contains(viewerSeat) ? displayTable.scores[viewerSeat] : 0 }

    /// The seats from the lowest total up, which is first place down. Seats level on points keep their order round the table from the viewer.
    var standings: [Int] {
        (0..<4).map { (viewerSeat + $0) % 4 }.enumerated()
            .sorted { (displayTable.scores[$0.element], $0.offset) < (displayTable.scores[$1.element], $1.offset) }
            .map(\.element)
    }

    /// Always shown sorted: suit, then rank high to low with Ace high (Hearts has no reason to keep the dealt order).
    var displayedPlayerHand: [Card] {
        guard let seat = mySeat, displayTable.hands.indices.contains(seat) else { return [] }
        return Self.sorted(displayTable.hands[seat])
    }

    static func sorted(_ hand: [Card]) -> [Card] {
        func strength(_ card: Card) -> Int { card.rank == .ace ? 14 : card.rank.rawValue + 1 }
        return hand.sorted { ($0.suit.rawValue, strength($1)) < ($1.suit.rawValue, strength($0)) }
    }

    /// Cards the viewer got in this hand's exchange, so the hand can mark them "new" until the first trick is done.
    var receivedCardIDs: Set<Int> {
        guard let seat = mySeat, displayTable.trickNumber == 0, displayTable.receivedCards.indices.contains(seat) else { return [] }
        return Set(displayTable.receivedCards[seat].map(\.id))
    }

    var playableCardIDs: Set<Int> {
        guard phase == .playPhase else { return [] }
        return Set(displayTable.legalPlays(forSeat: viewerSeat).map(\.id))
    }

    /// How many cards at the end of a seat's face-down fan are spoken for: the 3 it has passed, which stay in its
    /// hand until the exchange. (The viewer's own stay raised in the hand instead.)
    func passedCardCount(forSeat seat: Int) -> Int {
        guard displayTable.phase == .passing, displayTable.passes.indices.contains(seat), let passed = displayTable.passes[seat] else { return 0 }
        return passed.count
    }

    // MARK: - GameEngine (authoritative, for MessagesViewController's send-time captions only)

    override var playerHand: [Card] {
        guard let seat = mySeat, table.hands.indices.contains(seat) else { return [] }
        return table.hands[seat]
    }

    // MARK: - Player actions

    /// Adds the card to the pending pass (up to 3) or takes it back out.
    func togglePassCard(_ card: Card) {
        guard phase == .passingPhase, displayedPlayerHand.contains(card) else {
            HapticManager.instance.playErrorFeedback()
            return
        }
        if let index = pendingPass.firstIndex(where: { $0.id == card.id }) {
            pendingPass.remove(at: index)
        } else if pendingPass.count < 3 {
            pendingPass.append(card)
        } else {
            HapticManager.instance.playErrorFeedback()
            refusedPassCount += 1
            return
        }
        HapticManager.instance.playCardReorder()
    }

    func confirmPass() {
        guard pendingPass.count == 3, phase == .passingPhase else {
            HapticManager.instance.playErrorFeedback()
            return
        }
        let cards = pendingPass
        pendingPass = []
        if !perform(.pass(cards)) { pendingPass = cards }
    }

    func play(_ card: Card) {
        guard phase == .playPhase else {
            HapticManager.instance.playErrorFeedback()
            return
        }
        guard playableCardIDs.contains(card.id) else {
            HapticManager.instance.playErrorFeedback()
            if let refusal = displayTable.refusal(of: card, forSeat: viewerSeat) {
                refusedPlay = refusal
                refusedPlayCount += 1
                Self.postAnnouncement(Self.hint(for: refusal))
            }
            return
        }
        perform(.play(card))
    }

    /// The hint for a refused card has been up long enough.
    func clearRefusedPlay() {
        refusedPlay = nil
    }

    // MARK: - A hand's results, until they've been seen

    private struct HandResultRecord: Codable {
        let handNumber: Int // the hand that follows the scored one, also where the game ended instead of dealing it
        let result: HeartsHandResult
    }

    /// The `handNumber` of a record that is about the last hand scored in `table`.
    private static func handAfterLastScored(in table: HeartsTable) -> Int { table.isOver ? table.handNumber + 1 : table.handNumber }

    private func handResultKey(_ sessionID: UUID) -> String { "hearts_handResult_\(sessionID.uuidString)" }

    private func handResultRecord(_ sessionID: UUID) -> HandResultRecord? {
        SessionRecords.data(forKey: handResultKey(sessionID)).flatMap { try? JSONDecoder().decode(HandResultRecord.self, from: $0) }
    }

    private func saveHandResult(_ result: HeartsHandResult, forHand handNumber: Int) {
        guard let sessionID, let data = try? JSONEncoder().encode(HandResultRecord(handNumber: handNumber, result: result)) else { return }
        SessionRecords.set(data, forKey: handResultKey(sessionID))
    }

    private func forgetHandResult() {
        unshownHandResult = nil
        if let sessionID { SessionRecords.remove(handResultKey(sessionID)) }
    }

    /// The view has had the panel for `result` up with nothing over it, or the player skipped on while it was up.
    /// If those are the results being kept, nothing is owed any more.
    func handResultWasShown(_ result: HeartsHandResult) {
        guard unshownHandResult == result else { return }
        forgetHandResult()
    }

    private static func lastHandResult(in steps: [HeartsStep]) -> HeartsHandResult? {
        for step in steps.reversed() {
            if case .handScored(let result) = step.event { return result }
        }
        return nil
    }
}

//
//  YanivGameManager.swift
//  DeckedOut
//

import Foundation
import UIKit

// MARK: The Game Engine
/// Yaniv on top of `TableSession`, which loads and sends the payloads, runs the lobby and owns the animation queue.
/// This class adds what only Yaniv knows: what its views display and what the player can tap.
/// The rules live entirely in `YanivTable`; this class never decides legality itself.
final class YanivManager: TableSession<YanivTable> {
    static let shared = YanivManager()

    @Published var selectedCardIDs: [Int] = [] //the combo being built for this turn's discard, in tap order. Local only
    @Published private(set) var pendingSource: YanivDrawSource? = nil //where the card will be drawn from, picked on the table once the raised cards make a combo. Local only
    /// The last round scored on screen, from the moment its step lands (or is skipped past) until its results panel
    /// has had its time: this device still owes them to whoever is watching, player or not and whoever called. Kept
    /// on file as well, because a step that has landed is never queued again: an extension closed under the panel
    /// has nothing else left to bring it back. The view calls `roundResultWasShown(_:)` once the panel has been up.
    @Published private(set) var unshownRound: ScoredRound? = nil

    private var moveSummary: String? = nil
    /// What each Yaniv call of the turn in progress came to, for the summary that goes out with it.
    private var turnCalls: [YanivRoundResult] = []

    private init() {
        super.init(placeholder: YanivTable.newGame(playerCount: 2, seed: 0))
    }

    // MARK: - What the session asks of the game

    override var gameType: GameType { .yaniv }

    /// Two to five seats: one for everyone in the conversation, and in a bigger one the first five to join play.
    override func seatCount(forChatOf people: Int) -> Int? { min(max(people, 2), 5) }
    override func newTable(seatCount: Int, seed: UInt64) -> YanivTable { .newGame(playerCount: seatCount, seed: seed) }
    override func seatWon(_ seat: Int, in table: YanivTable) -> Bool { table.winningSeat == seat }

    override func recordWin(sessionID: UUID) {
        WinTracker.shared.recordWinOnce(for: "Yaniv", sessionID: sessionID)
        GameCenterManager.shared.reportWin(firstWin: .firstWinYaniv)
    }

    override func didRevealGameEnd(didWin: Bool) {
        SoundManager.instance.playGameEnd(didWin: didWin)
    }

    override func didCommit(_ step: YanivStep) {
        switch step.event {
        case .discarded:
            SoundManager.instance.playCardSlap()
            HapticManager.instance.playCardSlap()
        case .roundBegan, .drew, .stockReshuffled:
            SoundManager.instance.playCardDeal()
        case .roundScored(let result):
            // Owed until the view says the panel has had its time: the extension can close before it or under it, and
            // a "Your move wasn't sent." notice can be over the table already.
            oweResults(of: ScoredRound(number: step.after.roundNumber, result: result))
            // The call is the round's big moment: the hands hit the table.
            SoundManager.instance.playCardSlap()
            HapticManager.instance.playCardSlap()
        case .gameOver:
            forgetResults() //every seat's score is on the last screen, which the base reveals with its own sound
        }
        announcements(for: step).forEach(Self.postAnnouncement)
    }

    override func didLoad(keepingInput: Bool) {
        turnCalls = []
        // A discard being picked survives a message arriving for the game on screen, as far as its cards are still the player's.
        if keepingInput, let seat = mySeat, table.actor == seat {
            keepInput(selected: selectedCardIDs, source: pendingSource, forSeat: seat)
        } else {
            selectedCardIDs = []
            pendingSource = nil
        }

        // Whether they are still worth showing is judged when they would go up (`roundResultToShow`): what this message
        // puts on screen first isn't settled yet. A message arriving for the game on screen changes nothing about them.
        if !keepingInput { unshownRound = sessionID.flatMap(savedRound) }
    }

    override func didPerform(_ decision: YanivDecision, steps: [YanivStep]) {
        if turnDecisions.count <= 1 { turnCalls = [] } //the first decision of a new turn
        if let round = Self.lastRoundScored(in: steps) { turnCalls.append(round.result) }
    }

    override func willSend() {
        moveSummary = moveSummary(for: turnDecisions, calls: turnCalls)
        turnCalls = []
    }

    /// "Discarded 7 of Hearts", "Called Yaniv with 3 and won the round": what every notification of a move says, so a
    /// group isn't told "Your turn" hundreds of times, and a call that travels with the next discard is still named.
    override var lastMoveSummary: String? { moveSummary }

    /// A game played without `lowestBustWins` can end with every seat over the limit and no winner, and the standard
    /// captions would name one.
    override var gameOverCaption: String? {
        table.isOver && table.winningSeat == nil ? Self.gameOverText : nil
    }

    // The cards raised for a discard, where the draw comes from, and what this turn's calls came to all survive
    // closing the extension.
    private struct StashedInput: Codable {
        let selected: [Int]
        let source: YanivDrawSource?
        let calls: [YanivRoundResult]
    }

    override func stashExtra() -> Data? {
        guard !selectedCardIDs.isEmpty || !turnCalls.isEmpty else { return nil }
        return try? JSONEncoder().encode(StashedInput(selected: selectedCardIDs, source: pendingSource, calls: turnCalls))
    }

    override func restoreStashExtra(_ data: Data?) {
        guard let data, let input = try? JSONDecoder().decode(StashedInput.self, from: data),
              let seat = mySeat, table.actor == seat else { return }
        if input.calls.count == turnDecisions.filter(\.isYanivCall).count { turnCalls = input.calls }
        keepInput(selected: input.selected, source: input.source, forSeat: seat)
    }

    /// Raises what is still in the seat's hand, once each, and keeps the draw only if those cards still make a combo
    /// and the pile still offers it.
    private func keepInput(selected: [Int], source: YanivDrawSource?, forSeat seat: Int) {
        let hand = table.hands[seat]
        var seen = Set<Int>()
        let kept = selected.filter { id in hand.contains { $0.id == id } && seen.insert(id).inserted }
        selectedCardIDs = kept
        let cards = kept.compactMap { id in hand.first { $0.id == id } }
        let offered = source.map { $0 == .stock || Self.pickupCard(for: $0, in: table) != nil } ?? false
        pendingSource = offered && YanivTable.isValidCombo(cards) ? source : nil
    }

    /// Skip jumps over a results panel like everything else, but what a round cost isn't an animation: it is kept
    /// and shown once the table has settled.
    override func skipPendingSteps() {
        if pendingSteps.last?.step.after.isOver == true {
            forgetResults() //the end of the game shows every seat's score
        } else if let round = Self.lastRoundScored(in: pendingSteps.map(\.step)) {
            oweResults(of: round)
        }
        super.skipPendingSteps()
        turnAnnouncements.forEach(Self.postAnnouncement)
    }

    enum TurnPhase {
        case animationPhase // Steps are still animating
        case playPhase      // The viewer's turn to discard-and-draw or call Yaniv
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

    /// The other seats in table order, clockwise from the viewer (1-4 of them). Fixed layout: an eliminated
    /// seat's plate stays in this list, just dimmed (SPEC §0), rather than being removed.
    var opponentSeats: [Int] { (1..<max(playerCount, 1)).map { (viewerSeat + $0) % playerCount } }

    /// Seated, and out of a game that goes on without them: this player follows the rest of it and never acts again.
    var isEliminated: Bool {
        let table = displayTable
        guard let seat = mySeat, lobbyIsFull, !table.isOver, table.activeSeats.indices.contains(seat), !table.activeSeats[seat] else { return false }
        // The call that ends the game puts its losers over the limit one step before the game is over (the round's
        // results are shown in between). They have lost; they haven't been left to watch. Only a seat that was out
        // already, and so holds no cards, is still out while those results are up.
        let gameGoesOn = table.activeSeats.filter { $0 }.count >= 2
        return gameGoesOn || (table.hands.indices.contains(seat) && table.hands[seat].isEmpty)
    }

    /// Always shown sorted: suit then rank, jokers last. Fixed sort, no manual reordering.
    var displayedHand: [YanivCard] {
        guard let seat = mySeat, displayTable.hands.indices.contains(seat) else { return [] }
        return displayTable.hands[seat].sorted {
            let lhs = $0.card, rhs = $1.card
            return (lhs == nil ? 1 : 0, lhs?.suit.rawValue ?? 0, lhs?.rank.rawValue ?? 0) < (rhs == nil ? 1 : 0, rhs?.suit.rawValue ?? 0, rhs?.rank.rawValue ?? 0)
        }
    }

    /// The viewer's raised cards, in the order tapped.
    var selectedCards: [YanivCard] {
        guard let seat = mySeat, displayTable.hands.indices.contains(seat) else { return [] }
        let hand = displayTable.hands[seat]
        return selectedCardIDs.compactMap { id in hand.first { $0.id == id } }
    }

    /// What the raised cards amount to.
    enum SelectionState {
        case nothing        // no card is raised
        case combo          // a discard the rules allow as it stands
        case unfinishedRun  // not one yet, but more of the hand's cards would make it a run
        case noCombo        // nothing in the hand makes these a discard
    }

    var selectionState: SelectionState {
        let selected = selectedCards
        if selected.isEmpty { return .nothing }
        if YanivTable.isValidCombo(selected) { return .combo }
        return Self.canComplete(selected, from: displayedHand) ? .unfinishedRun : .noCombo
    }

    var isSelectionValidCombo: Bool { YanivTable.isValidCombo(selectedCards) }

    /// Whether some discard the hand allows holds every one of `cards` (a hand is five cards at most: 32 ways to add to them).
    static func canComplete(_ cards: [YanivCard], from hand: [YanivCard]) -> Bool {
        let wanted = Set(cards.map(\.id))
        let rest = hand.filter { !wanted.contains($0.id) }
        guard wanted.count == cards.count, hand.count - rest.count == cards.count, rest.count <= 5 else { return false }
        return (0..<(1 << rest.count)).contains { mask in
            YanivTable.isValidCombo(cards + rest.enumerated().filter { mask & (1 << $0.offset) != 0 }.map(\.element))
        }
    }

    /// The hand cards that can't join the raised ones in any discard. A card needed to finish a run stays lit while
    /// the run is still short.
    var dimmedCardIDs: Set<Int> {
        guard phase == .playPhase else { return [] }
        let selected = selectedCards, hand = displayedHand
        guard !selected.isEmpty else { return [] }
        return Set(hand.filter { card in !selectedCardIDs.contains(card.id) && !Self.canComplete(selected + [card], from: hand) }.map(\.id))
    }

    /// Where each raised card will lie, counted from 1, when that is the player's to decide: a set of three or more
    /// lies as it was picked, and only its first and last card can be taken by the next player. Empty otherwise (a
    /// run lies in rank order, and both cards of a pair are ends).
    var layOrder: [Int: Int] {
        let selected = selectedCards
        guard selected.count >= 3, YanivTable.isSet(selected) else { return [:] }
        return Dictionary(uniqueKeysWithValues: selected.enumerated().map { ($0.element.id, $0.offset + 1) })
    }

    /// The card a draw source stands for on `table`: the first or last card of the play on the pile. Nil for the
    /// stock, and for `.pickupLast` when the play is a single card (its one card is `.pickupFirst`).
    static func pickupCard(for source: YanivDrawSource, in table: YanivTable) -> YanivCard? {
        let play = table.lastPlay
        switch source {
        case .stock: return nil
        case .pickupFirst: return play.first
        case .pickupLast: return play.count > 1 ? play.last : nil
        }
    }

    /// The source that takes `card` from the pile; nil for a card in the middle of the play, which can't be taken.
    func pickupSource(for card: YanivCard) -> YanivDrawSource? {
        [YanivDrawSource.pickupFirst, .pickupLast].first { Self.pickupCard(for: $0, in: displayTable)?.id == card.id }
    }

    /// The card the chosen draw takes from the pile, if that is where it comes from.
    var pendingPickupCard: YanivCard? { pendingSource.flatMap { Self.pickupCard(for: $0, in: displayTable) } }

    /// The deck the play on the pile is drawn in: its player's. Nil, for the viewer's own deck, when the viewer laid
    /// it and for the card a round is dealt.
    var lastPlayBackName: String? {
        guard let seat = displayTable.lastPlaySeat, seat != mySeat else { return nil }
        return cardBack(forSeat: seat)
    }

    /// The table is where the draw is chosen, once the raised cards make a discard.
    var canChooseDrawSource: Bool { phase == .playPhase && isSelectionValidCombo }

    var myHandValue: Int {
        guard let seat = mySeat, displayTable.hands.indices.contains(seat) else { return 0 }
        return displayTable.handValue(forSeat: seat)
    }

    var canCallYanivForViewer: Bool {
        guard phase == .playPhase, let seat = mySeat else { return false }
        return displayTable.canCallYaniv(forSeat: seat)
    }

    /// The viewer's hand is low enough to call, whether or not it is their turn yet.
    var handAllowsCall: Bool {
        guard let seat = mySeat, lobbyIsFull, !displayTable.isOver, displayTable.activeSeats.indices.contains(seat), displayTable.activeSeats[seat] else { return false }
        return displayTable.canCallYaniv(forSeat: seat)
    }

    /// The player called Yaniv, won the round and so begins the next one: that is one turn, and nothing has been
    /// sent yet. Everyone else learns the round is over with this player's first discard.
    var callAwaitingDiscard: Bool {
        guard let seat = mySeat, table.actor == seat else { return false }
        return turnDecisions.contains(where: \.isYanivCall)
    }

    // MARK: - Player actions

    /// A tap on one of the viewer's hand cards: adds it to (or drops it from) the combo being built.
    func toggleSelection(_ card: YanivCard) {
        guard phase == .playPhase, displayedHand.contains(card) else {
            HapticManager.instance.playErrorFeedback()
            return
        }
        if let index = selectedCardIDs.firstIndex(of: card.id) {
            selectedCardIDs.remove(at: index)
        } else {
            selectedCardIDs.append(card.id)
        }
        if !isSelectionValidCombo { pendingSource = nil } //a draw picked for one discard doesn't stay armed for the next
        HapticManager.instance.playCardReorder()
    }

    /// A tap on the stock or on an end card of the pile: that is where this turn's card comes from. A second tap takes the choice back.
    func chooseDrawSource(_ source: YanivDrawSource) {
        guard canChooseDrawSource, source == .stock || Self.pickupCard(for: source, in: displayTable) != nil else {
            HapticManager.instance.playErrorFeedback()
            return
        }
        pendingSource = pendingSource == source ? nil : source
        HapticManager.instance.playCardReorder()
    }

    func confirmDiscard() {
        guard phase == .playPhase, isSelectionValidCombo, let source = pendingSource else {
            HapticManager.instance.playErrorFeedback()
            return
        }
        let discard = YanivTable.laidOrder(of: selectedCards) //as it will lie on the pile
        cancelSelection(haptic: false)
        perform(.discardAndDraw(discard: discard, source: source))
    }

    func callYaniv() {
        guard canCallYanivForViewer else {
            HapticManager.instance.playErrorFeedback()
            return
        }
        cancelSelection(haptic: false)
        perform(.callYaniv)
    }

    func cancelSelection(haptic: Bool = true) {
        guard !selectedCardIDs.isEmpty || pendingSource != nil else { return }
        selectedCardIDs = []
        pendingSource = nil
        if haptic { HapticManager.instance.playCardReorder() }
    }

    // MARK: - A round's results, until they've been seen

    struct ScoredRound: Codable, Equatable {
        let number: Int // as `YanivTable.roundNumber` had it while the round was played
        let result: YanivRoundResult

        /// What is on screen is the end of this round or the round after it. Scores only change when a round is
        /// scored, so results that don't add up to the ones on screen belong to a call that never reached the game.
        func led(to shown: YanivTable) -> Bool {
            (number...number + 1).contains(shown.roundNumber) && result.scoresAfter == shown.scores
        }
    }

    /// The kept results that nothing else is about to show: the view puts their panel up before anything newer.
    /// While the step that scored the round is itself waiting in the queue (the extension closed before it had
    /// landed), they go up once it does. Once the game is over on screen its last screen has every score.
    var roundResultToShow: YanivRoundResult? {
        guard let round = unshownRound, !displayTable.isOver, round.led(to: displayTable) else { return nil }
        let isQueued = pendingSteps.contains { pending in
            if case .roundScored(let result) = pending.step.event { return result == round.result }
            return false
        }
        return isQueued ? nil : round.result
    }

    /// The view has had the panel for `result` up for its time with nothing over it, or the player skipped on while
    /// it was up: nothing is owed any more.
    func roundResultWasShown(_ result: YanivRoundResult) {
        guard unshownRound?.result == result else { return }
        forgetResults()
    }

    private func oweResults(of round: ScoredRound) {
        unshownRound = round
        guard let sessionID, let data = try? JSONEncoder().encode(round) else { return }
        SessionRecords.set(data, forKey: resultsKey(sessionID))
    }

    private func forgetResults() {
        unshownRound = nil
        if let sessionID { SessionRecords.remove(resultsKey(sessionID)) }
    }

    private func resultsKey(_ sessionID: UUID) -> String { "yaniv_unshownRound_\(sessionID.uuidString)" }

    private func savedRound(_ sessionID: UUID) -> ScoredRound? {
        SessionRecords.data(forKey: resultsKey(sessionID)).flatMap { try? JSONDecoder().decode(ScoredRound.self, from: $0) }
    }

    private static func lastRoundScored(in steps: [YanivStep]) -> ScoredRound? {
        for step in steps.reversed() {
            if case .roundScored(let result) = step.event { return ScoredRound(number: step.after.roundNumber, result: result) }
        }
        return nil
    }
}

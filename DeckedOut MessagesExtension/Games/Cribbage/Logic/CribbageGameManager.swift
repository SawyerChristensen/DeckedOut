//
//  CribbageGameManager.swift
//  DeckedOut
//
//  Created by Sawyer Christensen on 9/11/26.
//

import Foundation
import UIKit

// MARK: The Game Engine
/// Cribbage on top of `TableSession`, which loads and sends the payloads, runs the lobby and owns the animation queue.
/// This class adds what only Cribbage knows: what its views display and what the player can tap.
/// The rules live entirely in `CribbageTable`; nothing here scores anything itself.
final class CribbageManager: TableSession<CribbageTable> {
    static let shared = CribbageManager()

    /// Cards picked for the crib but not yet confirmed, and the hand they were picked from: a pick never outlives its hand.
    private struct CribPick: Codable, Equatable {
        let handNumber: Int
        var cards: [Card]
    }

    /// What a turn holds that isn't a decision yet, kept with the mid-turn stash: what its message summary needs,
    /// the card raised to be played, and the cards picked for the crib.
    private struct TurnNotes: Codable {
        var showPoints: Int? = nil
        var raisedCard: Card? = nil
        var cribPick: CribPick? = nil
    }

    /// A hand or crib as it was counted in the show: all its panel needs, also once the next hand is on the table.
    struct CountedHand: Codable, Equatable {
        let handNumber: Int // the hand it was counted in
        let seat: Int       // whose cards; the dealer's for the crib
        let isCrib: Bool
        let dealer: Int
        let cards: [Card]
        let starter: Card

        var score: CribbageScore { CribbageScorer.scoreHand(cards, starter: starter, isCrib: isCrib) }

        init?(_ step: CribbageStep) {
            switch step.event {
            case .showHand(let seat, let cards, _): (self.seat, self.cards, isCrib) = (seat, cards, false)
            case .showCrib(let dealer, let cards, _): (seat, self.cards, isCrib) = (dealer, cards, true)
            default: return nil
            }
            handNumber = step.after.handNumber
            dealer = step.after.dealer
            starter = step.after.starter ?? step.after.cutCard
        }
    }

    @Published var sortMode: Int = UserDefaults.standard.integer(forKey: "cribbageSortMode") { // 0 = dealt order, 1 = suit then rank, 2 = rank then suit
        didSet { UserDefaults.standard.set(sortMode, forKey: "cribbageSortMode") }
    }
    @Published private var cribPick: CribPick? = nil
    @Published private var raisedCard: Card? = nil //the card lifted by a first tap during the play (SPEC A17)
    /// A counted hand whose points have landed and whose panel hasn't had its time yet. Kept on file as well: the
    /// step is behind the player from the moment it lands, so nothing else brings the panel back after a close.
    @Published private var unshownCount: CountedHand? = nil
    private var turnShowPoints: Int? = nil       //what the local seat's hand (and crib) scored in a show during this turn
    private var spokenAtSend: [CribbageStep] = [] //steps said to assistive tech as their turn was sent, before they had landed
    private var moveSummary: String? = nil       //the outgoing message's summary text (SPEC A21)

    private init() {
        super.init(placeholder: CribbageTable.newGame(playerCount: 2, seed: 0))
    }

    // MARK: - What the session asks of the game

    override var gameType: GameType { .cribbage }

    /// Two people play head to head, three play three-handed, and four play in partnerships. In a bigger chat the
    /// first four to sit play and everyone else watches.
    override func seatCount(forChatOf people: Int) -> Int? { min(max(people, 2), 4) }
    override func newTable(seatCount: Int, seed: UInt64) -> CribbageTable { .newGame(playerCount: seatCount, seed: seed) }
    override func seatWon(_ seat: Int, in table: CribbageTable) -> Bool { table.winningTeam == table.team(ofSeat: seat) }

    override func recordWin(sessionID: UUID) {
        WinTracker.shared.recordWinOnce(for: "Cribbage", sessionID: sessionID)
    }

    /// The result is sounded the first time a device shows it, not on every later look at the finished game.
    override func didRevealGameEnd(didWin: Bool) {
        guard let sessionID else { return }
        let key = "cribbage_resultHeard_\(sessionID.uuidString)"
        guard SessionRecords.data(forKey: key) == nil else { return }
        SessionRecords.set(Data([1]), forKey: key)
        SoundManager.instance.playGameEnd(didWin: didWin)
    }

    override func didCommit(_ step: CribbageStep) {
        switch step.event {
        case .played, .discarded:
            SoundManager.instance.playCardSlap()
            HapticManager.instance.playCardSlap()
        case .starterCut, .newDeal:
            SoundManager.instance.playCardDeal()
        default:
            break
        }
        if case .played(let seat, let card, _, _) = step.event, seat == mySeat, card == raisedCard {
            raisedCard = nil //it stayed up until it had left the hand
        }
        if let counted = CountedHand(step) {
            keepCount(counted) //its panel is going up now, and is owed until the view says it has been up
        }
        // Each step is said once, as it lands. One that was said when its turn was sent is not said again if the
        // extension stayed open long enough for it to land after all.
        if let index = spokenAtSend.firstIndex(of: step) {
            spokenAtSend.removeSubrange(...index)
        } else {
            Self.postAnnouncement(announcement(for: step.event))
        }
        turnPrompts.forEach(Self.postAnnouncement)
    }

    override func didLoad(keepingInput: Bool) {
        turnShowPoints = nil
        moveSummary = nil
        if !keepingInput { spokenAtSend = [] } //a bubble being opened shows its steps afresh, and says them
        // A message for the game on screen leaves a pick alone; a bubble being opened gets back the one made for its hand.
        cribPick = validPick(keepingInput ? cribPick : savedPick())
        // Likewise a raised card, as long as it can still be played. One from before the extension closed comes back with the stash.
        raisedCard = keepingInput ? raisedCard.flatMap(stillPlayable) : nil
        unshownCount = savedCount()
        //sortMode is a preference and deliberately survives (SPEC A14)
    }

    override func didPerform(_ decision: CribbageDecision, steps: [CribbageStep]) {
        if case .discard = decision, let sessionID {
            SessionRecords.remove(pickKey(sessionID)) //the pick itself stays raised until the discard step lands (SPEC A13)
        }
        for step in steps {
            switch step.event {
            case .showHand(let seat, _, let score) where seat == mySeat:
                turnShowPoints = (turnShowPoints ?? 0) + score.total
            case .showCrib(let dealer, _, let score) where dealer == mySeat:
                turnShowPoints = (turnShowPoints ?? 0) + score.total
            default:
                break
            }
        }
    }

    override func willSend() {
        moveSummary = summary(of: turnDecisions)
        // MessagesViewController collapses the extension for assistive-tech users right after sending, before the
        // steps still waiting have animated: say those now, on a line each so they are read apart (SPEC A12).
        // Everything earlier in the turn was said as it landed. The next open shows the ones that never landed, and
        // says each of them as it does.
        spokenAtSend = UIAccessibility.isVoiceOverRunning ? pendingSteps.map(\.step) : []
        Self.postAnnouncement(spokenAtSend.compactMap { announcement(for: $0.event) }.joined(separator: "\n"))
        turnShowPoints = nil
    }

    // Everything the player holds that isn't played yet: a show counted earlier in a turn that is still open, a card
    // raised to be played, and the cards picked for the crib.
    override func stashExtra() -> Data? {
        let notes = TurnNotes(showPoints: turnShowPoints, raisedCard: raisedCard.flatMap(stillPlayable), cribPick: validPick(cribPick))
        guard notes.showPoints != nil || notes.raisedCard != nil || notes.cribPick != nil else { return nil }
        return try? JSONEncoder().encode(notes)
    }

    override func restoreStashExtra(_ data: Data?) {
        // The turn's earlier decisions have just been played again, and they may have dealt the hand a pick was made
        // from (the seat that lays a hand's last card can be the first to discard): `didLoad` could not tell that
        // pick to be good on the table the message came with. It is read from the record kept at every tap, not
        // from the stash, which only lists it: the record is also what carries a pick made a turn early.
        cribPick = validPick(savedPick())
        guard let data, let notes = try? JSONDecoder().decode(TurnNotes.self, from: data) else { return }
        if !turnDecisions.isEmpty { turnShowPoints = notes.showPoints } //the show belongs to the decisions that were stashed with it
        raisedCard = notes.raisedCard.flatMap(stillPlayable)
    }

    /// Skip jumps over the announcements like everything else; what is left to say is how the game stands now.
    override func skipPendingSteps() {
        countWasShown() //skipping on from a panel is done with it, like those it jumps over
        guard !pendingSteps.isEmpty else { return }
        super.skipPendingSteps()
        spokenAtSend = []
        if raisedCardID == nil { raisedCard = nil } //its flight was among what was skipped
        if displayIsGameOver, let winner = displayTable.winningTeam {
            Self.postAnnouncement(winnerText(forTeam: winner))
        }
        turnPrompts.forEach(Self.postAnnouncement)
    }

    /// The game view has just come up. With nothing left to show, no step will land to say whose turn it is: say it now.
    func announceTurnOnOpening() {
        guard pendingSteps.isEmpty else { return } //the last step to land says it
        turnPrompts.forEach(Self.postAnnouncement)
    }

    override var lastMoveSummary: String? { moveSummary }

    private func summary(of decisions: [CribbageDecision]) -> String {
        if let points = turnShowPoints {
            return String(localized: "Scored \(points) in the show", comment: "Cribbage message summary after a hand is counted. %lld is the points the sender's hand (and crib, if they dealt) scored in the show")
        }
        if case .play(let card) = decisions.last {
            return String(localized: "Played \(card.rank.localizedName) of \(card.suit.localizedName)", comment: "Cribbage message summary after laying a card during the play. The first %@ is the rank, the second the suit, e.g. Played Queen of Hearts")
        }
        return String(localized: "Discarded to the crib", comment: "Cribbage message summary after throwing cards into the crib (the dealer's bonus hand)")
    }

    enum TurnPhase {
        case animationPhase // Steps are still animating
        case discardPhase   // Waiting for the user to pick cards for the crib
        case playPhase      // Waiting for the user to lay a card on the count
        case idlePhase      // Someone else's decision, or watching / joining / waiting for players
        case gameEndPhase   // The game is over and every step has been shown
    }

    var phase: TurnPhase {
        switch moment {
        case .idle: return .idlePhase
        case .animating: return .animationPhase
        case .over: return .gameEndPhase
        case .deciding: return displayTable.phase == .discarding ? .discardPhase : .playPhase
        }
    }

    // MARK: - Display state (views read only these)

    var playerCount: Int { displayTable.playerCount }
    var opponentSeats: [Int] { (1..<playerCount).map { (viewerSeat + $0) % playerCount } } // clockwise: left first
    var myTeam: Int { displayTable.team(ofSeat: viewerSeat) }
    /// The viewer and one other player, whose hand is drawn as large as the viewer's own.
    var facesOneOpponent: Bool { playerCount == 2 && mySeat != nil }

    /// Whether a seat's hand has its name under it. An opponent's needs none: it is plain whose it is, and which side
    /// they are on. A partner's says that this one is on the viewer's side. Someone watching has no side, so for them
    /// every seat has its number.
    func isNamed(_ seat: Int) -> Bool { mySeat == nil || (playerCount == 4 && seat != mySeat && team(ofSeat: seat) == myTeam) }
    var cardsToDiscard: Int { displayTable.cardsToDiscard }

    /// Names the deal on screen. A fan is told its hand's cards apart from the last hand's by this, not by the cards:
    /// a seat can be dealt a card it played in the hand before.
    var dealKey: Int { displayTable.handNumber }

    func team(ofSeat seat: Int) -> Int { displayTable.team(ofSeat: seat) }

    /// A team's index counted clockwise from the viewer's own team (0). Drives lane colours and peg glyphs.
    func relativeTeam(ofSeat seat: Int) -> Int {
        let teams = displayTable.teamCount
        return (team(ofSeat: seat) - myTeam + teams) % teams
    }

    var displayedPlayerHand: [Card] {
        guard let seat = mySeat, displayTable.hands.indices.contains(seat) else { return [] }
        return sortedForDisplay(displayTable.hands[seat])
    }

    func sortedForDisplay(_ cards: [Card]) -> [Card] {
        switch sortMode {
        case 1: return cards.sorted { ($0.suit.rawValue, $0.rank.rawValue) < ($1.suit.rawValue, $1.rank.rawValue) }
        case 2: return cards.sorted { ($0.rank.rawValue, $0.suit.rawValue) < ($1.rank.rawValue, $1.suit.rawValue) }
        default: return cards
        }
    }

    var playableCardIDs: Set<Int> {
        guard phase == .playPhase else { return [] }
        return Set(displayTable.legalPlays(forSeat: viewerSeat).map(\.id))
    }

    /// The cards raised for the crib. They stay raised after the discard is confirmed, until its step lands.
    var selectedForCrib: [Card] {
        guard let pick = cribPick, let seat = mySeat, displayTable.phase == .discarding, displayTable.handNumber == pick.handNumber,
              displayTable.keptHands.indices.contains(seat), displayTable.keptHands[seat].isEmpty else { return [] }
        return pick.cards
    }

    var canConfirmCribDiscard: Bool { phase == .discardPhase && selectedForCrib.count == cardsToDiscard }

    /// The card raised to be played, while it is still in the hand on screen: it stays up through its own flight to the pile.
    var raisedCardID: Int? {
        guard let card = raisedCard, let seat = mySeat, displayTable.phase == .pegging,
              displayTable.hands.indices.contains(seat), displayTable.hands[seat].contains(card) else { return nil }
        return card.id
    }

    /// The raised card can be laid on the count now: what lights the Play button and the pile.
    var canPlayRaisedCard: Bool { raisedCardID.map(playableCardIDs.contains) ?? false }

    /// Seated players may pick their crib cards before it's their turn, so the turn itself is a single confirm tap (SPEC A13).
    var canSelectCribCards: Bool {
        guard let seat = mySeat, lobbyIsFull, !isJoiningPhase, !requiresUpdate, !hasUndeliveredMove,
              displayTable.phase == .discarding, table.phase == .discarding,
              displayTable.handNumber == table.handNumber, table.keptHands.indices.contains(seat) else { return false }
        return table.keptHands[seat].isEmpty
    }

    // MARK: - GameEngine (authoritative, for MessagesViewController's send-time captions only)

    override var playerHand: [Card] {
        guard let seat = mySeat, table.hands.indices.contains(seat) else { return [] }
        return table.hands[seat]
    }

    // MARK: - Player actions

    func toggleCribSelection(_ card: Card) {
        guard canSelectCribCards, let seat = mySeat, table.hands[seat].contains(card) else {
            HapticManager.instance.playErrorFeedback()
            return
        }
        var cards = selectedForCrib
        if let index = cards.firstIndex(of: card) {
            cards.remove(at: index)
        } else {
            if cards.count >= cardsToDiscard { cards.removeFirst() } //a new pick replaces the oldest
            cards.append(card)
        }
        HapticManager.instance.playCardReorder()
        cribPick = cards.isEmpty ? nil : CribPick(handNumber: table.handNumber, cards: cards)
        savePick()
    }

    func confirmCribDiscard() {
        guard canConfirmCribDiscard else {
            HapticManager.instance.playErrorFeedback()
            return
        }
        perform(.discard(selectedForCrib))
    }

    /// A first tap lifts a card (SPEC A17). Tapping it again, the Play button and the pile all play it.
    func raise(_ card: Card) {
        guard phase == .playPhase, playableCardIDs.contains(card.id) else {
            HapticManager.instance.playErrorFeedback()
            return
        }
        HapticManager.instance.playCardReorder()
        raisedCard = card
    }

    func playRaisedCard() {
        guard canPlayRaisedCard, let card = raisedCard else { return }
        play(card)
    }

    func play(_ card: Card) {
        guard phase == .playPhase, playableCardIDs.contains(card.id) else {
            HapticManager.instance.playErrorFeedback()
            return
        }
        if raisedCard != card { raisedCard = nil } //assistive tech plays in one step, whatever else was raised; the card played stays up until it lands
        perform(.play(card))
    }

    func cycleSortMode() {
        sortMode = (sortMode + 1) % 3
        HapticManager.instance.playCardReorder()
    }

    // MARK: - A counted hand, until its panel has been up

    /// The counted hand the view puts up before anything newer: its step has just landed, or the extension closed while
    /// its panel was up. Nil on a table that is still playing that hand, or that has yet to count it (the step is in
    /// the queue): the step brings its panel along when it lands.
    var owedCount: CountedHand? {
        guard let counted = unshownCount, !pendingSteps.contains(where: { CountedHand($0.step) == counted }),
              displayTable.handNumber > counted.handNumber || displayTable.hands.allSatisfy(\.isEmpty) else { return nil }
        return counted
    }

    /// The panel had its time, or was tapped or skipped away.
    func countWasShown() {
        unshownCount = nil
        if let sessionID { SessionRecords.remove(countKey(sessionID)) }
    }

    private func countKey(_ sessionID: UUID) -> String { "cribbage_count_\(sessionID.uuidString)" }

    private func keepCount(_ counted: CountedHand) {
        unshownCount = counted
        guard let sessionID, let encoded = try? JSONEncoder().encode(counted) else { return }
        SessionRecords.set(encoded, forKey: countKey(sessionID))
    }

    /// The one on file, while its hand is the newest one counted. A seated player acts in every hand, and sees what
    /// is owed before they can; someone watching, or a second device, can be hands behind, and then it is old news.
    private func savedCount() -> CountedHand? {
        guard let sessionID, let data = SessionRecords.data(forKey: countKey(sessionID)) else { return nil }
        guard let counted = try? JSONDecoder().decode(CountedHand.self, from: data), table.handNumber <= counted.handNumber + 1 else {
            SessionRecords.remove(countKey(sessionID))
            return nil
        }
        return counted
    }

    // MARK: - The crib pick, kept across turns

    // A pick can be made while waiting for the turn, and the message that brings the turn carries a new turn number,
    // so it is kept under the session with its hand number rather than in the mid-turn stash (which is one turn's).
    private func pickKey(_ sessionID: UUID) -> String { "cribbage_cribPick_\(sessionID.uuidString)" }

    private func savePick() {
        guard let sessionID else { return }
        if let pick = cribPick, let encoded = try? JSONEncoder().encode(pick) {
            SessionRecords.set(encoded, forKey: pickKey(sessionID))
        } else {
            SessionRecords.remove(pickKey(sessionID))
        }
    }

    private func savedPick() -> CribPick? {
        guard let sessionID, let data = SessionRecords.data(forKey: pickKey(sessionID)) else { return nil }
        return try? JSONDecoder().decode(CribPick.self, from: data)
    }

    /// The card, if the local seat is the one to play and could lay it on the count as it stands.
    private func stillPlayable(_ card: Card) -> Card? {
        guard let seat = mySeat, table.actor == seat, table.legalPlays(forSeat: seat).contains(card) else { return nil }
        return card
    }

    /// The pick, if it is still for cards the local seat holds and has yet to discard from.
    private func validPick(_ pick: CribPick?) -> CribPick? {
        guard let pick, let seat = mySeat, table.phase == .discarding, table.handNumber == pick.handNumber,
              table.hands.indices.contains(seat), table.keptHands[seat].isEmpty else { return nil }
        let cards = pick.cards.filter { table.hands[seat].contains($0) }
        return cards.isEmpty ? nil : CribPick(handNumber: pick.handNumber, cards: Array(cards.prefix(table.cardsToDiscard)))
    }
}

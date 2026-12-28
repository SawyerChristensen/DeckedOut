//
//  IdiotGameManager.swift
//  DeckedOut
//

import Foundation
import UIKit

// MARK: The Game Engine
/// Idiot (and Vändtia) on top of `TableSession`, which loads and sends the payloads, runs the lobby and owns the
/// animation queue. This class adds what only Idiot knows: what its views display and what the player can tap.
/// The rules live entirely in `IdiotTable`; this class never decides legality itself.
final class IdiotManager: TableSession<IdiotTable> {
    static let shared = IdiotManager()

    /// The card tapped first in the swap phase, waiting for its partner from the other row.
    struct SwapPick: Codable, Equatable {
        let card: Card
        let zone: IdiotZone
    }

    /// What the player has picked but not yet played, kept with the mid-turn stash.
    private struct PendingInput: Codable {
        let selected: [Card]
        let swap: IdiotSwapArrangement?
        let pick: SwapPick?
    }

    @Published private(set) var selectedCards: [Card] = [] //the raised same-rank cards in the play zone, not played until confirmed. Local only
    @Published private(set) var swapPick: SwapPick? = nil
    /// The viewer's hand and face-up row as rearranged so far in their swap turn; nil while they lie as dealt.
    @Published private(set) var swapArrangement: IdiotSwapArrangement? = nil
    /// Vändtia's pick-up by choice takes two taps: the first arms the button, so a stray tap can't take the pile.
    @Published private(set) var isPickUpArmed: Bool = false

    private var moveSummary: String? = nil
    private var lastDecisionSteps: [IdiotStep] = [] //what the newest of this turn's decisions did, for the summary

    /// The steps the player's own taps queued during this visit, by id. The player knows which cards they just
    /// played, so those land without being told. The same step coming back from a payload (the extension closed
    /// before it was shown, as it does on every send with VoiceOver on) is told like anyone else's.
    private var liveStepIDs: Set<Int> = []
    private var isCommittingLiveStep = false

    private init() {
        super.init(placeholder: IdiotTable.newGame(playerCount: 2, seed: 0))
    }

    // MARK: - What the session asks of the game

    override var gameType: GameType { .idiot }

    /// Two to five seats: one for everyone in the conversation, and in a bigger one the first five to join play.
    override func seatCount(forChatOf people: Int) -> Int? { min(max(people, 2), 5) }

    /// The creator's region picks the rules (Vändtia in Sweden), and the table carries them to every seat.
    override func newTable(seatCount: Int, seed: UInt64) -> IdiotTable {
        .newGame(playerCount: seatCount, seed: seed, variant: Self.variantForNewGames)
    }

    static var variantForNewGames: IdiotVariant {
        #if DEBUG
        if let forced = simForcedVariant { return forced }
        #endif
        return IdiotVariant.forCurrentRegion()
    }

    /// Everyone but the Idiot counts as a winner; the win screen shows the placings.
    override func seatWon(_ seat: Int, in table: IdiotTable) -> Bool {
        table.phase == .gameOver && table.idiotSeat != seat
    }

    override func recordWin(sessionID: UUID) {
        WinTracker.shared.recordWinOnce(for: "Idiot", sessionID: sessionID)
        GameCenterManager.shared.reportWin(firstWin: .firstWinIdiot)
    }

    override func didRevealGameEnd(didWin: Bool) {
        SoundManager.instance.playGameEnd(didWin: didWin)
    }

    override func didCommit(_ step: IdiotStep) {
        switch step.event {
        case .played, .blindFlipped:
            SoundManager.instance.playCardSlap()
            HapticManager.instance.playCardSlap()
        case .drew, .pickedUp, .turnedUp, .swapped: // the player's own swaps are skipped as they are made (`ready`): one that lands here is being played back
            SoundManager.instance.playCardDeal()
        case .burned:
            SoundManager.instance.playCardDeal()
            HapticManager.instance.playCardSlap()
        case .reset:
            HapticManager.instance.playCardReorder()
        case .finished(let seat, _):
            if seat == mySeat { //the player's own last card: the moment they have won, however long the others play on
                HapticManager.instance.playCardSlap()
                if table.phase != .gameOver { SoundManager.instance.playGameEnd(didWin: true) } //at the very end the win screen plays it
            } else {
                HapticManager.instance.playCardReorder()
            }
        default:
            break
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
        isPickUpArmed = false // armed for the pile as it was: a newer table is asked about again
        guard keepingInput else {
            keepInput(nil)
            lastDecisionSteps = []
            liveStepIDs = [] //a bubble being opened starts the queue over: nothing in it is the player's doing on this visit
            return
        }
        // A message for the game on screen leaves a half-made choice alone, as far as it can still be made. The
        // player may have moved on from another device of theirs, and then the cards raised here are gone.
        keepInput(PendingInput(selected: selectedCards, swap: swapArrangement, pick: swapPick))
    }

    /// Takes up `input` as far as the table still allows it: a rearrangement of the cards the seat holds now, a
    /// card picked to swap that is still in its row, raised cards that can still be played together. Everything
    /// else is dropped, and all of it when the table isn't waiting on this seat.
    private func keepInput(_ input: PendingInput?) {
        var selected: [Card] = []
        var swap: IdiotSwapArrangement? = nil
        var pick: SwapPick? = nil
        if let input, let seat = mySeat, table.actor == seat {
            switch table.phase {
            case .swapping:
                if let arranged = input.swap, table.exchanges(to: arranged, forSeat: seat)?.isEmpty == false { swap = arranged }
                let rows = swap ?? IdiotSwapArrangement(hand: table.hands[seat], faceUp: table.faceUp[seat])
                if let picked = input.pick, picked.zone != .faceDown,
                   (picked.zone == .hand ? rows.hand : rows.faceUp).contains(picked.card) { pick = picked }
            case .playing:
                // Only cards that are still the player's to play together: one rank, legal, each held once.
                let legal = table.legalCards(forSeat: seat)
                for card in input.selected where legal.contains(card) && !selected.contains(card) && card.rank == (selected.first ?? card).rank {
                    selected.append(card)
                }
                selected = Array(selected.prefix(4))
            case .gameOver:
                break
            }
        }
        if selectedCards != selected { selectedCards = selected }
        if swapArrangement != swap { swapArrangement = swap }
        if swapPick != pick { swapPick = pick }
    }

    override func didPerform(_ decision: IdiotDecision, steps: [IdiotStep]) {
        lastDecisionSteps = steps
        liveStepIDs.formUnion(pendingSteps.suffix(steps.count).map(\.id)) //the steps this decision has just queued
    }

    override func willSend() {
        moveSummary = moveSummary(for: lastDecisionSteps)
    }

    /// "Played 3 × 7": what every notification of a move says, so a group isn't told "Your turn" a hundred times.
    override var lastMoveSummary: String? { moveSummary }

    // Cards raised, rearranged or picked to swap but not yet played survive closing the extension.
    override func stashExtra() -> Data? {
        guard !selectedCards.isEmpty || swapArrangement != nil || swapPick != nil else { return nil }
        return try? JSONEncoder().encode(PendingInput(selected: selectedCards, swap: swapArrangement, pick: swapPick))
    }

    override func restoreStashExtra(_ data: Data?) {
        guard let data, let input = try? JSONDecoder().decode(PendingInput.self, from: data) else { return }
        keepInput(input)
    }

    /// Skip jumps over the announcements with everything else; what the player has to do now is still said.
    override func skipPendingSteps() {
        super.skipPendingSteps()
        liveStepIDs = []
        turnAnnouncements.forEach(Self.postAnnouncement)
    }

    enum TurnPhase {
        case animationPhase // Steps are still animating
        case swapPhase      // The viewer's turn to swap hand and face-up cards, then say Ready
        case playPhase      // The viewer's turn to play (from hand, face-up or blind) or pick up the pile
        case idlePhase      // Someone else's decision, or watching / joining / waiting for players
        case gameEndPhase   // The game is over and every step has been shown
    }

    var phase: TurnPhase {
        switch moment {
        case .idle: return .idlePhase
        case .animating: return .animationPhase
        case .over: return .gameEndPhase
        case .deciding: return displayTable.phase == .swapping ? .swapPhase : .playPhase
        }
    }

    // MARK: - Display state (views read only these)

    var playerCount: Int { displayTable.playerCount }

    /// The other seats in table order, clockwise from the viewer (1-4 of them).
    var opponentSeats: [Int] { (1..<max(playerCount, 1)).map { (viewerSeat + $0) % playerCount } }

    /// The group of cards the viewer plays from right now (nil once out).
    var viewerZone: IdiotZone? { displayTable.zoneInPlay(forSeat: viewerSeat) }

    /// The rearrangement being made, while it is the viewer's swap turn and it still fits the cards on the table.
    private var activeSwap: IdiotSwapArrangement? {
        guard phase == .swapPhase, let seat = mySeat, let swap = swapArrangement,
              displayTable.isRearrangement(swap, forSeat: seat) else { return nil }
        return swap
    }

    /// Always shown sorted: rank low to high with Ace high and the 2s and 10s where their rank falls, then suit.
    /// During the viewer's swap turn it is the hand as they have rearranged it so far.
    var displayedPlayerHand: [Card] {
        guard let seat = mySeat, displayTable.hands.indices.contains(seat) else { return [] }
        return Self.sorted(activeSwap?.hand ?? displayTable.hands[seat])
    }

    /// The viewer's face-up row, likewise as rearranged so far during their swap turn.
    var displayedPlayerFaceUp: [Card] {
        guard let seat = mySeat, displayTable.faceUp.indices.contains(seat) else { return [] }
        return activeSwap?.faceUp ?? displayTable.faceUp[seat]
    }

    static func sorted(_ cards: [Card]) -> [Card] {
        cards.sorted { (idiotStrength($0.rank), $0.suit.rawValue) < (idiotStrength($1.rank), $1.suit.rawValue) }
    }

    /// Cards in the viewer's playing zone that the pile allows. Empty outside the viewer's play turn.
    var legalCardIDs: Set<Int> {
        guard phase == .playPhase else { return [] }
        return Set(displayTable.legalCards(forSeat: viewerSeat).map(\.id))
    }

    var mustPickUp: Bool { phase == .playPhase && displayTable.mustPickUp(forSeat: viewerSeat) }
    /// The viewer may take the pile: whenever it must, and in Vändtia whenever there is a pile to take.
    var canPickUp: Bool { phase == .playPhase && displayTable.canPickUp(forSeat: viewerSeat) }
    var canPlayBlind: Bool { phase == .playPhase && viewerZone == .faceDown }

    /// The cards of the play the viewer has just confirmed, until it lands: the table still shows them raised in its
    /// row, and that is where they fly from. A play that is told again, or anyone else's, starts from cards at rest.
    var cardsTakingOff: [Card] {
        guard let first = pendingSteps.first, liveStepIDs.contains(first.id), case .played(_, let cards, _) = first.step.event else { return [] }
        return cards
    }

    /// How many cards on top of the pile share its top card's rank: a fourth burns it.
    var pileTopRun: [Card] {
        guard let top = displayTable.pile.last else { return [] }
        return Array(displayTable.pile.reversed().prefix { $0.rank == top.rank }.reversed())
    }

    /// The rules the loaded game plays by, from its payload, so every seat sees the same name and rules whatever its region.
    var variant: IdiotVariant { table.rules }

    // MARK: - GameEngine (authoritative, for MessagesViewController's send-time captions only)

    override var playerHand: [Card] {
        guard let seat = mySeat, table.hands.indices.contains(seat) else { return [] }
        return table.hands[seat]
    }

    // MARK: - Player actions

    /// A tap on one of the viewer's cards. Swap phase: a card from one row, then one from the other, change places.
    /// Play phase: raises a legal card, adds a same-rank card to the raise, or lowers a raised one; a lone raised
    /// card tapped again is played. Taps while the player's own move is still animating are simply ignored.
    func tap(_ card: Card, zone: IdiotZone) {
        switch phase {
        case .swapPhase:
            tapToSwap(card, zone: zone)
        case .playPhase:
            guard zone == viewerZone, zone != .faceDown, legalCardIDs.contains(card.id) else {
                HapticManager.instance.playErrorFeedback()
                return
            }
            isPickUpArmed = false
            if let index = selectedCards.firstIndex(of: card) {
                if selectedCards.count == 1 {
                    confirmSelection()
                    return
                }
                selectedCards.remove(at: index)
            } else if let raised = selectedCards.first, raised.rank == card.rank {
                selectedCards.append(card)
            } else {
                selectedCards = [card]
            }
            HapticManager.instance.playCardReorder()
        case .animationPhase:
            break
        default:
            HapticManager.instance.playErrorFeedback()
        }
    }

    private func tapToSwap(_ card: Card, zone: IdiotZone) {
        guard zone != .faceDown, (zone == .hand ? displayedPlayerHand : displayedPlayerFaceUp).contains(card) else {
            HapticManager.instance.playErrorFeedback()
            return
        }
        guard let pick = swapPick, pick.card != card, pick.zone != zone else {
            // The first card of a pair, another card of the same row instead, or the picked card put back.
            swapPick = swapPick?.card == card ? nil : SwapPick(card: card, zone: zone)
            HapticManager.instance.playCardReorder()
            return
        }
        let handCard = zone == .hand ? card : pick.card
        let upCard = zone == .faceUp ? card : pick.card
        var swap = IdiotSwapArrangement(hand: displayedPlayerHand, faceUp: displayedPlayerFaceUp)
        swapPick = nil
        guard let seat = mySeat, let handIndex = swap.hand.firstIndex(of: handCard), let upIndex = swap.faceUp.firstIndex(of: upCard) else { return }
        swap.hand[handIndex] = upCard
        swap.faceUp[upIndex] = handCard
        // Back to the cards as dealt: there is nothing left to exchange.
        swapArrangement = displayTable.exchanges(to: swap, forSeat: seat)?.isEmpty == false ? swap : nil
        SoundManager.instance.playCardDeal()
        HapticManager.instance.playCardSlap()
        Self.postAnnouncement(Self.labeled(Self.faceUpText, Self.cardName(handCard))) // the card that now lies on the table
    }

    func confirmSelection() {
        guard phase == .playPhase, !selectedCards.isEmpty else {
            HapticManager.instance.playErrorFeedback()
            return
        }
        let cards = selectedCards
        selectedCards = []
        isPickUpArmed = false
        perform(.play(cards))
    }

    func playBlind(index: Int) {
        guard canPlayBlind, displayTable.faceDown[viewerSeat].indices.contains(index), displayTable.faceDown[viewerSeat][index] != nil else {
            if phase != .animationPhase { HapticManager.instance.playErrorFeedback() }
            return
        }
        selectedCards = []
        perform(.playBlind(index: index))
    }

    /// Takes the pile. When the player has a card they could play instead (Vändtia), the first tap only arms the
    /// button and the second takes the pile.
    func pickUp() {
        guard canPickUp else {
            if phase != .animationPhase { HapticManager.instance.playErrorFeedback() }
            return
        }
        if !mustPickUp, !isPickUpArmed {
            isPickUpArmed = true
            selectedCards = []
            HapticManager.instance.playCardReorder()
            Self.postAnnouncement(pickUpArmedAnnouncement) // nothing was taken yet, which a tap alone doesn't say
            return
        }
        isPickUpArmed = false
        selectedCards = []
        perform(.pickUp)
    }

    /// Ends the swap turn: the exchanges still standing become decisions, then Ready. The cards already lie as the
    /// player arranged them, so their own swaps aren't played back to them.
    func ready() {
        guard phase == .swapPhase, let seat = mySeat else {
            if phase != .animationPhase { HapticManager.instance.playErrorFeedback() }
            return
        }
        let swaps = activeSwap.flatMap { table.exchanges(to: $0, forSeat: seat) } ?? []
        swapPick = nil
        swapArrangement = nil
        for swap in swaps {
            guard perform(swap) else { return }
        }
        guard perform(.ready) else { return }
        skipPendingSteps()
        if table.actor == seat { saveMidTurnState(conversationID: "") } //the last to declare may lead as well: the turn goes on
    }
}

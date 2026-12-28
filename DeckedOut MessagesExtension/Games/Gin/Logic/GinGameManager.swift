//
//  GinGameManager.swift
//  DeckedOut
//
//  Created by Sawyer Christensen on 11/26/25.
//

import Foundation

// A mid-turn hand snapshot tagged with the turn it belongs to, so a stash left behind by an
// interrupted turn (e.g. the app got killed before the post-send completion handler could clear
// it) can only be restored into that exact same turn, never a later one.
private struct MidTurnStash: Codable {
    let turnNumber: Int
    let hand: [Card]
}

enum GinRoundWinType: String, Codable {
    case gin
    case knock
    case undercut
}

enum GinRoundWinner: String, Codable {
    case sender
    case receiver
}

// V1: Legacy 2-player game snapshot
struct GinRummyGameState: Codable, BasicGameState {
    let sessionID: UUID
    let deck: [Card]
    let discardPile: [Card]
    let senderHand: [Card]
    let receiverHand: [Card]
    let senderDrewFromDeck: Bool
    let indexSenderDrewTo: Int?
    let indexSenderDiscardedFrom: Int?
    let turnNumber: Int
    let senderCardBack: String? //the card-back the sender has equipped; optional for backward compat
    let receiverCardBack: String? //the receiver's card-back; needed when the receiver wins on the sender's turn (undercut)
    let roundWinner: GinRoundWinner? //explicit winner metadata for non-gin round endings
    let roundWinType: GinRoundWinType? //distinguishes gin/knock/undercut outcomes
}

// V2: Seat-based groupchat multiplayer game snapshot
struct GinRummyV2GameState: Codable, V2GameState {
    let sessionID: UUID
    let deck: [Card]
    let discardPile: [Card]
    let seats: [UUID]
    let hands: [[Card]]
    let currentSeatIndex: Int
    let turnNumber: Int
    let lastPlayerDrewFromDeck: Bool
    let lastPlayerIndexDrewTo: Int?
    let lastPlayerIndexDiscardedFrom: Int?
    let seatCardBacks: [String]? //parallel to seats; optional for backward compat
}

// MARK: The Game Engine
class GinRummyManager: ObservableObject, GameEngine, GroupChatCapable {
    static let shared = GinRummyManager()
    static let unclaimedSeat = UUID(uuidString: "00000000-0000-0000-0000-000000000000")!
    
    @Published var extensionWidth: CGFloat = 375
    @Published var sessionID: UUID? = nil
    @Published var playerHand: [Card] = []
    @Published var opponentHand: [Card] = []
    @Published var deck: [Card] = []
    @Published var discardPile: [Card] = []
    @Published var phase: TurnPhase = .animationPhase //stays local
    @Published var opponentDrewFromDeck: Bool = false
    @Published var indexDrawnTo: Int? = nil
    @Published var indexDiscardedFrom: Int? = nil
    var drawnCard: Card? = nil
    @Published var playerHasWon: Bool = false //stays local
    @Published var opponentHasWon: Bool = false //stays local
    @Published var isGameOver: Bool = false //stays local
    @Published var turnNumber: Int = 0

    var hasPerformedInitialLoad: Bool = false //stays local. this is just for the 0.5 delay in game view when you open a message
    var handSize: Int = 7 //configurable from the menu (7 or 10)
    var is1v1: Bool = true
    
    // Knock state is only used in legacy 1v1 10-card gin.
    @Published private var shouldKnockOnDiscard: Bool = false
    private var roundWinner: GinRoundWinner? = nil
    private var roundWinType: GinRoundWinType? = nil
    var currentRoundWinType: GinRoundWinType? { roundWinType }
    var isKnockArmed: Bool { shouldKnockOnDiscard }
    var shouldShowKnockRules: Bool { is1v1 }

    // Snapshot of playerHand taken on the first sort of a cycle, restored when the user returns to the unsorted state.
    private var originalPlayerHandOrder: [Card]? = nil

    // Card-back equipped by each player (sent in the message payload)
    @Published var opponentCardBack: String = "cardBackRed" //v1: the single opponent's equipped back
    @Published var seatCardBacks: [String] = [] //v2: parallel to `seats`; updated each turn

    // Set the instant an opponent's card lands on the discard pile: holds that opponent's equipped
    // card-back name. The discard pile reads it to cross-fade the just-landed card's front from the
    // opponent's theme into the local player's equipped theme, then clears it. nil at every other time.
    @Published var discardCrossfadeFromBack: String? = nil

    // Multiplayer (V2) properties
    var seats: [UUID] = []
    var mySeatIndex: Int = 0
    @Published var allHands: [[Card]] = []
    var animatingOpponentSeat: Int = 0
    var isSpectating: Bool = false
    @Published var isAnimatingOpponentTurn: Bool = false
    @Published var isJoiningPhase: Bool = false
    @Published var isSettlingAfterJoin: Bool = false
    @Published var joinWasOverwritten: Bool = false
    var pendingJoinState: GinRummyV2GameState? = nil
    var localParticipantID: UUID? = nil

    var needsToJoin: Bool {
        guard isJoiningPhase, let lpID = localParticipantID else { return false }
        return !seats.contains(lpID)
    }

    /// Returns the card-back image name for a specific seat. Falls back to `cardBackRed`.
    func cardBack(forSeat seatIndex: Int) -> String {
        if is1v1 { return opponentCardBack }
        return seatCardBacks.indices.contains(seatIndex) ? seatCardBacks[seatIndex] : "cardBackRed"
    }

    /// Card-back to display on the deck/discard stacks when it isn't the user's turn.
    /// During animation, matches the seat currently drawing from the deck so the animated card and the deck share a back.
    /// Otherwise reflects the upcoming player's back so the deck updates as soon as the previous turn lands.
    var opponentDeckCardBack: String {
        if is1v1 { return opponentCardBack }
        guard !seats.isEmpty else { return "cardBackRed" }
        if phase == .animationPhase || isAnimatingOpponentTurn {
            return cardBack(forSeat: animatingOpponentSeat)
        }
        let nextSeat = (animatingOpponentSeat + 1) % seats.count
        return cardBack(forSeat: nextSeat)
    }

    private init() {} // values are already initialized here ^

    // The View Controller will listen to these to know when to send the message
    var onTurnCompleted: ((Data, GameType) -> Void)?
    var onJoinCompleted: ((Data, GameType) -> Void)?
    
    enum TurnPhase {
        case animationPhase // Animating the opponents turn before your own
        case drawPhase      // Waiting for user to pick from Deck or Discard
        case discardPhase   // Waiting for user to drag a card to discard pile
        case idlePhase      // Opponent's turn
        case gameEndPhase   // Only unlocked upon winning
    }
    
    
    func drawFromDeck() {
        guard phase == .drawPhase, !deck.isEmpty else { return }
        let card = deck.popLast()!
        indexDrawnTo = playerHand.addDrawn(card, sortedBy: handSort)
        drawnCard = card
        opponentDrewFromDeck = true
        phase = .discardPhase
    }

    func drawFromDiscard() {
        guard phase == .drawPhase, !discardPile.isEmpty else { return }
        let card = discardPile.popLast()!
        indexDrawnTo = playerHand.addDrawn(card, sortedBy: handSort)
        drawnCard = card
        opponentDrewFromDeck = false
        phase = .discardPhase
    }
    
    /// What the sort button is set to. The hand it sorts is published, so the button follows.
    var handSort: HandSort {
        guard let sessionID else { return .dealt }
        return HandSort(rawValue: UserDefaults.standard.integer(forKey: "handSort_\(sessionID.uuidString)")) ?? .dealt
    }

    func sortPlayerHand(sortState: Int) {
        let order = HandSort(rawValue: sortState) ?? .dealt
        if let sessionID {
            let key = "handSort_\(sessionID.uuidString)"
            if order == .dealt {
                UserDefaults.standard.removeObject(forKey: key)
            } else {
                UserDefaults.standard.set(order.rawValue, forKey: key)
            }
        }
        if order == .dealt {
            if let snapshot = originalPlayerHandOrder {
                playerHand = playerHand.ordered(like: snapshot)
                originalPlayerHandOrder = nil
            } else {
                objectWillChange.send() //the hand stays as it is, but the button changes
            }
        } else {
            // Capture the pre-sort order the first time we sort in a cycle
            if originalPlayerHandOrder == nil {
                originalPlayerHandOrder = playerHand
            }
            playerHand = playerHand.sorted(by: order)
        }
        HapticManager.instance.playCardReorder()
    }
    
    var canPlayerKnock: Bool {
        guard is1v1 else { return false } //only available in 1v1 play
        //guard handSize == 10 else { return false }
        guard phase == .discardPhase else { return false }

        // Before the discard, the hand has 8 or 11 cards. Show the button when any legal discard would leave a non-gin hand with 10 or less deadwood.
        if playerHand.count == handSize + 1 {
            return playerHand.contains { candidate in
                var postDiscardHand = playerHand
                guard let index = postDiscardHand.firstIndex(of: candidate) else { return false }
                postDiscardHand.remove(at: index)
                return canKnock(afterDiscardingWith: postDiscardHand)
            }
        }

        return canKnock(afterDiscardingWith: playerHand) //keeps the button visible during opponents turn
    }
    
    private func canKnock(afterDiscardingWith hand: [Card]) -> Bool {
        guard hand.count == handSize else { return false }
        guard !GinRummyValidator.canMeldAllCards(hand: hand) else { return false }
        return GinRummyValidator.minimumDeadwoodPoints(hand: hand) <= 10
    }
    
    func requestKnock() {
        // Tapping again disarms knock so the player can back out before discarding.
        if shouldKnockOnDiscard {
            shouldKnockOnDiscard = false
            HapticManager.instance.playCardReorder()
            return
        }

        guard canPlayerKnock else {
            HapticManager.instance.playErrorFeedback()
            return
        }

        shouldKnockOnDiscard = true
        HapticManager.instance.playCardReorder()
    }
    
    func discardCard(card: Card) { //possible room for refactoring/removing discardCard
        guard phase == .discardPhase, let index = playerHand.firstIndex(of: card) else {
            return
        }
        // Capture and clear the local knock intent at discard-time so one tap only applies to one discard.
        let shouldEvaluateKnock = shouldKnockOnDiscard
        shouldKnockOnDiscard = false

        if let drawn = drawnCard, let drawnIndex = playerHand.firstIndex(of: drawn) {
            indexDrawnTo = drawnIndex
        }
        indexDiscardedFrom = index
        playerHand.remove(at: index) //we could also use indexDiscardedFrom...
        discardPile.append(card)
        SoundManager.instance.playCardSlap()
        HapticManager.instance.playCardSlap()

        roundWinner = nil
        roundWinType = nil

        playerHasWon = GinRummyValidator.canMeldAllCards(hand: playerHand)
        if playerHasWon {
            isGameOver = true
            roundWinner = .sender
            roundWinType = .gin
            SoundManager.instance.playGameEnd(didWin: true)
            phase = .gameEndPhase
            recordWinOnce()
            if GinRummyValidator.isSingleRun(hand: playerHand) {
                Task { @MainActor in GameCenterManager.shared.report(.ginMaster) }
            }
        } else if shouldEvaluateKnock && canPlayerKnock {
            resolveKnockRoundForLegacySender()
        } else {
            isGameOver = false
            phase = .idlePhase
        }
        sendGameStateSwitch()
    }

    private func resolveKnockRoundForLegacySender() {
        guard let outcome = GinRummyValidator.evaluateKnock(knockerHand: playerHand, defenderHand: opponentHand) else {
            isGameOver = false
            phase = .idlePhase
            return
        }

        if outcome.isUndercut {
            playerHasWon = false
            opponentHasWon = true
            roundWinner = .receiver
            roundWinType = .undercut
        } else {
            playerHasWon = true
            opponentHasWon = false
            roundWinner = .sender
            roundWinType = .knock
            recordWinOnce()
        }

        isGameOver = true
        SoundManager.instance.playGameEnd(didWin: playerHasWon)
        phase = .gameEndPhase
    }
    
    /// Counted once per game: the winning turn can be loaded and played out more than once.
    private func recordWinOnce() {
        guard let sessionID else { return }
        WinTracker.shared.recordWinOnce(for: "Gin Rummy", sessionID: sessionID)
        GameCenterManager.shared.reportWin(firstWin: .firstWinGin)
    }

    // MARK: Utility
    func checkWin() { //set for deprecation when we disallow first turn wins
        roundWinner = nil
        roundWinType = nil
        playerHasWon = GinRummyValidator.canMeldAllCards(hand: playerHand)
        opponentHasWon = GinRummyValidator.canMeldAllCards(hand: opponentHand)
        if playerHasWon {
            roundWinner = .sender
            roundWinType = .gin
        } else if opponentHasWon {
            roundWinner = .receiver
            roundWinType = .gin
        }
        isGameOver = playerHasWon || opponentHasWon
    }
    
    //For when the deck has run out, or is about to: shuffles the discard pile in under whatever is left of it. The top two
    //discards stay, so when the next player's device rewinds this turn to animate it there is still a card there. Five
    //players with 10 cards each start with one card in the deck and one discard, so there may be nothing to shuffle in yet.
    private func reshuffleDiscardIntoDeck() {
        guard discardPile.count > 2 else { return }
        deck = discardPile.dropLast(2).shuffled() + deck
        discardPile = Array(discardPile.suffix(2))
    }
    
    //Takes the card a restored hand had already drawn off the pile it came from. It's the one the hand has more of than
    //when the turn began: with two decks in play, a hand can hold the twin of the deck's top card without having drawn it.
    private func removeDrawnCard(in hand: [Card], drawnTo handBefore: [Card]) {
        guard let topDeckCard = deck.last else { discardPile.removeLast(); return }
        let held = hand.filter { $0.id == topDeckCard.id }.count
        if held > handBefore.filter({ $0.id == topDeckCard.id }).count {
            deck.removeLast()
        } else {
            discardPile.removeLast()
        }
    }

    func saveMidTurnState(conversationID: String) {
        guard phase == .discardPhase, let sID = sessionID else { return } //only save if the user is currently in the middle of a turn

        let stash = MidTurnStash(turnNumber: turnNumber, hand: playerHand)
        if let encoded = try? JSONEncoder().encode(stash) {
            UserDefaults.standard.set(encoded, forKey: "midTurn_\(sID.uuidString)")
        }
    }

    func clearMidTurnState(conversationID: String) {
        guard let sID = sessionID else { return }
        UserDefaults.standard.removeObject(forKey: "midTurn_\(sID.uuidString)")
    }
    
    // MARK: - Game State Loading
    func loadState(from data: Data, isPlayersTurn: Bool, localParticipantID: UUID = UUID(), is1v1: Bool = true, conversationID: String, isExplicitChange: Bool = false) {
        if isExplicitChange {
            turnQueue.clear()
        } else if isShowingTurn {
            turnQueue.wait(while: { [weak self] in self?.isShowingTurn == true }) { [weak self] in
                self?.readState(from: data, isPlayersTurn: isPlayersTurn, localParticipantID: localParticipantID, is1v1: is1v1, conversationID: conversationID, isExplicitChange: false)
            }
            return
        }
        readState(from: data, isPlayersTurn: isPlayersTurn, localParticipantID: localParticipantID, is1v1: is1v1, conversationID: conversationID, isExplicitChange: isExplicitChange)
    }

    private let turnQueue = TurnQueue()
    private var isShowingTurn: Bool { sessionID != nil && !isJoiningPhase && (phase == .animationPhase || isAnimatingOpponentTurn) }

    private func readState(from data: Data, isPlayersTurn: Bool, localParticipantID: UUID, is1v1: Bool, conversationID: String, isExplicitChange: Bool) {
        if is1v1 == false, let v2State = try? JSONDecoder().decode(GinRummyV2GameState.self, from: data) {
            loadV2State(state: v2State, localParticipantID: localParticipantID, conversationID: conversationID, isExplicitChange: isExplicitChange)
        } else if let legacyState = try? JSONDecoder().decode(GinRummyGameState.self, from: data) {
            loadLegacyState(state: legacyState, isPlayersTurn: isPlayersTurn, conversationID: conversationID, isExplicitChange: isExplicitChange)
        } else if let v2State = try? JSONDecoder().decode(GinRummyV2GameState.self, from: data) { //a group game whose message is flagged as 1v1, as retried joins from versions up to 3.9 are
            loadV2State(state: v2State, localParticipantID: localParticipantID, conversationID: conversationID, isExplicitChange: isExplicitChange)
        } else {
            print("Error: Failed to decode GinRummyGameState from data.")
        }
    }

    // MARK: 1v1 Loading
    private func loadLegacyState(state: GinRummyGameState, isPlayersTurn: Bool, conversationID: String, isExplicitChange: Bool) {
        let isInitialLoad = (self.sessionID == nil)
        let isSameSession = (self.sessionID == state.sessionID)
        let isNewTurn = state.turnNumber > self.turnNumber

        guard isInitialLoad || (isSameSession && isNewTurn) || isExplicitChange else { return }

        if isExplicitChange {
            resetToInit()
        }
        
        self.is1v1 = true
        self.sessionID = state.sessionID
        self.turnNumber = state.turnNumber
        self.deck = state.deck
        self.discardPile = state.discardPile
        self.roundWinner = state.roundWinner
        self.roundWinType = state.roundWinType
        self.shouldKnockOnDiscard = false
        // Hand size isn't transmitted explicitly — infer it from the post-turn hand count.
        self.handSize = state.senderHand.count
        // The sender of this message is the opponent we're about to play against.
        if isPlayersTurn, let sentBack = state.senderCardBack {
            self.opponentCardBack = sentBack
        }

        let midTurnKey = "midTurn_\(state.sessionID.uuidString)"
        var matchingStash: MidTurnStash? = nil
        if isPlayersTurn,
           let data = UserDefaults.standard.data(forKey: midTurnKey),
           let stash = try? JSONDecoder().decode(MidTurnStash.self, from: data) {
            // The stash is only valid for the exact turn it was captured on. Same sessionID (so
            // definitely this game) but a lower turnNumber means an earlier turn's stash was never
            // cleared (e.g. the app was killed before the post-send completion handler ran) — it's
            // an orphan left over from the bug this tagging is meant to prevent, so discard it and
            // fall through to a normal fresh-turn load instead of restoring stale cards.
            if stash.turnNumber == state.turnNumber {
                matchingStash = stash
            } else {
                UserDefaults.standard.removeObject(forKey: midTurnKey)
            }
        }

        if let stash = matchingStash { //the user is mid-turn, and the stash matches this exact turn...
            self.playerHand = stash.hand
            self.opponentHand = state.senderHand
            removeDrawnCard(in: stash.hand, drawnTo: state.receiverHand)
            phase = .discardPhase

        } else if isPlayersTurn { //the user is beginning their turn...
            self.playerHand = state.receiverHand
            // Derive the local winner flags from the round result up front. If the opponent's
            // turn ended the game (e.g. they knocked and were undercut), isGameOver is now true
            // and the result is revealed after the closing animation completes in opponentDiscardCard.
            hydrateLegacyWinnerFlagsFromRoundResult(isPlayersTurn: isPlayersTurn)
            if playerHasWon { recordWinOnce() } //the opponent knocked and we undercut them: this is where we find out
            let hasVisualsToAnimate = prepareOpponentTurnVisuals(state: state)
            if hasVisualsToAnimate {//it is not the first turn...
                phase = .animationPhase
            } else { //it is the first turn...
                if !isGameOver {
                    checkWin() //this would be a first turn win. chance of that is 1 in 308,984! (refactor to prevent this edge case in later update)
                }
                if isGameOver {
                    phase = .gameEndPhase
                    SoundManager.instance.playGameEnd(didWin: self.playerHasWon)
                } else {
                    phase = .drawPhase
                }
            }
            
        } else { //it is not the players turn...
            self.playerHand = state.senderHand
            self.opponentHand = state.receiverHand
            hydrateLegacyWinnerFlagsFromRoundResult(isPlayersTurn: isPlayersTurn)
            if !isGameOver {
                playerHasWon = GinRummyValidator.canMeldAllCards(hand: self.playerHand)
                if playerHasWon {
                    roundWinner = .sender
                    roundWinType = .gin
                    isGameOver = true
                }
            }
            if isGameOver {
                phase = .gameEndPhase
                SoundManager.instance.playGameEnd(didWin: self.playerHasWon)
            } else {
                // only enter animation phase if it's our turn to watch the opponent move
                phase = .idlePhase
            }
        }
    }

    private func hydrateLegacyWinnerFlagsFromRoundResult(isPlayersTurn: Bool) {
        guard let winner = roundWinner else {
            playerHasWon = false
            opponentHasWon = false
            isGameOver = false
            return
        }

        // In legacy state, sender == message author and receiver == viewer.
        // `isPlayersTurn` means the local player is receiver for this update.
        let localIsReceiver = isPlayersTurn
        let localWon: Bool
        if localIsReceiver {
            localWon = (winner == .receiver)
        } else {
            localWon = (winner == .sender)
        }

        playerHasWon = localWon
        opponentHasWon = !localWon
        isGameOver = true
    }

    // MARK: Groupchat Loading
    private func loadV2State(state: GinRummyV2GameState, localParticipantID: UUID, conversationID: String, isExplicitChange: Bool) {
        let isInitialLoad = (self.sessionID == nil)
        let isSameSession = (self.sessionID == state.sessionID)
        let isNewTurn = state.turnNumber > self.turnNumber
        let isConcurrentWinner = isSameSession &&
                                    (state.turnNumber == self.turnNumber) &&
                                    (state.seats.map { $0.uuidString }.joined() > self.seats.map { $0.uuidString }.joined())

        guard isExplicitChange || isInitialLoad || (isSameSession && isNewTurn) || isConcurrentWinner else {
            return
        }
        if isExplicitChange { resetToInit() }

        self.is1v1 = false //before anything can return early: a join sent from there says which kind of game it is by this
        self.isAnimatingOpponentTurn = false //whatever turn was being shown gives way to this one, which sets it again if it has a move to show

        let isMissingUserID = !state.seats.contains(localParticipantID)
        let joinRecord = "gin_joined_\(state.sessionID.uuidString)"
        if isMissingUserID, UserDefaults.standard.data(forKey: joinRecord) != nil { //if the user is missing from seats, but we have a record of them joining...
            if !state.seats.contains(Self.unclaimedSeat) { //...a table with no seat left: there's nothing to join again, so they watch
                UserDefaults.standard.removeObject(forKey: joinRecord)
            } else {
                self.localParticipantID = localParticipantID
                self.pendingJoinState = state
                self.seats = state.seats
                self.turnNumber = state.turnNumber
                self.isJoiningPhase = true
                self.joinWasOverwritten = true
                return
            }
        }
        
        self.localParticipantID = localParticipantID
        self.sessionID = state.sessionID
        self.turnNumber = state.turnNumber
        self.seats = state.seats
        self.deck = state.deck
        self.discardPile = state.discardPile
        self.allHands = state.hands
        // Hand size isn't transmitted explicitly — infer it from any seat's post-turn hand count.
        if let firstHand = state.hands.first { self.handSize = firstHand.count }
        // Take the latest per-seat card backs from the message, defaulting any missing entries.
        var incomingBacks = state.seatCardBacks ?? Array(repeating: "cardBackRed", count: state.seats.count)
        if incomingBacks.count < state.seats.count {
            incomingBacks.append(contentsOf: Array(repeating: "cardBackRed", count: state.seats.count - incomingBacks.count))
        }
        self.seatCardBacks = incomingBacks

        // Joining phase: unclaimed seats remain
        if state.seats.contains(Self.unclaimedSeat) {
            self.isJoiningPhase = true
            self.pendingJoinState = state
            let emptySeatCount = state.seats.filter { $0 == Self.unclaimedSeat }.count

            if let seatIndex = state.seats.firstIndex(of: localParticipantID) {
                // User already has a seat — set up the board
                self.mySeatIndex = seatIndex
                self.playerHand = state.hands[seatIndex]
            } else if emptySeatCount == 1 {
                // User hasn't joined and there is exactly one seat left
                Task { @MainActor in
                    self.joinGame(shouldBroadcast: false)
                }
                return
            }

            // user already joined, OR user hasn't joined but seats != 1
            self.phase = .idlePhase
            return

        } // else...
        
        // The game has started!
        self.isJoiningPhase = false

        // The player inserted their localParticipantIdentifier during the join phase
        guard let seatIndex = state.seats.firstIndex(of: localParticipantID) else { // else the user hasnt joined this game. (Joined the groupchat after start?)
            self.playerHand = []
            self.isSpectating = true
            self.phase = .idlePhase
            return
        }

        self.mySeatIndex = seatIndex
        let isMyTurn = (state.currentSeatIndex == seatIndex)
        self.playerHand = state.hands[seatIndex]
        let playerBeforeUser = (seatIndex - 1 + state.seats.count) % state.seats.count
        self.animatingOpponentSeat = playerBeforeUser

        let midTurnKey = "midTurn_\(state.sessionID.uuidString)"
        var matchingStash: MidTurnStash? = nil
        if isMyTurn,
           let data = UserDefaults.standard.data(forKey: midTurnKey),
           let stash = try? JSONDecoder().decode(MidTurnStash.self, from: data) {
            // Same sessionID, but a lower turnNumber means an earlier turn's stash never got
            // cleared (e.g. the app was killed before the post-send completion handler ran).
            // Discard the orphan instead of restoring cards from a turn that's already over.
            if stash.turnNumber == state.turnNumber {
                matchingStash = stash
            } else {
                UserDefaults.standard.removeObject(forKey: midTurnKey)
            }
        }

        if let stash = matchingStash {
            self.isSpectating = false
            self.opponentHand = state.hands[playerBeforeUser]
            self.playerHand = stash.hand
            removeDrawnCard(in: stash.hand, drawnTo: state.hands[seatIndex])
            phase = .discardPhase

        } else if isMyTurn {
            self.isSpectating = false
            let hasVisualsToAnimate = prepareOpponentTurnVisualsV2(state: state, previousSeat: playerBeforeUser)
            if hasVisualsToAnimate {
                phase = .animationPhase
            } else { //it is the first turn
                checkWin()
                if isGameOver {
                    phase = .gameEndPhase
                    SoundManager.instance.playGameEnd(didWin: self.playerHasWon)
                } else {
                    phase = .drawPhase
                }
            }

        } else { //it is not the current users turn
            self.isSpectating = true
            playerHasWon = GinRummyValidator.canMeldAllCards(hand: self.playerHand)
            if playerHasWon {
                phase = .gameEndPhase
                SoundManager.instance.playGameEnd(didWin: true)
            } else {
                let lastPlayerSeat = (state.currentSeatIndex - 1 + state.seats.count) % state.seats.count
                self.animatingOpponentSeat = lastPlayerSeat
                phase = .idlePhase
                if lastPlayerSeat == seatIndex {
                    //Our own last turn, opened again: it's already on the table, and our seat has no hand up there to replay it from.
                    self.opponentHand = state.hands[playerBeforeUser]
                } else if prepareOpponentTurnVisualsV2(state: state, previousSeat: lastPlayerSeat) {
                    isAnimatingOpponentTurn = true
                } else if GinRummyValidator.canMeldAllCards(hand: state.hands[lastPlayerSeat]) {
                    //They won, with a move that can't be shown: it was finished after leaving Messages halfway through it, and
                    //went out without the slot they drew to. The replay is what notices a win otherwise.
                    opponentHasWon = true
                    isGameOver = true
                    roundWinner = .sender
                    roundWinType = .gin
                    phase = .gameEndPhase
                    SoundManager.instance.playGameEnd(didWin: false)
                }
            }
        }
    }
    
    private func resetToInit() {
        self.sessionID = nil
        self.playerHand = []
        self.opponentHand = []
        self.deck = []
        self.discardPile = []
        self.phase = .animationPhase
        self.opponentDrewFromDeck = false
        self.indexDrawnTo = nil
        self.indexDiscardedFrom = nil
        self.drawnCard = nil
        self.shouldKnockOnDiscard = false
        self.originalPlayerHandOrder = nil // otherwise a previous game's sort snapshot blocks capturing the new hand's order
        self.playerHasWon = false
        self.opponentHasWon = false
        self.isGameOver = false
        self.roundWinner = nil
        self.roundWinType = nil
        self.hasPerformedInitialLoad = false
        self.turnNumber = 0
        self.seats = []
        self.mySeatIndex = 0
        self.allHands = []
        self.animatingOpponentSeat = 0
        self.isSpectating = false
        self.isAnimatingOpponentTurn = false
        self.is1v1 = true
        self.handSize = 7
        self.localParticipantID = nil
        self.isJoiningPhase = false
        self.isSettlingAfterJoin = false
        self.joinWasOverwritten = false
        self.pendingJoinState = nil
        self.opponentCardBack = "cardBackRed"
        self.seatCardBacks = []
        self.discardCrossfadeFromBack = nil
    }
    
    // MARK: Opponent Turn Animations
    private func prepareOpponentTurnVisuals(state: GinRummyGameState) -> Bool {
        guard let discardedIndex = state.indexSenderDiscardedFrom,
              let drawnIndex = state.indexSenderDrewTo else {
            self.opponentHand = state.senderHand //first turn! simple init, no turn to show
            return false
        }
        
        self.opponentDrewFromDeck = state.senderDrewFromDeck
        indexDrawnTo = drawnIndex
        indexDiscardedFrom = discardedIndex
        
        var opponentsHandPreAnimation = state.senderHand
        let cardTheyDiscarded = discardPile.popLast()! //we will animate it back later...
        opponentsHandPreAnimation.insert(cardTheyDiscarded, at: discardedIndex)
        let cardToReturn = opponentsHandPreAnimation.remove(at: drawnIndex)
        if opponentDrewFromDeck {
            deck.append(cardToReturn)
        } else {
            discardPile.append(cardToReturn)
        }
        opponentHand = opponentsHandPreAnimation
        
        return true
    }

    private func prepareOpponentTurnVisualsV2(state: GinRummyV2GameState, previousSeat: Int) -> Bool {
        guard let discardedIndex = state.lastPlayerIndexDiscardedFrom,
              let drawnIndex = state.lastPlayerIndexDrewTo else {
            self.opponentHand = state.hands[previousSeat] //first turn! simple init, no turn to show
            return false
        }

        self.opponentDrewFromDeck = state.lastPlayerDrewFromDeck
        indexDrawnTo = drawnIndex
        indexDiscardedFrom = discardedIndex

        var opponentsHandPreAnimation = state.hands[previousSeat]
        let cardTheyDiscarded = discardPile.popLast()!
        opponentsHandPreAnimation.insert(cardTheyDiscarded, at: discardedIndex)
        let cardToReturn = opponentsHandPreAnimation.remove(at: drawnIndex)
        if opponentDrewFromDeck {
            deck.append(cardToReturn)
        } else {
            discardPile.append(cardToReturn)
        }
        opponentHand = opponentsHandPreAnimation

        return true
    }
    
    func opponentDrawFromDeck() {
        guard phase == .animationPhase || isAnimatingOpponentTurn,
              !deck.isEmpty,
              let drawIndex = indexDrawnTo,
              drawIndex <= opponentHand.count else {
            return
        }
        let card = deck.popLast()!
        opponentHand.insert(card, at: drawIndex)
    }

    func opponentDrawFromDiscard() {
        guard phase == .animationPhase || isAnimatingOpponentTurn,
              !discardPile.isEmpty,
              let drawIndex = indexDrawnTo,
              drawIndex <= opponentHand.count else {
            return
        }
        let card = discardPile.popLast()!
        opponentHand.insert(card, at: drawIndex)
    }

    func opponentDiscardCard(card: Card) {
        guard phase == .animationPhase || isAnimatingOpponentTurn,
              let discardIndex = indexDiscardedFrom,
              discardIndex < opponentHand.count,
              opponentHand[discardIndex] == card else { //a flight from before the table was loaded again has nothing to land on
            return
        }
        opponentHand.remove(at: discardIndex)
        discardPile.append(card)
        // Record the discarding opponent's back so the discard pile can cross-fade this card's front
        // from their theme into the local player's theme as their turn ends.
        discardCrossfadeFromBack = cardBack(forSeat: animatingOpponentSeat) // 1v1 handled inside
        SoundManager.instance.playCardSlap()
        HapticManager.instance.playCardSlap()

        if isGameOver {
            // The round was already resolved when this state loaded (the opponent knocked —
            // a knock win, or an undercut loss). Reveal the outcome now that the closing
            // animation has played, preserving the hydrated winner flags.
            isAnimatingOpponentTurn = false
            SoundManager.instance.playGameEnd(didWin: self.playerHasWon)
            phase = .gameEndPhase
            return
        }

        opponentHasWon = GinRummyValidator.canMeldAllCards(hand: opponentHand)
        if opponentHasWon {
            isGameOver = true
            roundWinner = .sender
            roundWinType = .gin
            SoundManager.instance.playGameEnd(didWin: false)
            isAnimatingOpponentTurn = false
            phase = .gameEndPhase
        } else if isAnimatingOpponentTurn {
            let turn = turnNumber
            Task { @MainActor in
                try? await Task.sleep(nanoseconds: 1_000_000_000) // 1s
                if self.turnNumber == turn { self.isAnimatingOpponentTurn = false } //a turn loaded meanwhile has set it for itself
            }
        } else {
            phase = .drawPhase
        }
    }
    
    // MARK: Init New Game
    func createNewGameState(seats: [UUID]) -> Data? {
        let newSessionID = UUID()
        guard let creatorSeat = seats.first else { return nil }

        // In self-messages iMessage can surface only one unique participant.
        // Mirror that seat so game setup still follows legacy 2-player flow.
        let normalizedSeats = seats.count == 1 ? [creatorSeat, creatorSeat] : seats
        let playerCount = normalizedSeats.count

        // Scale decks dynamically: 1 deck for 1-5 players, 2 for 6-10, etc.
        let decksNeeded = max(1, (playerCount - 1) / 5 + 1)
        var newDeck = (0..<decksNeeded)
            .flatMap { _ in Deck().cards }
            .shuffled()

        var newHands: [[Card]] = Array(repeating: [], count: playerCount)
        for _ in 0..<handSize {
            for i in 0..<playerCount {
                newHands[i].append(newDeck.popLast()!)
            }
        }

        var newDiscardPile: [Card] = []
        newDiscardPile.append(newDeck.popLast()!)

        // Only seat 0 belongs to the creator; remaining seats are unclaimed until players join
        var seatList = [normalizedSeats[0]]
        for _ in 1..<playerCount {
            seatList.append(Self.unclaimedSeat)
        }

        let myCardBack = CurrentTheme.shared.selectedName

        if normalizedSeats.count == 2 { //1v1 game mode, create legacy game state
            let legacyState = GinRummyGameState(
                sessionID: newSessionID,
                deck: newDeck,
                discardPile: newDiscardPile,
                senderHand: newHands[0],
                receiverHand: newHands[1],
                senderDrewFromDeck: false,
                indexSenderDrewTo: nil,
                indexSenderDiscardedFrom: nil,
                turnNumber: 0,
                senderCardBack: myCardBack,
                receiverCardBack: nil, //the receiver hasn't equipped/revealed a back yet at creation
                roundWinner: nil,
                roundWinType: nil)
            self.is1v1 = true
            return try? JSONEncoder().encode(legacyState)

        } else { //we have a groupchat
            // Only the creator's back is known up front; other seats default until they join.
            var initialBacks = Array(repeating: "cardBackRed", count: playerCount)
            initialBacks[0] = myCardBack
            let initialState = GinRummyV2GameState(
                sessionID: newSessionID,
                deck: newDeck,
                discardPile: newDiscardPile,
                seats: seatList,
                hands: newHands,
                currentSeatIndex: 1 % playerCount,
                turnNumber: 0,
                lastPlayerDrewFromDeck: false,
                lastPlayerIndexDrewTo: nil,
                lastPlayerIndexDiscardedFrom: nil,
                seatCardBacks: initialBacks
            )
            self.is1v1 = false
            return try? JSONEncoder().encode(initialState)
        }
    }

    // MARK: Join Groupchat Logic
    func joinGame(shouldBroadcast: Bool = true) {
        guard let state = pendingJoinState,
              let lpID = localParticipantID,
              let joinData = getJoinData(state: state, localParticipantID: lpID) else { return }

        joinWasOverwritten = false
        pendingJoinState = nil
        if shouldBroadcast {
            //Only a join that was sent can be overwritten by another. The last seat is taken without a message (its first
            //move carries the join), so until then the bubble doesn't have it, and that isn't anyone else's doing.
            UserDefaults.standard.set(joinData, forKey: "gin_joined_\(state.sessionID.uuidString)")
            onJoinCompleted?(joinData, .ginRummy)
        }
        loadState(from: joinData, isPlayersTurn: false, localParticipantID: lpID, is1v1: false, conversationID: "")
        
        if isJoiningPhase {
            isSettlingAfterJoin = true
            Task { @MainActor in
                try? await Task.sleep(nanoseconds: 2_000_000_000) // 2s
                self.isSettlingAfterJoin = false
            }
        }
    }
    
    func getJoinData(state: GinRummyV2GameState, localParticipantID: UUID) -> Data? {
        guard !state.seats.contains(localParticipantID),
              let openIndex = state.seats.firstIndex(of: Self.unclaimedSeat) else { return nil }

        var updatedSeats = state.seats
        updatedSeats[openIndex] = localParticipantID

        let isLobbyNowFull = !updatedSeats.contains(Self.unclaimedSeat)
        let nextSeatIndex = isLobbyNowFull ? updatedSeats.firstIndex(of: localParticipantID)! : state.currentSeatIndex

        // Carry forward known card-backs and write the joiner's into their slot.
        var updatedBacks = state.seatCardBacks ?? Array(repeating: "cardBackRed", count: state.seats.count)
        if updatedBacks.count < updatedSeats.count {
            updatedBacks.append(contentsOf: Array(repeating: "cardBackRed", count: updatedSeats.count - updatedBacks.count))
        }
        updatedBacks[openIndex] = CurrentTheme.shared.selectedName

        let updatedState = GinRummyV2GameState(
            sessionID: state.sessionID,
            deck: state.deck,
            discardPile: state.discardPile,
            seats: updatedSeats,
            hands: state.hands,
            currentSeatIndex: nextSeatIndex,
            turnNumber: state.turnNumber + 1,
            lastPlayerDrewFromDeck: false,
            lastPlayerIndexDrewTo: nil,
            lastPlayerIndexDiscardedFrom: nil,
            seatCardBacks: updatedBacks)

        return try? JSONEncoder().encode(updatedState)
    }

    // MARK: Send Game State
    func sendGameStateSwitch() {
        if deck.count <= 1 { reshuffleDiscardIntoDeck() }

        if is1v1 {
            sendLegacyGameState()
        } else {
            sendV2GameState()
        }
    }

    private func sendLegacyGameState() {
        let currentGameState = GinRummyGameState(
            sessionID: self.sessionID!,
            deck: self.deck,
            discardPile: self.discardPile,
            senderHand: self.playerHand,
            receiverHand: self.opponentHand,
            senderDrewFromDeck: self.opponentDrewFromDeck,
            indexSenderDrewTo: self.indexDrawnTo,
            indexSenderDiscardedFrom: self.indexDiscardedFrom,
            turnNumber: self.turnNumber + 1,
            senderCardBack: CurrentTheme.shared.selectedName,
            receiverCardBack: self.opponentCardBack, //carry the opponent's back so the receiver's hand renders correctly when they win on our turn (undercut)
            roundWinner: self.roundWinner,
            roundWinType: self.roundWinType
        )

        guard let stateData = try? JSONEncoder().encode(currentGameState) else {
            print("Error: Failed to encode GinRummyGameState into Data.")
            return
        }

        self.onTurnCompleted?(stateData, .ginRummy) //send data to MessagesViewController
    }

    private func sendV2GameState() {
        allHands[mySeatIndex] = playerHand //the only hand a turn changes: every other seat's is sent on as it came, never as the animation has it

        let nextSeat = (mySeatIndex + 1) % seats.count

        // Preserve other seats' card-backs, set our own slot to current selection.
        var outgoingBacks = seatCardBacks
        if outgoingBacks.count < seats.count {
            outgoingBacks.append(contentsOf: Array(repeating: "cardBackRed", count: seats.count - outgoingBacks.count))
        }
        if outgoingBacks.indices.contains(mySeatIndex) {
            outgoingBacks[mySeatIndex] = CurrentTheme.shared.selectedName
        }

        let currentGameState = GinRummyV2GameState(
            sessionID: self.sessionID!,
            deck: self.deck,
            discardPile: self.discardPile,
            seats: self.seats,
            hands: self.allHands,
            currentSeatIndex: nextSeat,
            turnNumber: self.turnNumber + 1,
            lastPlayerDrewFromDeck: self.opponentDrewFromDeck,
            lastPlayerIndexDrewTo: self.indexDrawnTo,
            lastPlayerIndexDiscardedFrom: self.indexDiscardedFrom,
            seatCardBacks: outgoingBacks
        )

        guard let stateData = try? JSONEncoder().encode(currentGameState) else {
            print("Error: Failed to encode GinRummyV2GameState into Data.")
            return
        }

        self.turnNumber += 1
        // Mark our seat as the one who just played so the deck immediately reflects the next player's back.
        self.seatCardBacks = outgoingBacks
        self.animatingOpponentSeat = mySeatIndex
        self.onTurnCompleted?(stateData, .ginRummy)
    }
}

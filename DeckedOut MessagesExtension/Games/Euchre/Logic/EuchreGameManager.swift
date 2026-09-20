//
//  EuchreGameManager.swift
//  DeckedOut
//

import Foundation
import UIKit

/// Progress through the local turn, saved so collapsing the extension doesn't lose it. Local only, never sent.
private struct EuchreMidTurnStash: Codable {
    let turnNumber: Int
    let decisions: [EuchreDecision]
    let seenStepCount: Int  // how many steps of this turn's queue (incoming replay + local steps) had already animated
}

// MARK: The Game Engine
/// Thin shell around `EuchreTable`: loads and sends payloads, owns the animation queue, and exposes display state.
/// The rules live entirely in the engine; this class never scores anything itself.
class EuchreManager: ObservableObject, GameEngine, GroupChatCapable {
    static let shared = EuchreManager()
    static let unclaimedSeat = UUID(uuidString: "00000000-0000-0000-0000-000000000000")!
    private static let placeholderTable = EuchreTable.newGame(seed: 0)

    /// One engine step waiting to be animated. The id pairs each animation with the exact step it animates, so a skip,
    /// a reload or a rebuilt view can never commit the wrong step.
    struct PendingStep: Identifiable, Equatable {
        let id: Int
        let step: EuchreStep
    }

    @Published var extensionWidth: CGFloat = 375
    @Published var sessionID: UUID? = nil
    @Published var turnNumber: Int = 0
    @Published var mySeat: Int? = nil //nil while watching a game without a seat
    var seats: [UUID] = []
    var localParticipantID: UUID? = nil
    var hasPerformedInitialLoad: Bool = false //stays local. this is just for the 0.5 delay in game view when you open a message
    let is1v1: Bool = false //Euchre always needs four players, so there is never a 1v1 game

    @Published var seatCardBacks: [String] = [] //parallel to `seats`; updated each turn

    // Multiplayer join flow
    @Published var isJoiningPhase: Bool = false
    @Published var isSettlingAfterJoin: Bool = false
    @Published var joinWasOverwritten: Bool = false
    var pendingJoinState: EuchreV2GameState? = nil

    // The game. Views render `displayTable`; `table` is authoritative and only MessagesViewController reads it.
    @Published private(set) var table: EuchreTable = EuchreManager.placeholderTable
    @Published private(set) var displayTable: EuchreTable = EuchreManager.placeholderTable
    @Published private(set) var pendingSteps: [PendingStep] = []
    @Published private(set) var stepsGeneration: Int = 0      // bumped on every append, replace, skip and reset
    @Published private(set) var stepsResetGeneration: Int = 0 // bumped only when the queue is replaced, skipped or reset: the view restarts its driver on these
    @Published var pendingAlone: Bool = false //the "Go alone" toggle on the bid bar; sent with the next call, then cleared
    @Published var pendingDiscard: Card? = nil //the card picked on the discard bar, not sent until confirmed
    @Published private(set) var requiresUpdate: Bool = false  // the payload came from a newer app version

    private var turnStartTable: EuchreTable? = nil
    private var turnDecisions: [EuchreDecision] = []
    private var nextStepID: Int = 0
    private var turnStepCount: Int = 0 //steps queued for the loaded turn: its replay plus the local steps
    private var hasRevealedGameEnd: Bool = false

    private init() {} // values are already initialized here ^

    // The View Controller will listen to these to know when to send the message
    var onTurnCompleted: ((Data, GameType) -> Void)?
    var onJoinCompleted: ((Data, GameType) -> Void)?

    enum TurnPhase {
        case animationPhase // Steps are still animating
        case biddingPhase   // Waiting for the user to pass or call trump (either round)
        case discardPhase   // Waiting for the dealer (the user) to discard after picking up the up-card
        case playPhase      // Waiting for the user to play a card to the trick
        case idlePhase      // Someone else's decision, or watching / joining / waiting for players
        case gameEndPhase   // The game is over and every step has been shown
    }

    var phase: TurnPhase {
        guard mySeat != nil else { return .idlePhase } // watchers never get input or a win screen
        if !pendingSteps.isEmpty { return .animationPhase }
        if displayTable.phase == .gameOver { return .gameEndPhase }
        // Bidding never opens while a seat is empty, even if the engine says it's the first seat's turn to bid.
        guard lobbyIsFull, !isJoiningPhase, !requiresUpdate, displayTable.actor == mySeat else { return .idlePhase }
        switch displayTable.phase {
        case .biddingRound1, .biddingRound2: return .biddingPhase
        case .dealerDiscard:                 return .discardPhase
        case .playing:                       return .playPhase
        case .gameOver:                      return .gameEndPhase
        }
    }

    var needsToJoin: Bool {
        guard isJoiningPhase, let lpID = localParticipantID else { return false }
        return !seats.contains(lpID)
    }

    var lobbyIsFull: Bool { !seats.contains(Self.unclaimedSeat) }
    var waitingForPlayers: Bool { !lobbyIsFull }

    // MARK: - Display state (views read only these)

    /// The seat the table is drawn from. Watchers are anchored on seat 0.
    var viewerSeat: Int { mySeat ?? 0 }
    var leftOpponentSeat: Int { (viewerSeat + 1) % 4 }
    var acrossOpponentSeat: Int { (viewerSeat + 2) % 4 }
    var rightOpponentSeat: Int { (viewerSeat + 3) % 4 }

    var myTeam: Int { viewerSeat % 2 }
    var partnerSeat: Int { (viewerSeat + 2) % 4 }

    var isDealer: Bool { displayTable.dealer == viewerSeat }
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
        return table.hands[seat].sorted { (suitOrder($0), strength($1)) < (suitOrder($1), strength($0)) }
    }

    var playableCardIDs: Set<Int> {
        guard phase == .playPhase else { return [] }
        return Set(displayTable.legalPlays(forSeat: viewerSeat).map(\.id))
    }

    var displayIsGameOver: Bool { phase == .gameEndPhase }
    var displayPlayerHasWon: Bool { displayIsGameOver && mySeat != nil && displayTable.winningTeam == myTeam }
    var displayOpponentHasWon: Bool { displayIsGameOver && !displayPlayerHasWon }

    /// Returns the card-back image name for a specific seat. The local player's own seat always shows their equipped back.
    func cardBack(forSeat seat: Int) -> String {
        if seat == mySeat { return CurrentTheme.shared.selectedName }
        return seatCardBacks.indices.contains(seat) ? seatCardBacks[seat] : "cardBackRed"
    }

    // MARK: - GameEngine (authoritative, for MessagesViewController's send-time captions only)

    var playerHand: [Card] {
        guard let seat = mySeat, table.hands.indices.contains(seat) else { return [] }
        return table.hands[seat]
    }
    var discardPile: [Card] { [] } //euchre has no discard pile
    var isGameOver: Bool { table.phase == .gameOver }
    var playerHasWon: Bool { mySeat != nil && table.winningTeam == myTeam }
    var opponentHasWon: Bool { isGameOver && !playerHasWon }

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
        guard phase == .playPhase, playableCardIDs.contains(card.id) else {
            HapticManager.instance.playErrorFeedback()
            return
        }
        perform(.play(card))
    }

    // MARK: - Step queue

    /// Called by the view once `pendingSteps.first` has visibly happened. Does nothing unless `id` is still first in line.
    func commitStep(id: Int) {
        guard let pending = pendingSteps.first, pending.id == id else { return }
        pendingSteps.removeFirst()
        displayTable = pending.step.after

        switch pending.step.event {
        case .played:
            SoundManager.instance.playCardSlap()
            HapticManager.instance.playCardSlap()
        case .newDeal:
            SoundManager.instance.playCardDeal()
        default:
            break
        }
        revealGameEndIfNeeded()
    }

    /// Jumps straight to the end of the queue with no per-step sounds.
    func skipPendingSteps() {
        guard let last = pendingSteps.last else { return }
        displayTable = last.step.after
        pendingSteps = []
        stepsGeneration += 1
        stepsResetGeneration += 1
        revealGameEndIfNeeded()
    }

    /// Plays the result once per load, when the finished game is actually on screen.
    func revealGameEndIfNeeded() {
        guard pendingSteps.isEmpty, displayTable.phase == .gameOver, !hasRevealedGameEnd else { return }
        hasRevealedGameEnd = true
        guard mySeat != nil else { return } //watchers get no result sound
        let didWin = displayTable.winningTeam == myTeam
        SoundManager.instance.playGameEnd(didWin: didWin)
        if didWin, let sessionID {
            WinTracker.shared.recordWinOnce(for: "Euchre", sessionID: sessionID)
            //E4a adds GameCenterManager.Achievement.firstWinEuchre and reports it here
        }
    }

    private func enqueue(_ steps: [EuchreStep]) {
        guard !steps.isEmpty else { return }
        pendingSteps += steps.map { step in
            nextStepID += 1
            return PendingStep(id: nextStepID, step: step)
        }
        turnStepCount += steps.count
        stepsGeneration += 1
    }

    private func replaceQueue(displaying start: EuchreTable, with steps: [EuchreStep]) {
        displayTable = start
        pendingSteps = steps.map { step in
            nextStepID += 1
            return PendingStep(id: nextStepID, step: step)
        }
        turnStepCount = steps.count
        stepsGeneration += 1
        stepsResetGeneration += 1
    }

    // MARK: - Turns

    private func perform(_ decision: EuchreDecision) {
        guard let seat = mySeat, lobbyIsFull else { return }
        var next = table
        guard let steps = try? next.apply(decision, by: seat) else {
            HapticManager.instance.playErrorFeedback()
            return
        }
        if turnStartTable == nil { turnStartTable = table }
        table = next
        turnDecisions.append(decision)
        enqueue(steps)

        // Send as soon as the turn passes rather than after the animation: conversation.send needs a recent touch,
        // and the user may close the extension mid-animation. A trick's winner leads the next one, so they keep acting.
        if next.actor != seat {
            sendGameState()
        } else {
            stashMidTurn()
        }
    }

    private func sendGameState() {
        guard let sessionID, let seat = mySeat else { return }
        var outgoingBacks = seatCardBacks
        if outgoingBacks.count < seats.count {
            outgoingBacks.append(contentsOf: Array(repeating: "cardBackRed", count: seats.count - outgoingBacks.count))
        }
        if outgoingBacks.indices.contains(seat) {
            outgoingBacks[seat] = CurrentTheme.shared.selectedName
        }
        let state = EuchreV2GameState(
            schemaVersion: EuchreV2GameState.currentSchemaVersion,
            sessionID: sessionID,
            turnNumber: turnNumber + 1,
            seats: seats,
            seatCardBacks: outgoingBacks,
            table: table,
            turnStartTable: turnStartTable,
            turnDecisions: turnDecisions,
            lastActorSeat: seat)
        guard let stateData = try? JSONEncoder().encode(state) else {
            print("Error: Failed to encode EuchreV2GameState into Data.")
            return
        }

        seatCardBacks = outgoingBacks
        turnNumber += 1
        turnStartTable = nil
        turnDecisions = []
        UserDefaults.standard.removeObject(forKey: stashKey(sessionID))
        UserDefaults.standard.set(stateData, forKey: lastSentKey(sessionID))

        // Deferred a tick, like Crazy 8s, so SwiftUI applies the queued steps before MVC can collapse the extension.
        Task { @MainActor [weak self] in
            self?.onTurnCompleted?(stateData, .euchre)
        }
    }

    // MARK: - Mid-turn stash

    private func stashKey(_ sessionID: UUID) -> String { "midTurn_\(sessionID.uuidString)" }
    private func lastSentKey(_ sessionID: UUID) -> String { "euchre_lastSent_\(sessionID.uuidString)" }

    private func stashMidTurn() {
        guard let sessionID, mySeat != nil else { return }
        let seenStepCount = max(0, turnStepCount - pendingSteps.count)
        guard !turnDecisions.isEmpty || seenStepCount > 0 else {
            UserDefaults.standard.removeObject(forKey: stashKey(sessionID))
            return
        }
        let stash = EuchreMidTurnStash(turnNumber: turnNumber, decisions: turnDecisions, seenStepCount: seenStepCount)
        if let encoded = try? JSONEncoder().encode(stash) {
            UserDefaults.standard.set(encoded, forKey: stashKey(sessionID))
        }
    }

    func saveMidTurnState(conversationID: String) {
        stashMidTurn()
    }

    func clearMidTurnState(conversationID: String) {
        guard let sID = sessionID else { return }
        UserDefaults.standard.removeObject(forKey: stashKey(sID))
    }

    /// Rebuilds the turn's queue (incoming replay, then the stashed decisions' steps) and resumes where the user left off.
    private func restoreMidTurnStash(replayStart: EuchreTable?, replaySteps: [EuchreStep]) {
        guard let sessionID, let seat = mySeat,
              let data = UserDefaults.standard.data(forKey: stashKey(sessionID)),
              let stash = try? JSONDecoder().decode(EuchreMidTurnStash.self, from: data) else { return }

        guard stash.turnNumber == turnNumber else {
            UserDefaults.standard.removeObject(forKey: stashKey(sessionID)) //stale: from an older turn
            return
        }

        var rebuilt = replaySteps
        if !stash.decisions.isEmpty, table.actor == seat {
            var next = table
            var applied: [EuchreDecision] = []
            var steps: [EuchreStep] = []
            for decision in stash.decisions {
                guard let more = try? next.apply(decision, by: seat) else { break }
                applied.append(decision)
                steps += more
            }
            if !applied.isEmpty {
                turnStartTable = table
                table = next
                turnDecisions = applied
                rebuilt += steps
            }
        }

        let start = replayStart ?? turnStartTable ?? table
        let seen = min(stash.seenStepCount, rebuilt.count)
        replaceQueue(displaying: seen == 0 ? start : rebuilt[seen - 1].after, with: Array(rebuilt.dropFirst(seen)))
        turnStepCount = rebuilt.count
    }

    // MARK: - Loading

    func loadState(from data: Data, isPlayersTurn: Bool, localParticipantID: UUID = UUID(), is1v1: Bool = false, conversationID: String, isExplicitChange: Bool = false) {
        guard let state = try? JSONDecoder().decode(EuchreV2GameState.self, from: data) else {
            print("Error: Failed to decode EuchreV2GameState from data.")
            resetToInit() //never leave another session's game on screen
            return
        }
        loadV2State(state: newestSent(state), localParticipantID: localParticipantID, isExplicitChange: isExplicitChange)
    }

    /// If this device already sent a later turn of the same game, open that instead of the older bubble,
    /// so reopening a stale message can't let the player replay a turn and fork the session.
    private func newestSent(_ state: EuchreV2GameState) -> EuchreV2GameState {
        guard let data = UserDefaults.standard.data(forKey: lastSentKey(state.sessionID)),
              let sent = try? JSONDecoder().decode(EuchreV2GameState.self, from: data),
              sent.turnNumber > state.turnNumber else { return state }
        return sent
    }

    private func loadV2State(state: EuchreV2GameState, localParticipantID: UUID, isExplicitChange: Bool) {
        let isInitialLoad = (self.sessionID == nil) //is the game manager currently empty? (user is on main menu and hasnt tapped a bubble yet)
        let isSameSession = (self.sessionID == state.sessionID) //is this the game we are already looking at?
        let isNewTurn = state.turnNumber > self.turnNumber //is it a newer turn than what we have in memory?
        let isConcurrentWinner = isSameSession &&
                                    (state.turnNumber == self.turnNumber) &&
                                    (state.seats.map { $0.uuidString }.joined() > self.seats.map { $0.uuidString }.joined())

        guard isExplicitChange || isInitialLoad || (isSameSession && isNewTurn) || isConcurrentWinner else {
            return
        }
        guard state.seats.count == 4 else {
            print("Error: Invalid EuchreV2GameState.")
            resetToInit()
            return
        }
        if isExplicitChange { resetToInit() }

        let seat = state.seats.firstIndex(of: localParticipantID)
        self.mySeat = seat
        self.localParticipantID = localParticipantID

        let joinRecord = "euchre_joined_\(state.sessionID.uuidString)"
        if seat == nil, UserDefaults.standard.data(forKey: joinRecord) != nil { //the user is missing from seats but we have a record of them joining
            if state.seats.contains(Self.unclaimedSeat) { //another player took the seat at the same moment: offer the join again
                self.pendingJoinState = state
                self.seats = state.seats
                self.turnNumber = state.turnNumber
                self.isJoiningPhase = true
                self.joinWasOverwritten = true
                return
            }
            UserDefaults.standard.removeObject(forKey: joinRecord) //the table filled without us: watch instead
        }

        let inPlace = isSameSession && !isExplicitChange
        let previousTable = table
        let wasAnimating = !pendingSteps.isEmpty

        self.sessionID = state.sessionID
        self.turnNumber = state.turnNumber
        self.seats = state.seats
        var incomingBacks = state.seatCardBacks ?? Array(repeating: "cardBackRed", count: state.seats.count)
        if incomingBacks.count < state.seats.count {
            incomingBacks.append(contentsOf: Array(repeating: "cardBackRed", count: state.seats.count - incomingBacks.count))
        }
        self.seatCardBacks = incomingBacks
        self.requiresUpdate = state.schemaVersion > EuchreV2GameState.currentSchemaVersion
        self.table = state.table
        self.turnStartTable = nil
        self.turnDecisions = []
        self.pendingAlone = false
        self.pendingDiscard = nil

        // Joining phase: unclaimed seats remain
        if state.seats.contains(Self.unclaimedSeat) {
            self.isJoiningPhase = true
            self.pendingJoinState = state
            let emptySeatCount = state.seats.filter { $0 == Self.unclaimedSeat }.count
            if seat == nil && emptySeatCount == 1 { // exactly one seat left: take it silently; the first move announces it
                Task { @MainActor in
                    self.joinGame(shouldBroadcast: false)
                }
                return
            }
            replaceQueue(displaying: table, with: [])
            return
        }

        // The game has started!
        self.isJoiningPhase = false
        self.pendingJoinState = nil

        // Everyone but the actor replays the turn: the next player and the watchers alike.
        var replayStart: EuchreTable? = nil
        var replaySteps: [EuchreStep] = []
        if let actor = state.lastActorSeat, actor != seat, let start = state.turnStartTable,
           let steps = EuchreTable.replay(from: start, decisions: state.turnDecisions, by: actor, expecting: state.table),
           !steps.isEmpty {
            replayStart = start
            replaySteps = steps
        }
        presentTurn(start: replayStart, steps: replaySteps, continuesShownTurn: inPlace && wasAnimating && replayStart == previousTable)

        if seat != nil {
            restoreMidTurnStash(replayStart: replayStart, replaySteps: replaySteps)
        }
    }

    /// Queues the loaded turn's replay. A turn that picks up exactly where the one on screen ends is appended behind it.
    private func presentTurn(start: EuchreTable?, steps: [EuchreStep], continuesShownTurn: Bool) {
        guard let start, !steps.isEmpty else {
            replaceQueue(displaying: table, with: []) //nothing to animate (or the replay didn't match): show the table as sent
            return
        }
        if continuesShownTurn {
            enqueue(steps)
            turnStepCount = steps.count
        } else {
            replaceQueue(displaying: start, with: steps)
        }
    }

    private func resetToInit() {
        self.sessionID = nil
        self.turnNumber = 0
        self.seats = []
        self.mySeat = nil
        self.localParticipantID = nil
        self.seatCardBacks = []
        self.isJoiningPhase = false
        self.isSettlingAfterJoin = false
        self.joinWasOverwritten = false
        self.pendingJoinState = nil
        self.table = Self.placeholderTable
        self.displayTable = Self.placeholderTable
        self.pendingSteps = []
        self.stepsGeneration += 1
        self.stepsResetGeneration += 1
        self.turnStartTable = nil
        self.turnDecisions = []
        self.turnStepCount = 0
        self.pendingAlone = false
        self.pendingDiscard = nil
        self.requiresUpdate = false
        self.hasPerformedInitialLoad = false
        self.hasRevealedGameEnd = false
    }

    // MARK: - Creating and joining

    /// Always a four-seat lobby, however many people are in the conversation: the creator takes seat 0 and everyone
    /// else (or nobody yet, in a 1v1 chat) claims a seat by joining. Bidding stays closed until every seat is taken.
    func createNewGameState(seats: [UUID]) -> Data? {
        guard let creator = seats.first else { return nil }
        let seed = UInt64.random(in: 0..<(1 << 53)) //JSON-number safe
        var initialBacks = Array(repeating: "cardBackRed", count: 4)
        initialBacks[0] = CurrentTheme.shared.selectedName

        let initialState = EuchreV2GameState(
            schemaVersion: EuchreV2GameState.currentSchemaVersion,
            sessionID: UUID(),
            turnNumber: 0,
            seats: [creator] + Array(repeating: Self.unclaimedSeat, count: 3),
            seatCardBacks: initialBacks,
            table: .newGame(seed: seed),
            turnStartTable: nil,
            turnDecisions: [],
            lastActorSeat: nil)
        return try? JSONEncoder().encode(initialState)
    }

    func joinGame(shouldBroadcast: Bool = true) {
        guard let state = pendingJoinState,
              let lpID = localParticipantID,
              let joinData = getJoinData(state: state, localParticipantID: lpID) else { return }

        joinWasOverwritten = false
        pendingJoinState = nil
        UserDefaults.standard.set(joinData, forKey: "euchre_joined_\(state.sessionID.uuidString)")
        loadState(from: joinData, isPlayersTurn: false, localParticipantID: lpID, is1v1: false, conversationID: "")
        if shouldBroadcast {
            onJoinCompleted?(joinData, .euchre)
        }

        if isJoiningPhase {
            isSettlingAfterJoin = true
            Task { @MainActor in
                try? await Task.sleep(nanoseconds: 2_000_000_000) // 2s
                self.isSettlingAfterJoin = false
            }
        }
    }

    func getJoinData(state: EuchreV2GameState, localParticipantID: UUID) -> Data? {
        guard !state.seats.contains(localParticipantID),
              let openIndex = state.seats.firstIndex(of: Self.unclaimedSeat) else { return nil }

        var updatedSeats = state.seats
        updatedSeats[openIndex] = localParticipantID

        var updatedBacks = state.seatCardBacks ?? Array(repeating: "cardBackRed", count: state.seats.count)
        if updatedBacks.count < updatedSeats.count {
            updatedBacks.append(contentsOf: Array(repeating: "cardBackRed", count: updatedSeats.count - updatedBacks.count))
        }
        updatedBacks[openIndex] = CurrentTheme.shared.selectedName

        // No decision is made by joining: once the last seat fills, the engine's own actor (left of the dealer) bids first.
        let updatedState = EuchreV2GameState(
            schemaVersion: EuchreV2GameState.currentSchemaVersion,
            sessionID: state.sessionID,
            turnNumber: state.turnNumber + 1,
            seats: updatedSeats,
            seatCardBacks: updatedBacks,
            table: state.table,
            turnStartTable: nil,
            turnDecisions: [],
            lastActorSeat: nil)

        return try? JSONEncoder().encode(updatedState)
    }
}

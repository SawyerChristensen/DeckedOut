//
//  IdiotGameManager.swift
//  DeckedOut
//

import Foundation
import UIKit

/// Progress through the local turn, saved so collapsing the extension doesn't lose it. Local only, never sent.
private struct IdiotMidTurnStash: Codable {
    let turnNumber: Int
    let decisions: [IdiotDecision]
    let seenStepCount: Int  // how many steps of this turn's queue (incoming replay + local steps) had already animated
}

// MARK: The Game Engine
/// Thin shell around `IdiotTable`: loads and sends payloads, owns the animation queue, and exposes display state.
/// The rules live entirely in the engine; this class never decides legality itself.
class IdiotManager: ObservableObject, GameEngine, GroupChatCapable {
    static let shared = IdiotManager()
    static let unclaimedSeat = UUID(uuidString: "00000000-0000-0000-0000-000000000000")!
    private static let placeholderTable = IdiotTable.newGame(playerCount: 2, seed: 0)

    /// One engine step waiting to be animated. The id pairs each animation with the exact step it animates, so a skip,
    /// a reload or a rebuilt view can never commit the wrong step.
    struct PendingStep: Identifiable, Equatable {
        let id: Int
        let step: IdiotStep
    }

    @Published var extensionWidth: CGFloat = 375
    @Published var sessionID: UUID? = nil
    @Published var turnNumber: Int = 0
    @Published var mySeat: Int? = nil //nil while watching a game without a seat
    var seats: [UUID] = []
    var localParticipantID: UUID? = nil
    var hasPerformedInitialLoad: Bool = false //stays local. this is just for the 0.5 delay in game view when you open a message
    let is1v1: Bool = false //Idiot is always a lobby (2-5 seats, even in a 1v1 chat), so it never uses the 1v1 path

    @Published var seatCardBacks: [String] = [] //parallel to `seats`; updated each turn

    // Multiplayer join flow
    @Published var isJoiningPhase: Bool = false
    @Published var isSettlingAfterJoin: Bool = false
    @Published var joinWasOverwritten: Bool = false
    var pendingJoinState: IdiotV2GameState? = nil

    // The game. Views render `displayTable`; `table` is authoritative and only MessagesViewController reads it.
    @Published private(set) var table: IdiotTable = IdiotManager.placeholderTable
    @Published private(set) var displayTable: IdiotTable = IdiotManager.placeholderTable
    @Published private(set) var pendingSteps: [PendingStep] = []
    @Published private(set) var stepsGeneration: Int = 0      // bumped on every append, replace, skip and reset
    @Published private(set) var stepsResetGeneration: Int = 0 // bumped only when the queue is replaced, skipped or reset: the view restarts its driver on these
    @Published var selectedCards: [Card] = [] //the raised same-rank cards in the play zone, not played until confirmed. Local only
    @Published var pendingSwapHand: Card? = nil //the hand card picked in the swap phase, waiting for a face-up partner. Local only
    @Published private(set) var requiresUpdate: Bool = false  // the payload came from a newer app version

    private var turnStartTable: IdiotTable? = nil
    private var turnDecisions: [IdiotDecision] = []
    private var nextStepID: Int = 0
    private var turnStepCount: Int = 0 //steps queued for the loaded turn: its replay plus the local steps
    private var hasRevealedGameEnd: Bool = false

    private init() {} // values are already initialized here ^

    // The View Controller will listen to these to know when to send the message
    var onTurnCompleted: ((Data, GameType) -> Void)?
    var onJoinCompleted: ((Data, GameType) -> Void)?

    enum TurnPhase {
        case animationPhase // Steps are still animating
        case swapPhase      // The viewer's turn to swap hand and face-up cards, then say Ready
        case playPhase      // The viewer's turn to play (from hand, face-up or blind) or pick up the pile
        case idlePhase      // Someone else's decision, or watching / joining / waiting for players
        case gameEndPhase   // The game is over and every step has been shown
    }

    var phase: TurnPhase {
        guard mySeat != nil else { return .idlePhase } // watchers never get input or a win screen
        if !pendingSteps.isEmpty { return .animationPhase }
        if displayTable.phase == .gameOver { return .gameEndPhase }
        // Play never opens while a seat is empty, even if the engine says it's the first seat's turn to swap.
        guard lobbyIsFull, !isJoiningPhase, !requiresUpdate, displayTable.actor == mySeat else { return .idlePhase }
        return displayTable.phase == .swapping ? .swapPhase : .playPhase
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
    var playerCount: Int { displayTable.playerCount }

    /// The other seats in table order, clockwise from the viewer (1-4 of them).
    var opponentSeats: [Int] { (1..<max(playerCount, 1)).map { (viewerSeat + $0) % playerCount } }

    /// The group of cards the viewer plays from right now (nil once out).
    var viewerZone: IdiotZone? { displayTable.zoneInPlay(forSeat: viewerSeat) }

    /// Always shown sorted: rank low to high with Ace high and the 2s and 10s where their rank falls, then suit.
    var displayedPlayerHand: [Card] {
        guard let seat = mySeat, displayTable.hands.indices.contains(seat) else { return [] }
        return displayTable.hands[seat].sorted { (idiotStrength($0.rank), $0.suit.rawValue) < (idiotStrength($1.rank), $1.suit.rawValue) }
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

    /// The rules the loaded game plays by, from its payload, so every seat sees the same name and rules whatever its region.
    var variant: IdiotVariant { table.rules }

    var displayIsGameOver: Bool { phase == .gameEndPhase }
    /// Everyone but the Idiot counts as a winner for tracking; the win screen shows the placings.
    var displayPlayerHasWon: Bool { displayIsGameOver && mySeat != nil && displayTable.idiotSeat != mySeat }
    var displayOpponentHasWon: Bool { displayIsGameOver && mySeat != nil && displayTable.idiotSeat == mySeat }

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
    var discardPile: [Card] { [] } //the pile is a stack to beat, not a discard: keeps the generic summary caption
    var isGameOver: Bool { table.phase == .gameOver }
    var playerHasWon: Bool { isGameOver && mySeat != nil && table.idiotSeat != mySeat } //not the Idiot
    var opponentHasWon: Bool { isGameOver && mySeat != nil && table.idiotSeat == mySeat } //the viewer is the Idiot

    // MARK: - Player actions

    /// A tap on one of the viewer's cards. Swap phase: a hand card is picked, then a face-up card completes the swap.
    /// Play phase: raises a legal card, adds a same-rank card to the raise, or (on a raised card) plays the raise.
    func tap(_ card: Card, zone: IdiotZone) {
        switch phase {
        case .swapPhase:
            switch zone {
            case .hand:
                pendingSwapHand = pendingSwapHand == card ? nil : card
                HapticManager.instance.playCardReorder()
            case .faceUp:
                guard let hand = pendingSwapHand else {
                    HapticManager.instance.playErrorFeedback()
                    return
                }
                pendingSwapHand = nil
                perform(.swap(hand: hand, up: card))
            case .faceDown:
                HapticManager.instance.playErrorFeedback()
            }
        case .playPhase:
            guard zone == viewerZone, zone != .faceDown, legalCardIDs.contains(card.id) else {
                HapticManager.instance.playErrorFeedback()
                return
            }
            if selectedCards.contains(card) {
                confirmSelection()
            } else if let raised = selectedCards.first, raised.rank == card.rank {
                selectedCards.append(card)
                HapticManager.instance.playCardReorder()
            } else {
                selectedCards = [card]
                HapticManager.instance.playCardReorder()
            }
        default:
            HapticManager.instance.playErrorFeedback()
        }
    }

    func confirmSelection() {
        guard phase == .playPhase, !selectedCards.isEmpty else {
            HapticManager.instance.playErrorFeedback()
            return
        }
        let cards = selectedCards
        selectedCards = []
        perform(.play(cards))
    }

    func playBlind(index: Int) {
        guard canPlayBlind, displayTable.faceDown[viewerSeat].indices.contains(index), displayTable.faceDown[viewerSeat][index] != nil else {
            HapticManager.instance.playErrorFeedback()
            return
        }
        selectedCards = []
        perform(.playBlind(index: index))
    }

    func pickUp() {
        guard canPickUp else {
            HapticManager.instance.playErrorFeedback()
            return
        }
        selectedCards = []
        perform(.pickUp)
    }

    func ready() {
        guard phase == .swapPhase else {
            HapticManager.instance.playErrorFeedback()
            return
        }
        pendingSwapHand = nil
        perform(.ready)
    }

    // MARK: - Step queue

    /// Called by the view once `pendingSteps.first` has visibly happened. Does nothing unless `id` is still first in line.
    func commitStep(id: Int) {
        guard let pending = pendingSteps.first, pending.id == id else { return }
        pendingSteps.removeFirst()
        displayTable = pending.step.after

        switch pending.step.event {
        case .played, .blindFlipped:
            SoundManager.instance.playCardSlap()
            HapticManager.instance.playCardSlap()
        case .drew, .pickedUp, .burned, .turnedUp:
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
        let didWin = displayTable.idiotSeat != mySeat //everyone but the Idiot counts as a win
        SoundManager.instance.playGameEnd(didWin: didWin)
        if didWin, let sessionID {
            WinTracker.shared.recordWinOnce(for: "Idiot", sessionID: sessionID)
            GameCenterManager.shared.reportWin(firstWin: .firstWinIdiot)
        }
    }

    private func enqueue(_ steps: [IdiotStep]) {
        guard !steps.isEmpty else { return }
        pendingSteps += steps.map { step in
            nextStepID += 1
            return PendingStep(id: nextStepID, step: step)
        }
        turnStepCount += steps.count
        stepsGeneration += 1
    }

    private func replaceQueue(displaying start: IdiotTable, with steps: [IdiotStep]) {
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

    private func perform(_ decision: IdiotDecision) {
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
        // and the user may close the extension mid-animation. Swaps and a burn's replay keep the same seat acting.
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
        let state = IdiotV2GameState(
            schemaVersion: IdiotV2GameState.currentSchemaVersion,
            sessionID: sessionID,
            turnNumber: turnNumber + 1,
            seats: seats,
            seatCardBacks: outgoingBacks,
            table: table,
            turnStartTable: turnStartTable,
            turnDecisions: turnDecisions,
            lastActorSeat: seat)
        guard let stateData = try? JSONEncoder().encode(state) else {
            print("Error: Failed to encode IdiotV2GameState into Data.")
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
            self?.onTurnCompleted?(stateData, .idiot)
        }
    }

    // MARK: - Mid-turn stash

    private func stashKey(_ sessionID: UUID) -> String { "midTurn_\(sessionID.uuidString)" }
    private func lastSentKey(_ sessionID: UUID) -> String { "idiot_lastSent_\(sessionID.uuidString)" }

    private func stashMidTurn() {
        guard let sessionID, mySeat != nil else { return }
        let seenStepCount = max(0, turnStepCount - pendingSteps.count)
        guard !turnDecisions.isEmpty || seenStepCount > 0 else {
            UserDefaults.standard.removeObject(forKey: stashKey(sessionID))
            return
        }
        let stash = IdiotMidTurnStash(turnNumber: turnNumber, decisions: turnDecisions, seenStepCount: seenStepCount)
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
    private func restoreMidTurnStash(replayStart: IdiotTable?, replaySteps: [IdiotStep]) {
        guard let sessionID, let seat = mySeat,
              let data = UserDefaults.standard.data(forKey: stashKey(sessionID)),
              let stash = try? JSONDecoder().decode(IdiotMidTurnStash.self, from: data) else { return }

        guard stash.turnNumber == turnNumber else {
            UserDefaults.standard.removeObject(forKey: stashKey(sessionID)) //stale: from an older turn
            return
        }

        var rebuilt = replaySteps
        if !stash.decisions.isEmpty, table.actor == seat {
            var next = table
            var applied: [IdiotDecision] = []
            var steps: [IdiotStep] = []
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
        guard let state = try? JSONDecoder().decode(IdiotV2GameState.self, from: data) else {
            print("Error: Failed to decode IdiotV2GameState from data.")
            resetToInit() //never leave another session's game on screen
            return
        }
        loadV2State(state: newestSent(state), localParticipantID: localParticipantID, isExplicitChange: isExplicitChange)
    }

    /// If this device already sent a later turn of the same game, open that instead of the older bubble,
    /// so reopening a stale message can't let the player replay a turn and fork the session.
    private func newestSent(_ state: IdiotV2GameState) -> IdiotV2GameState {
        guard let data = UserDefaults.standard.data(forKey: lastSentKey(state.sessionID)),
              let sent = try? JSONDecoder().decode(IdiotV2GameState.self, from: data),
              sent.turnNumber > state.turnNumber else { return state }
        return sent
    }

    private func loadV2State(state: IdiotV2GameState, localParticipantID: UUID, isExplicitChange: Bool) {
        let isInitialLoad = (self.sessionID == nil) //is the game manager currently empty? (user is on main menu and hasnt tapped a bubble yet)
        let isSameSession = (self.sessionID == state.sessionID) //is this the game we are already looking at?
        let isNewTurn = state.turnNumber > self.turnNumber //is it a newer turn than what we have in memory?
        let isConcurrentWinner = isSameSession &&
                                    (state.turnNumber == self.turnNumber) &&
                                    (state.seats.map { $0.uuidString }.joined() > self.seats.map { $0.uuidString }.joined())

        guard isExplicitChange || isInitialLoad || (isSameSession && isNewTurn) || isConcurrentWinner else {
            return
        }
        guard (2...5).contains(state.seats.count), state.table.playerCount == state.seats.count else {
            print("Error: Invalid IdiotV2GameState.")
            resetToInit()
            return
        }
        if isExplicitChange { resetToInit() }

        let seat = state.seats.firstIndex(of: localParticipantID)
        self.mySeat = seat
        self.localParticipantID = localParticipantID

        let joinRecord = "idiot_joined_\(state.sessionID.uuidString)"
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
        self.requiresUpdate = state.schemaVersion > IdiotV2GameState.currentSchemaVersion
        self.table = state.table
        self.turnStartTable = nil
        self.turnDecisions = []
        self.selectedCards = []
        self.pendingSwapHand = nil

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
        var replayStart: IdiotTable? = nil
        var replaySteps: [IdiotStep] = []
        if let actor = state.lastActorSeat, actor != seat, let start = state.turnStartTable,
           let steps = IdiotTable.replay(from: start, decisions: state.turnDecisions, by: actor, expecting: state.table),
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
    private func presentTurn(start: IdiotTable?, steps: [IdiotStep], continuesShownTurn: Bool) {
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
        self.selectedCards = []
        self.pendingSwapHand = nil
        self.requiresUpdate = false
        self.hasPerformedInitialLoad = false
        self.hasRevealedGameEnd = false
    }

    // MARK: - Creating and joining

    /// Always a lobby of two to five seats, sized by the conversation: the creator takes seat 0 and everyone else
    /// claims a seat by joining. Swapping stays closed until every seat is taken. The creator's region picks the rules
    /// (Vändtia in Sweden), and the table carries them to every seat.
    func createNewGameState(seats: [UUID]) -> Data? {
        guard let creator = seats.first else { return nil }
        let count = min(max(seats.count, 2), 5)
        let seed = UInt64.random(in: 0..<(1 << 53)) //JSON-number safe
        var initialBacks = Array(repeating: "cardBackRed", count: count)
        initialBacks[0] = CurrentTheme.shared.selectedName

        let initialState = IdiotV2GameState(
            schemaVersion: IdiotV2GameState.currentSchemaVersion,
            sessionID: UUID(),
            turnNumber: 0,
            seats: [creator] + Array(repeating: Self.unclaimedSeat, count: count - 1),
            seatCardBacks: initialBacks,
            table: .newGame(playerCount: count, seed: seed, variant: IdiotVariant.forCurrentRegion()),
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
        UserDefaults.standard.set(joinData, forKey: "idiot_joined_\(state.sessionID.uuidString)")
        loadState(from: joinData, isPlayersTurn: false, localParticipantID: lpID, is1v1: false, conversationID: "")
        if shouldBroadcast {
            onJoinCompleted?(joinData, .idiot)
        }

        if isJoiningPhase {
            isSettlingAfterJoin = true
            Task { @MainActor in
                try? await Task.sleep(nanoseconds: 2_000_000_000) // 2s
                self.isSettlingAfterJoin = false
            }
        }
    }

    func getJoinData(state: IdiotV2GameState, localParticipantID: UUID) -> Data? {
        guard !state.seats.contains(localParticipantID),
              let openIndex = state.seats.firstIndex(of: Self.unclaimedSeat) else { return nil }

        var updatedSeats = state.seats
        updatedSeats[openIndex] = localParticipantID

        var updatedBacks = state.seatCardBacks ?? Array(repeating: "cardBackRed", count: state.seats.count)
        if updatedBacks.count < updatedSeats.count {
            updatedBacks.append(contentsOf: Array(repeating: "cardBackRed", count: updatedSeats.count - updatedBacks.count))
        }
        updatedBacks[openIndex] = CurrentTheme.shared.selectedName

        // No decision is made by joining: once the last seat fills, the engine's own actor (seat 0) swaps first.
        let updatedState = IdiotV2GameState(
            schemaVersion: IdiotV2GameState.currentSchemaVersion,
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

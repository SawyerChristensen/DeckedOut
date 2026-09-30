//
//  YanivGameManager.swift
//  DeckedOut
//

import Foundation
import UIKit

/// Progress through the local turn, saved so collapsing the extension doesn't lose it. Local only, never sent.
private struct YanivMidTurnStash: Codable {
    let turnNumber: Int
    let decisions: [YanivDecision]
    let seenStepCount: Int  // how many steps of this turn's queue (incoming replay + local steps) had already animated
}

// MARK: The Game Engine
/// Thin shell around `YanivTable`: loads and sends payloads, owns the animation queue, and exposes display state.
/// The rules live entirely in the engine; this class never decides legality itself.
class YanivManager: ObservableObject, GameEngine, GroupChatCapable {
    static let shared = YanivManager()
    static let unclaimedSeat = UUID(uuidString: "00000000-0000-0000-0000-000000000000")!
    private static let placeholderTable = YanivTable.newGame(playerCount: 2, seed: 0)

    /// One engine step waiting to be animated. The id pairs each animation with the exact step it animates, so a
    /// skip, a reload or a rebuilt view can never commit the wrong step.
    struct PendingStep: Identifiable, Equatable {
        let id: Int
        let step: YanivStep
    }

    @Published var extensionWidth: CGFloat = 375
    @Published var sessionID: UUID? = nil
    @Published var turnNumber: Int = 0
    @Published var mySeat: Int? = nil //nil while watching a game without a seat
    var seats: [UUID] = []
    var localParticipantID: UUID? = nil
    var hasPerformedInitialLoad: Bool = false //stays local. this is just for the 0.5 delay in game view when you open a message
    let is1v1: Bool = false //Yaniv is always a lobby (2-5 seats, even in a 1v1 chat), so it never uses the 1v1 path

    @Published var seatCardBacks: [String] = [] //parallel to `seats`; updated each turn

    // Multiplayer join flow
    @Published var isJoiningPhase: Bool = false
    @Published var isSettlingAfterJoin: Bool = false
    @Published var joinWasOverwritten: Bool = false
    var pendingJoinState: YanivV2GameState? = nil

    // The game. Views render `displayTable`; `table` is authoritative and only MessagesViewController reads it.
    @Published private(set) var table: YanivTable = YanivManager.placeholderTable
    @Published private(set) var displayTable: YanivTable = YanivManager.placeholderTable
    @Published private(set) var pendingSteps: [PendingStep] = []
    @Published private(set) var stepsGeneration: Int = 0      // bumped on every append, replace, skip and reset
    @Published private(set) var stepsResetGeneration: Int = 0 // bumped only when the queue is replaced, skipped or reset: the view restarts its driver on these
    @Published var selectedCardIDs: [Int] = [] //the combo being built for this turn's discard, in tap order. Local only
    @Published var pendingSource: YanivDrawSource? = nil //the chosen draw source, once a valid combo is selected. Local only
    @Published private(set) var requiresUpdate: Bool = false  // the payload came from a newer app version

    private var turnStartTable: YanivTable? = nil
    private var turnDecisions: [YanivDecision] = []
    private var nextStepID: Int = 0
    private var turnStepCount: Int = 0 //steps queued for the loaded turn: its replay plus the local steps
    private var hasRevealedGameEnd: Bool = false

    private init() {} // values are already initialized here ^

    // The View Controller will listen to these to know when to send the message
    var onTurnCompleted: ((Data, GameType) -> Void)?
    var onJoinCompleted: ((Data, GameType) -> Void)?

    enum TurnPhase {
        case animationPhase // Steps are still animating
        case playPhase      // The viewer's turn to discard-and-draw or call Yaniv
        case idlePhase      // Someone else's decision, or watching / joining / waiting for players
        case gameEndPhase   // The game is over and every step has been shown
    }

    var phase: TurnPhase {
        guard mySeat != nil else { return .idlePhase } // watchers never get input or a win screen
        if !pendingSteps.isEmpty { return .animationPhase }
        if displayTable.phase == .gameOver { return .gameEndPhase }
        // Play never opens while a seat is empty, even if the engine says it's the first seat's turn.
        guard lobbyIsFull, !isJoiningPhase, !requiresUpdate, displayTable.actor == mySeat else { return .idlePhase }
        return .playPhase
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

    /// The other seats in table order, clockwise from the viewer (1-4 of them). Fixed layout: an eliminated
    /// seat's plate stays in this list, just dimmed (SPEC §0), rather than being removed.
    var opponentSeats: [Int] { (1..<max(playerCount, 1)).map { (viewerSeat + $0) % playerCount } }
    var activeOpponentSeats: [Int] { opponentSeats.filter { displayTable.activeSeats[$0] } }
    var eliminatedOpponentSeats: [Int] { opponentSeats.filter { !displayTable.activeSeats[$0] } }

    /// Always shown sorted: suit then rank, jokers last. Fixed sort, no manual reordering.
    var displayedHand: [YanivCard] {
        guard let seat = mySeat, displayTable.hands.indices.contains(seat) else { return [] }
        return displayTable.hands[seat].sorted {
            let lhs = $0.card, rhs = $1.card
            return (lhs == nil ? 1 : 0, lhs?.suit.rawValue ?? 0, lhs?.rank.rawValue ?? 0) < (rhs == nil ? 1 : 0, rhs?.suit.rawValue ?? 0, rhs?.rank.rawValue ?? 0)
        }
    }

    /// The viewer's currently-selected combo, in the order tapped (a run/set's "fixed order" for pickup purposes).
    var selectedCards: [YanivCard] {
        guard let seat = mySeat, displayTable.hands.indices.contains(seat) else { return [] }
        let hand = displayTable.hands[seat]
        return selectedCardIDs.compactMap { id in hand.first { $0.id == id } }
    }

    var isSelectionValidCombo: Bool { YanivTable.isValidCombo(selectedCards) }

    /// Which of first/last the current `lastPlay` actually offers as distinct pickups (SPEC §3.2: a single-card
    /// play only offers one distinct choice even though both cases exist).
    var pickupChoices: (first: YanivCard?, last: YanivCard?) {
        let play = displayTable.lastPlay
        guard let first = play.first, let last = play.last else { return (nil, nil) }
        return first.id == last.id ? (first, nil) : (first, last)
    }

    var myHandValue: Int {
        guard let seat = mySeat else { return 0 }
        return displayTable.handValue(forSeat: seat)
    }

    var canCallYanivForViewer: Bool {
        guard phase == .playPhase, let seat = mySeat else { return false }
        return displayTable.canCallYaniv(forSeat: seat)
    }

    var displayIsGameOver: Bool { phase == .gameEndPhase }
    var displayPlayerHasWon: Bool { displayIsGameOver && mySeat != nil && displayTable.winningSeat == mySeat }
    /// The catch-all: someone else won, or (the rare no-winner edge case) nobody did — either way the viewer didn't.
    var displayOpponentHasWon: Bool { displayIsGameOver && mySeat != nil && displayTable.winningSeat != mySeat }

    /// Returns the card-back image name for a specific seat. The local player's own seat always shows their equipped back.
    func cardBack(forSeat seat: Int) -> String {
        if seat == mySeat { return CurrentTheme.shared.selectedName }
        return seatCardBacks.indices.contains(seat) ? seatCardBacks[seat] : "cardBackRed"
    }

    // MARK: - GameEngine (authoritative, for MessagesViewController's send-time captions only)

    // `GameEngine` types these `[Card]`; `YanivCard` isn't `Card` (jokers have no `Card` equivalent), and nothing
    // outside Games/Yaniv reads either property (confirmed by grep), so both stay empty — the same workaround as
    // `YanivV2GameState`'s protocol conformance. An empty `discardPile` also keeps MVC's generic "Discarded X of Y"
    // fallback off, same as Idiot/Scopa/Whot.
    var playerHand: [Card] { [] }
    var discardPile: [Card] { [] }
    var isGameOver: Bool { table.phase == .gameOver }
    var playerHasWon: Bool { isGameOver && mySeat != nil && table.winningSeat == mySeat }
    var opponentHasWon: Bool { isGameOver && mySeat != nil && table.winningSeat != mySeat }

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
        HapticManager.instance.playCardReorder()
    }

    func chooseDrawSource(_ source: YanivDrawSource) {
        guard phase == .playPhase, isSelectionValidCombo else {
            HapticManager.instance.playErrorFeedback()
            return
        }
        pendingSource = source
    }

    func confirmDiscard() {
        guard phase == .playPhase, isSelectionValidCombo, let source = pendingSource else {
            HapticManager.instance.playErrorFeedback()
            return
        }
        let discard = selectedCards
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

    // MARK: - Step queue

    /// Called by the view once `pendingSteps.first` has visibly happened. Does nothing unless `id` is still first in line.
    func commitStep(id: Int) {
        guard let pending = pendingSteps.first, pending.id == id else { return }
        pendingSteps.removeFirst()
        displayTable = pending.step.after

        switch pending.step.event {
        case .discarded:
            SoundManager.instance.playCardSlap()
            HapticManager.instance.playCardSlap()
        case .roundBegan, .drew, .stockReshuffled:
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
        let didWin = displayPlayerHasWon
        SoundManager.instance.playGameEnd(didWin: didWin)
        if didWin, let sessionID {
            WinTracker.shared.recordWinOnce(for: "Yaniv", sessionID: sessionID)
            // GameCenterManager.shared.reportWin(firstWin: .firstWinYaniv) — wired at Y4a once the achievement case exists
        }
    }

    private func enqueue(_ steps: [YanivStep]) {
        guard !steps.isEmpty else { return }
        pendingSteps += steps.map { step in
            nextStepID += 1
            return PendingStep(id: nextStepID, step: step)
        }
        turnStepCount += steps.count
        stepsGeneration += 1
    }

    private func replaceQueue(displaying start: YanivTable, with steps: [YanivStep]) {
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

    private func perform(_ decision: YanivDecision) {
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
        // and the user may close the extension mid-animation. A Yaniv call always changes the actor.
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
        let state = YanivV2GameState(
            schemaVersion: YanivV2GameState.currentSchemaVersion,
            sessionID: sessionID,
            turnNumber: turnNumber + 1,
            seats: seats,
            seatCardBacks: outgoingBacks,
            table: table,
            turnStartTable: turnStartTable,
            turnDecisions: turnDecisions,
            lastActorSeat: seat)
        guard let stateData = try? JSONEncoder().encode(state) else {
            print("Error: Failed to encode YanivV2GameState into Data.")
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
            self?.onTurnCompleted?(stateData, .yaniv)
        }
    }

    // MARK: - Mid-turn stash

    private func stashKey(_ sessionID: UUID) -> String { "midTurn_\(sessionID.uuidString)" }
    private func lastSentKey(_ sessionID: UUID) -> String { "yaniv_lastSent_\(sessionID.uuidString)" }

    private func stashMidTurn() {
        guard let sessionID, mySeat != nil else { return }
        let seenStepCount = max(0, turnStepCount - pendingSteps.count)
        guard !turnDecisions.isEmpty || seenStepCount > 0 else {
            UserDefaults.standard.removeObject(forKey: stashKey(sessionID))
            return
        }
        let stash = YanivMidTurnStash(turnNumber: turnNumber, decisions: turnDecisions, seenStepCount: seenStepCount)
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
    private func restoreMidTurnStash(replayStart: YanivTable?, replaySteps: [YanivStep]) {
        guard let sessionID, let seat = mySeat,
              let data = UserDefaults.standard.data(forKey: stashKey(sessionID)),
              let stash = try? JSONDecoder().decode(YanivMidTurnStash.self, from: data) else { return }

        guard stash.turnNumber == turnNumber else {
            UserDefaults.standard.removeObject(forKey: stashKey(sessionID)) //stale: from an older turn
            return
        }

        var rebuilt = replaySteps
        if !stash.decisions.isEmpty, table.actor == seat {
            var next = table
            var applied: [YanivDecision] = []
            var steps: [YanivStep] = []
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
        guard let state = try? JSONDecoder().decode(YanivV2GameState.self, from: data) else {
            print("Error: Failed to decode YanivV2GameState from data.")
            resetToInit() //never leave another session's game on screen
            return
        }
        loadV2State(state: newestSent(state), localParticipantID: localParticipantID, isExplicitChange: isExplicitChange)
    }

    /// If this device already sent a later turn of the same game, open that instead of the older bubble,
    /// so reopening a stale message can't let the player replay a turn and fork the session.
    private func newestSent(_ state: YanivV2GameState) -> YanivV2GameState {
        guard let data = UserDefaults.standard.data(forKey: lastSentKey(state.sessionID)),
              let sent = try? JSONDecoder().decode(YanivV2GameState.self, from: data),
              sent.turnNumber > state.turnNumber else { return state }
        return sent
    }

    private func loadV2State(state: YanivV2GameState, localParticipantID: UUID, isExplicitChange: Bool) {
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
            print("Error: Invalid YanivV2GameState.")
            resetToInit()
            return
        }
        if isExplicitChange { resetToInit() }

        let seat = state.seats.firstIndex(of: localParticipantID)
        self.mySeat = seat
        self.localParticipantID = localParticipantID

        let joinRecord = "yaniv_joined_\(state.sessionID.uuidString)"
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
        self.requiresUpdate = state.schemaVersion > YanivV2GameState.currentSchemaVersion
        self.table = state.table
        self.turnStartTable = nil
        self.turnDecisions = []
        self.selectedCardIDs = []
        self.pendingSource = nil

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
        var replayStart: YanivTable? = nil
        var replaySteps: [YanivStep] = []
        if let actor = state.lastActorSeat, actor != seat, let start = state.turnStartTable,
           let steps = YanivTable.replay(from: start, decisions: state.turnDecisions, by: actor, expecting: state.table),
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
    private func presentTurn(start: YanivTable?, steps: [YanivStep], continuesShownTurn: Bool) {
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
        self.selectedCardIDs = []
        self.pendingSource = nil
        self.requiresUpdate = false
        self.hasPerformedInitialLoad = false
        self.hasRevealedGameEnd = false
    }

    // MARK: - Creating and joining

    /// Always a lobby of two to five seats, sized by the conversation: the creator takes seat 0 and everyone else
    /// claims a seat by joining. Play stays closed until every seat is taken.
    func createNewGameState(seats: [UUID]) -> Data? {
        guard let creator = seats.first else { return nil }
        let count = min(max(seats.count, 2), 5)
        let seed = UInt64.random(in: 0..<(1 << 53)) //JSON-number safe
        var initialBacks = Array(repeating: "cardBackRed", count: count)
        initialBacks[0] = CurrentTheme.shared.selectedName

        let initialState = YanivV2GameState(
            schemaVersion: YanivV2GameState.currentSchemaVersion,
            sessionID: UUID(),
            turnNumber: 0,
            seats: [creator] + Array(repeating: Self.unclaimedSeat, count: count - 1),
            seatCardBacks: initialBacks,
            table: .newGame(playerCount: count, seed: seed),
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
        UserDefaults.standard.set(joinData, forKey: "yaniv_joined_\(state.sessionID.uuidString)")
        loadState(from: joinData, isPlayersTurn: false, localParticipantID: lpID, is1v1: false, conversationID: "")
        if shouldBroadcast {
            onJoinCompleted?(joinData, .yaniv)
        }

        if isJoiningPhase {
            isSettlingAfterJoin = true
            Task { @MainActor in
                try? await Task.sleep(nanoseconds: 2_000_000_000) // 2s
                self.isSettlingAfterJoin = false
            }
        }
    }

    func getJoinData(state: YanivV2GameState, localParticipantID: UUID) -> Data? {
        guard !state.seats.contains(localParticipantID),
              let openIndex = state.seats.firstIndex(of: Self.unclaimedSeat) else { return nil }

        var updatedSeats = state.seats
        updatedSeats[openIndex] = localParticipantID

        var updatedBacks = state.seatCardBacks ?? Array(repeating: "cardBackRed", count: state.seats.count)
        if updatedBacks.count < updatedSeats.count {
            updatedBacks.append(contentsOf: Array(repeating: "cardBackRed", count: updatedSeats.count - updatedBacks.count))
        }
        updatedBacks[openIndex] = CurrentTheme.shared.selectedName

        // No decision is made by joining: once the last seat fills, the engine's own actor (seat 1) plays first.
        let updatedState = YanivV2GameState(
            schemaVersion: YanivV2GameState.currentSchemaVersion,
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

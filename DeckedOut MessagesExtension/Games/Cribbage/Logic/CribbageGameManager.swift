//
//  CribbageGameManager.swift
//  DeckedOut
//
//  Created by Sawyer Christensen on 9/11/26.
//

import Foundation
import UIKit

/// One engine step waiting to be animated. The id pairs each animation with the exact step it animates, so a skip,
/// a reload or a rebuilt view can never commit the wrong step (SPEC A6).
struct PendingStep: Identifiable, Equatable {
    let id: Int
    let step: CribbageStep
}

/// Progress through the local turn, saved so collapsing the extension doesn't lose it (SPEC A13). Local only, never sent.
private struct CribbageMidTurnStash: Codable {
    let turnNumber: Int
    let decisions: [CribbageDecision]
    let selectedForCrib: [Card]
    let seenStepCount: Int  // how many steps of this turn's queue (incoming replay + local steps) had already animated
    let handNumber: Int?    // lets a crib pick made while waiting survive the message that makes it your turn
}

// MARK: The Game Engine
/// Thin shell around `CribbageTable`: loads and sends payloads, owns the animation queue, and exposes display state.
/// The rules live entirely in the engine; this class never scores anything itself.
class CribbageManager: ObservableObject, GameEngine, GroupChatCapable {
    static let shared = CribbageManager()
    static let unclaimedSeat = UUID(uuidString: "00000000-0000-0000-0000-000000000000")!
    private static let placeholderTable = CribbageTable.newGame(playerCount: 2, seed: 0)

    @Published var extensionWidth: CGFloat = 375
    @Published var sessionID: UUID? = nil
    @Published var turnNumber: Int = 0
    @Published var mySeat: Int? = nil //nil while watching a group game without a seat
    var seats: [UUID] = []
    var localParticipantID: UUID? = nil
    var hasPerformedInitialLoad: Bool = false //stays local. this is just for the 0.5 delay in game view when you open a message
    var is1v1: Bool = true

    // Card-back equipped by each player (sent in the message payload)
    @Published var opponentCardBack: String = "cardBackRed" //v1: the single opponent's equipped back
    @Published var seatCardBacks: [String] = [] //v2: parallel to `seats`; updated each turn

    // Multiplayer (V2) join flow
    @Published var isJoiningPhase: Bool = false
    @Published var isSettlingAfterJoin: Bool = false
    @Published var joinWasOverwritten: Bool = false
    var pendingJoinState: CribbageV2GameState? = nil

    // The game. Views render `displayTable`; `table` is authoritative and only MessagesViewController reads it (SPEC A11).
    @Published private(set) var table: CribbageTable = CribbageManager.placeholderTable
    @Published private(set) var displayTable: CribbageTable = CribbageManager.placeholderTable
    @Published private(set) var pendingSteps: [PendingStep] = []
    @Published private(set) var stepsGeneration: Int = 0      // bumped on every append, replace, skip and reset
    @Published private(set) var stepsResetGeneration: Int = 0 // bumped only when the queue is replaced, skipped or reset: the view restarts its driver on these
    @Published var selectedForCrib: [Card] = []
    @Published private(set) var requiresUpdate: Bool = false  // the payload came from a newer app version (SPEC A3)
    @Published var sortMode: Int = UserDefaults.standard.integer(forKey: "cribbageSortMode") { // 0 = dealt order, 1 = suit then rank, 2 = rank then suit
        didSet { UserDefaults.standard.set(sortMode, forKey: "cribbageSortMode") }
    }
    private(set) var lastMoveSummary: String? = nil //the outgoing message's summary text (SPEC A21)

    private var turnStartTable: CribbageTable? = nil
    private var turnDecisions: [CribbageDecision] = []
    private var localTurnSteps: [CribbageStep] = []
    private var nextStepID: Int = 0
    private var turnStepCount: Int = 0 //steps queued for the loaded turn: its replay plus the local steps
    private var hasRevealedGameEnd: Bool = false

    private init() {} // values are already initialized here ^

    // The View Controller will listen to these to know when to send the message
    var onTurnCompleted: ((Data, GameType) -> Void)?
    var onJoinCompleted: ((Data, GameType) -> Void)?

    enum TurnPhase {
        case animationPhase // Steps are still animating
        case discardPhase   // Waiting for the user to pick cards for the crib
        case playPhase      // Waiting for the user to lay a card on the count
        case idlePhase      // Someone else's decision, or watching / joining
        case gameEndPhase   // The game is over and every step has been shown
    }

    var phase: TurnPhase {
        guard mySeat != nil else { return .idlePhase } // watchers never get input or a win screen (SPEC A10)
        if !pendingSteps.isEmpty { return .animationPhase }
        if displayTable.phase == .gameOver { return .gameEndPhase }
        guard !isJoiningPhase, !requiresUpdate, displayTable.actor == mySeat else { return .idlePhase }
        return displayTable.phase == .discarding ? .discardPhase : .playPhase
    }

    var needsToJoin: Bool {
        guard isJoiningPhase, let lpID = localParticipantID else { return false }
        return !seats.contains(lpID)
    }

    // MARK: - Display state (views read only these)

    /// The seat the table is drawn from. Watchers are anchored on seat 0 but get seat-neutral labels.
    var viewerSeat: Int { mySeat ?? 0 }
    var playerCount: Int { displayTable.playerCount }
    var opponentSeats: [Int] { (1..<playerCount).map { (viewerSeat + $0) % playerCount } } // clockwise: left first
    var myTeam: Int { displayTable.team(ofSeat: viewerSeat) }
    var cardsToDiscard: Int { displayTable.cardsToDiscard }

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

    var canConfirmCribDiscard: Bool { phase == .discardPhase && selectedForCrib.count == cardsToDiscard }

    /// Seated players may pick their crib cards before it's their turn, so the turn itself is a single confirm tap (SPEC A13).
    var canSelectCribCards: Bool {
        guard let seat = mySeat, !isJoiningPhase, !requiresUpdate,
              displayTable.phase == .discarding, table.phase == .discarding,
              displayTable.handNumber == table.handNumber else { return false }
        return table.keptHands[seat].isEmpty
    }

    var displayIsGameOver: Bool { phase == .gameEndPhase }
    var displayPlayerHasWon: Bool { displayIsGameOver && displayTable.winningTeam == myTeam }
    var displayOpponentHasWon: Bool { displayIsGameOver && !displayPlayerHasWon }

    /// Returns the card-back image name for a specific seat. The local player's own seat always shows their equipped back.
    func cardBack(forSeat seat: Int) -> String {
        if seat == mySeat { return CurrentTheme.shared.selectedName }
        if is1v1 { return opponentCardBack }
        return seatCardBacks.indices.contains(seat) ? seatCardBacks[seat] : "cardBackRed"
    }

    // MARK: - GameEngine (authoritative, for MessagesViewController's send-time captions only)

    var playerHand: [Card] {
        guard let seat = mySeat, table.hands.indices.contains(seat) else { return [] }
        return table.hands[seat]
    }
    var discardPile: [Card] { [] } //cribbage has no discard pile
    var isGameOver: Bool { table.phase == .gameOver }
    var playerHasWon: Bool {
        guard let seat = mySeat, let winner = table.winningTeam else { return false }
        return table.team(ofSeat: seat) == winner
    }
    var opponentHasWon: Bool { isGameOver && !playerHasWon }

    // MARK: - Player actions

    func toggleCribSelection(_ card: Card) {
        guard canSelectCribCards, let seat = mySeat, table.hands[seat].contains(card) else {
            HapticManager.instance.playErrorFeedback()
            return
        }
        if let index = selectedForCrib.firstIndex(of: card) {
            selectedForCrib.remove(at: index)
        } else {
            if selectedForCrib.count >= cardsToDiscard { selectedForCrib.removeFirst() } //a new pick replaces the oldest
            selectedForCrib.append(card)
        }
        HapticManager.instance.playCardReorder()
        stashMidTurn()
    }

    func confirmCribDiscard() {
        guard canConfirmCribDiscard else {
            HapticManager.instance.playErrorFeedback()
            return
        }
        perform(.discard(selectedForCrib)) //the selection stays raised until the discard step lands (SPEC A13)
    }

    func play(_ card: Card) {
        guard phase == .playPhase, playableCardIDs.contains(card.id) else {
            HapticManager.instance.playErrorFeedback()
            return
        }
        perform(.play(card))
    }

    func cycleSortMode() {
        sortMode = (sortMode + 1) % 3
        HapticManager.instance.playCardReorder()
    }

    // MARK: - Step queue (SPEC A6)

    /// Called by the view once `pendingSteps.first` has visibly happened. Does nothing unless `id` is still first in line.
    func commitStep(id: Int) {
        guard let pending = pendingSteps.first, pending.id == id else { return }
        pendingSteps.removeFirst()
        displayTable = pending.step.after

        switch pending.step.event {
        case .played, .discarded:
            SoundManager.instance.playCardSlap()
            HapticManager.instance.playCardSlap()
        case .starterCut, .newDeal:
            SoundManager.instance.playCardDeal()
        default:
            break
        }
        if case .discarded(let seat, _) = pending.step.event, seat == mySeat {
            selectedForCrib = []
        }
        revealGameEndIfNeeded()
    }

    /// Jumps straight to the end of the queue with no per-step sounds.
    func skipPendingSteps() {
        guard let last = pendingSteps.last else { return }
        if pendingSteps.contains(where: { pending in
            if case .discarded(let seat, _) = pending.step.event { return seat == mySeat }
            return false
        }) {
            selectedForCrib = []
        }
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
        guard mySeat != nil else { return } //watchers get no result sound (SPEC A10)
        let didWin = displayTable.winningTeam == myTeam
        SoundManager.instance.playGameEnd(didWin: didWin)
        if didWin, let sessionID {
            WinTracker.shared.recordWinOnce(for: "Cribbage", sessionID: sessionID)
        }
    }

    private func enqueue(_ steps: [CribbageStep]) {
        guard !steps.isEmpty else { return }
        pendingSteps += steps.map { step in
            nextStepID += 1
            return PendingStep(id: nextStepID, step: step)
        }
        turnStepCount += steps.count
        stepsGeneration += 1
    }

    private func replaceQueue(displaying start: CribbageTable, with steps: [CribbageStep]) {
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

    private func perform(_ decision: CribbageDecision) {
        guard let seat = mySeat else { return }
        var next = table
        guard let steps = try? next.apply(decision, by: seat) else {
            HapticManager.instance.playErrorFeedback()
            return
        }
        if turnStartTable == nil { turnStartTable = table }
        table = next
        turnDecisions.append(decision)
        localTurnSteps += steps
        enqueue(steps)

        // Send as soon as the turn passes rather than after the animation: conversation.send needs a recent touch,
        // and the user may close the extension during a long show.
        if next.actor != seat {
            sendGameState()
        } else {
            stashMidTurn()
        }
    }

    private func sendGameState() {
        guard let sessionID, let seat = mySeat else { return }
        let myCardBack = CurrentTheme.shared.selectedName
        let stateData: Data

        if is1v1 {
            let state = CribbageGameState(
                schemaVersion: CribbageGameState.currentSchemaVersion,
                sessionID: sessionID,
                turnNumber: turnNumber + 1,
                senderSeat: seat,
                table: table,
                turnStartTable: turnStartTable,
                turnDecisions: turnDecisions,
                senderCardBack: myCardBack,
                receiverCardBack: opponentCardBack)
            guard let data = try? JSONEncoder().encode(state) else {
                print("Error: Failed to encode CribbageGameState into Data.")
                return
            }
            stateData = data
        } else {
            var outgoingBacks = seatCardBacks
            if outgoingBacks.count < seats.count {
                outgoingBacks.append(contentsOf: Array(repeating: "cardBackRed", count: seats.count - outgoingBacks.count))
            }
            if outgoingBacks.indices.contains(seat) {
                outgoingBacks[seat] = myCardBack
            }
            let state = CribbageV2GameState(
                schemaVersion: CribbageGameState.currentSchemaVersion,
                sessionID: sessionID,
                turnNumber: turnNumber + 1,
                seats: seats,
                seatCardBacks: outgoingBacks,
                table: table,
                turnStartTable: turnStartTable,
                turnDecisions: turnDecisions,
                lastActorSeat: seat)
            guard let data = try? JSONEncoder().encode(state) else {
                print("Error: Failed to encode CribbageV2GameState into Data.")
                return
            }
            stateData = data
            seatCardBacks = outgoingBacks
        }

        lastMoveSummary = moveSummary()
        announceTurnForAssistiveTech() //MVC collapses the extension for assistive-tech users right after sending (SPEC A12)
        turnNumber += 1
        turnStartTable = nil
        turnDecisions = []
        localTurnSteps = []
        UserDefaults.standard.removeObject(forKey: stashKey(sessionID))
        UserDefaults.standard.set(stateData, forKey: lastSentKey(sessionID))

        // Deferred a tick, like Crazy 8s, so SwiftUI applies the queued steps before MVC can collapse the extension.
        Task { @MainActor [weak self] in
            self?.onTurnCompleted?(stateData, .cribbage)
        }
    }

    private func moveSummary() -> String {
        if let seat = mySeat {
            var showPoints = 0
            var countedShow = false
            for step in localTurnSteps {
                switch step.event {
                case .showHand(let shownSeat, _, let score) where shownSeat == seat:
                    showPoints += score.total
                    countedShow = true
                case .showCrib(let dealer, _, let score) where dealer == seat:
                    showPoints += score.total
                    countedShow = true
                default:
                    break
                }
            }
            if countedShow {
                return String(localized: "Scored \(showPoints) in the show", comment: "Cribbage message summary after a hand is counted. %lld is the points the sender's hand (and crib, if they dealt) scored in the show")
            }
        }
        if case .play(let card) = turnDecisions.last {
            return String(localized: "Played \(card.rank.localizedName) of \(card.suit.localizedName)", comment: "Cribbage message summary after laying a card during the play. The first %@ is the rank, the second the suit, e.g. Played Queen of Hearts")
        }
        return String(localized: "Discarded to the crib", comment: "Cribbage message summary after throwing cards into the crib (the dealer's bonus hand)")
    }

    private func announceTurnForAssistiveTech() {
        guard UIAccessibility.isVoiceOverRunning else { return }
        CribbageManager.postAnnouncement(localTurnSteps.compactMap { announcement(for: $0.event) }.joined(separator: " "))
    }

    // MARK: - Mid-turn stash (SPEC A13)

    private func stashKey(_ sessionID: UUID) -> String { "midTurn_\(sessionID.uuidString)" }
    private func lastSentKey(_ sessionID: UUID) -> String { "cribbage_lastSent_\(sessionID.uuidString)" }

    private func stashMidTurn() {
        guard let sessionID, mySeat != nil else { return }
        let seenStepCount = max(0, turnStepCount - pendingSteps.count)
        guard !turnDecisions.isEmpty || !selectedForCrib.isEmpty || seenStepCount > 0 else {
            UserDefaults.standard.removeObject(forKey: stashKey(sessionID))
            return
        }
        let stash = CribbageMidTurnStash(turnNumber: turnNumber, decisions: turnDecisions, selectedForCrib: selectedForCrib,
                                         seenStepCount: seenStepCount, handNumber: table.handNumber)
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
    private func restoreMidTurnStash(replayStart: CribbageTable?, replaySteps: [CribbageStep]) {
        guard let sessionID, let seat = mySeat,
              let data = UserDefaults.standard.data(forKey: stashKey(sessionID)),
              let stash = try? JSONDecoder().decode(CribbageMidTurnStash.self, from: data) else { return }

        guard stash.turnNumber == turnNumber else {
            if stash.decisions.isEmpty, stash.handNumber == table.handNumber {
                restoreSelection(stash.selectedForCrib, seat: seat)
            } else {
                UserDefaults.standard.removeObject(forKey: stashKey(sessionID)) //stale: from an older turn
            }
            return
        }

        var rebuilt = replaySteps
        if !stash.decisions.isEmpty, table.actor == seat {
            var next = table
            var applied: [CribbageDecision] = []
            var steps: [CribbageStep] = []
            for decision in stash.decisions {
                guard let more = try? next.apply(decision, by: seat) else { break }
                applied.append(decision)
                steps += more
            }
            if !applied.isEmpty {
                turnStartTable = table
                table = next
                turnDecisions = applied
                localTurnSteps = steps
                rebuilt += steps
            }
        }

        let start = replayStart ?? turnStartTable ?? table
        let seen = min(stash.seenStepCount, rebuilt.count)
        replaceQueue(displaying: seen == 0 ? start : rebuilt[seen - 1].after, with: Array(rebuilt.dropFirst(seen)))
        turnStepCount = rebuilt.count
        restoreSelection(stash.selectedForCrib, seat: seat)
    }

    private func restoreSelection(_ cards: [Card], seat: Int) {
        guard table.hands.indices.contains(seat), table.phase == .discarding, table.keptHands[seat].isEmpty else {
            selectedForCrib = []
            return
        }
        selectedForCrib = cards.filter { table.hands[seat].contains($0) }
    }

    // MARK: - Loading

    func loadState(from data: Data, isPlayersTurn: Bool, localParticipantID: UUID = UUID(), is1v1: Bool = true, conversationID: String, isExplicitChange: Bool = false) {
        let decoder = JSONDecoder()
        if is1v1 == false, let v2State = try? decoder.decode(CribbageV2GameState.self, from: data) {
            loadV2State(state: newestSent(v2State), localParticipantID: localParticipantID, isExplicitChange: isExplicitChange)
        } else if let state = try? decoder.decode(CribbageGameState.self, from: data) {
            let (resolved, playersTurn) = newestSent(state, isPlayersTurn: isPlayersTurn)
            loadLegacyState(state: resolved, isPlayersTurn: playersTurn, isExplicitChange: isExplicitChange)
        } else if let v2State = try? decoder.decode(CribbageV2GameState.self, from: data) { //a group payload that arrived flagged as 1v1
            loadV2State(state: newestSent(v2State), localParticipantID: localParticipantID, isExplicitChange: isExplicitChange)
        } else {
            print("Error: Failed to decode CribbageGameState from data.")
            resetToInit() //never leave another session's game on screen (SPEC A9)
        }
    }

    /// If this device already sent a later turn of the same game, open that instead of the older bubble,
    /// so reopening a stale message can't let the player replay a turn and fork the session.
    private func newestSent(_ state: CribbageGameState, isPlayersTurn: Bool) -> (CribbageGameState, Bool) {
        guard let data = UserDefaults.standard.data(forKey: lastSentKey(state.sessionID)),
              let sent = try? JSONDecoder().decode(CribbageGameState.self, from: data),
              sent.turnNumber > state.turnNumber else { return (state, isPlayersTurn) }
        return (sent, false)
    }

    private func newestSent(_ state: CribbageV2GameState) -> CribbageV2GameState {
        guard let data = UserDefaults.standard.data(forKey: lastSentKey(state.sessionID)),
              let sent = try? JSONDecoder().decode(CribbageV2GameState.self, from: data),
              sent.turnNumber > state.turnNumber else { return state }
        return sent
    }

    private func loadLegacyState(state: CribbageGameState, isPlayersTurn: Bool, isExplicitChange: Bool) {
        let isInitialLoad = (self.sessionID == nil) //is the game manager currently empty? (user is on main menu and hasnt tapped a bubble yet)
        let isSameSession = (self.sessionID == state.sessionID) //is this the game we are already looking at?
        let isNewTurn = state.turnNumber > self.turnNumber //is it a newer turn than what we have in memory?

        guard isInitialLoad || (isSameSession && isNewTurn) || isExplicitChange else { return }
        guard (0...1).contains(state.senderSeat), state.table.playerCount == 2 else {
            print("Error: Invalid CribbageGameState.")
            resetToInit()
            return
        }

        if isExplicitChange {
            resetToInit()
        }
        let inPlace = isSameSession && !isExplicitChange
        let previousTable = table
        let wasAnimating = !pendingSteps.isEmpty

        self.is1v1 = true
        self.sessionID = state.sessionID
        self.turnNumber = state.turnNumber
        self.seats = []
        let seat = isPlayersTurn ? 1 - state.senderSeat : state.senderSeat
        self.mySeat = seat
        if isPlayersTurn {
            if let sentBack = state.senderCardBack { self.opponentCardBack = sentBack }
        } else if let knownBack = state.receiverCardBack {
            self.opponentCardBack = knownBack
        }
        self.requiresUpdate = state.schemaVersion > CribbageGameState.currentSchemaVersion
        self.table = state.table
        self.turnStartTable = nil
        self.turnDecisions = []
        self.localTurnSteps = []

        // Only the receiving player replays; the sender already watched their own turn.
        var replayStart: CribbageTable? = nil
        var replaySteps: [CribbageStep] = []
        if isPlayersTurn, let start = state.turnStartTable,
           let steps = CribbageTable.replay(from: start, decisions: state.turnDecisions, by: state.senderSeat, expecting: state.table),
           !steps.isEmpty {
            replayStart = start
            replaySteps = steps
        }
        presentTurn(start: replayStart, steps: replaySteps, continuesShownTurn: inPlace && wasAnimating && replayStart == previousTable)
        restoreSelection(inPlace ? selectedForCrib : [], seat: seat)
        restoreMidTurnStash(replayStart: replayStart, replaySteps: replaySteps)
    }

    private func loadV2State(state: CribbageV2GameState, localParticipantID: UUID, isExplicitChange: Bool) {
        let isInitialLoad = (self.sessionID == nil)
        let isSameSession = (self.sessionID == state.sessionID)
        let isNewTurn = state.turnNumber > self.turnNumber
        let isConcurrentWinner = isSameSession &&
                                    (state.turnNumber == self.turnNumber) &&
                                    (state.seats.map { $0.uuidString }.joined() > self.seats.map { $0.uuidString }.joined())

        guard isExplicitChange || isInitialLoad || (isSameSession && isNewTurn) || isConcurrentWinner else {
            return
        }
        guard (3...4).contains(state.table.playerCount), state.seats.count == state.table.playerCount else {
            print("Error: Invalid CribbageV2GameState.")
            resetToInit()
            return
        }
        if isExplicitChange { resetToInit() }
        self.is1v1 = false //before any early return, so a join sent from this load is flagged as a group game (SPEC A9)

        let seat = state.seats.firstIndex(of: localParticipantID)
        self.mySeat = seat
        self.localParticipantID = localParticipantID

        let joinRecord = "cribbage_joined_\(state.sessionID.uuidString)"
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
        self.requiresUpdate = state.schemaVersion > CribbageGameState.currentSchemaVersion
        self.table = state.table
        self.turnStartTable = nil
        self.turnDecisions = []
        self.localTurnSteps = []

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
            selectedForCrib = []
            return
        }

        // The game has started!
        self.isJoiningPhase = false
        self.pendingJoinState = nil

        // Everyone but the actor replays the turn: the next player and the watchers alike (SPEC A8).
        var replayStart: CribbageTable? = nil
        var replaySteps: [CribbageStep] = []
        if let actor = state.lastActorSeat, actor != seat, let start = state.turnStartTable,
           let steps = CribbageTable.replay(from: start, decisions: state.turnDecisions, by: actor, expecting: state.table),
           !steps.isEmpty {
            replayStart = start
            replaySteps = steps
        }
        presentTurn(start: replayStart, steps: replaySteps, continuesShownTurn: inPlace && wasAnimating && replayStart == previousTable)

        if let seat {
            restoreSelection(inPlace ? selectedForCrib : [], seat: seat)
            restoreMidTurnStash(replayStart: replayStart, replaySteps: replaySteps)
        } else {
            selectedForCrib = []
        }
    }

    /// Queues the loaded turn's replay. A turn that picks up exactly where the one on screen ends is appended behind it.
    private func presentTurn(start: CribbageTable?, steps: [CribbageStep], continuesShownTurn: Bool) {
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
        self.is1v1 = true
        self.opponentCardBack = "cardBackRed"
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
        self.localTurnSteps = []
        self.turnStepCount = 0
        self.selectedForCrib = []
        self.requiresUpdate = false
        self.lastMoveSummary = nil
        self.hasPerformedInitialLoad = false
        self.hasRevealedGameEnd = false
        //sortMode is a preference and deliberately survives (SPEC A14)
    }

    // MARK: - Creating and joining

    func createNewGameState(seats: [UUID]) -> Data? {
        let newSessionID = UUID()
        let seed = UInt64.random(in: 0..<(1 << 53)) //JSON-number safe
        let myCardBack = CurrentTheme.shared.selectedName

        if seats.count <= 2 { //1v1 game mode, create legacy game state
            let initialState = CribbageGameState(
                schemaVersion: CribbageGameState.currentSchemaVersion,
                sessionID: newSessionID,
                turnNumber: 0,
                senderSeat: 0,
                table: .newGame(playerCount: 2, seed: seed),
                turnStartTable: nil,
                turnDecisions: [],
                senderCardBack: myCardBack,
                receiverCardBack: nil)
            self.is1v1 = true
            return try? JSONEncoder().encode(initialState)

        } else { //we have a groupchat: 3 players, or 4 in partnerships. Anyone beyond the fourth watches.
            let playerCount = min(seats.count, 4)
            // Only seat 0 belongs to the creator; remaining seats are unclaimed until players join
            var seatList = [seats[0]]
            for _ in 1..<playerCount {
                seatList.append(Self.unclaimedSeat)
            }
            var initialBacks = Array(repeating: "cardBackRed", count: playerCount)
            initialBacks[0] = myCardBack

            let initialState = CribbageV2GameState(
                schemaVersion: CribbageGameState.currentSchemaVersion,
                sessionID: newSessionID,
                turnNumber: 0,
                seats: seatList,
                seatCardBacks: initialBacks,
                table: .newGame(playerCount: playerCount, seed: seed),
                turnStartTable: nil,
                turnDecisions: [],
                lastActorSeat: nil)
            self.is1v1 = false
            return try? JSONEncoder().encode(initialState)
        }
    }

    func joinGame(shouldBroadcast: Bool = true) {
        guard let state = pendingJoinState,
              let lpID = localParticipantID,
              let joinData = getJoinData(state: state, localParticipantID: lpID) else { return }

        joinWasOverwritten = false
        pendingJoinState = nil
        UserDefaults.standard.set(joinData, forKey: "cribbage_joined_\(state.sessionID.uuidString)")
        // Load first so is1v1 is already false when MessagesViewController builds the join message (SPEC A9).
        loadState(from: joinData, isPlayersTurn: false, localParticipantID: lpID, is1v1: false, conversationID: "")
        if shouldBroadcast {
            onJoinCompleted?(joinData, .cribbage)
        }

        if isJoiningPhase {
            isSettlingAfterJoin = true
            Task { @MainActor in
                try? await Task.sleep(nanoseconds: 2_000_000_000) // 2s
                self.isSettlingAfterJoin = false
            }
        }
    }

    func getJoinData(state: CribbageV2GameState, localParticipantID: UUID) -> Data? {
        guard !state.seats.contains(localParticipantID),
              let openIndex = state.seats.firstIndex(of: Self.unclaimedSeat) else { return nil }

        var updatedSeats = state.seats
        updatedSeats[openIndex] = localParticipantID

        var updatedBacks = state.seatCardBacks ?? Array(repeating: "cardBackRed", count: state.seats.count)
        if updatedBacks.count < updatedSeats.count {
            updatedBacks.append(contentsOf: Array(repeating: "cardBackRed", count: updatedSeats.count - updatedBacks.count))
        }
        updatedBacks[openIndex] = CurrentTheme.shared.selectedName

        // Seats fill in order, so the last joiner always takes the last seat, which the engine makes the first to act.
        let updatedState = CribbageV2GameState(
            schemaVersion: CribbageGameState.currentSchemaVersion,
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

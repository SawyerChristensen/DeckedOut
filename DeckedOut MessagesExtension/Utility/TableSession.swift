//
//  TableSession.swift
//  DeckedOut
//
//  The manager of every game built on a table engine (`SeatedTable`), less the game itself: loading
//  and sending payloads, the lobby, who sits where, the animation queue, the mid-turn stash and the
//  guards that keep one chat's devices on one game. A game's own manager subclasses it and adds what
//  only it knows: its rules engine, what its views display, and what the player can tap.
//
//  One payload (`SeatedEnvelope`) serves a two-person chat and a group alike:
//   - Two people: no lobby. The seats are the two fixed head-to-head seats and a device knows its own
//     from who sent the message, so the other player simply opens the invite and plays.
//   - A group: the creator takes a seat and everyone else joins. Seats fill in an order that leaves
//     the seat that acts first for last, so whoever fills the table makes the first move.
//
//  Each payload carries the last few turns, not just the sender's, so a player who comes back when
//  it is their turn again is shown everything that happened since they last looked.
//

import Foundation
import Combine

class TableSession<Table: SeatedTable>: ObservableObject, GameEngine, GroupChatCapable, MoveResending, MoveSummarizing, SessionHolding {
    typealias Envelope = SeatedEnvelope<Table>

    /// One engine step waiting to be animated. The id pairs each animation with the exact step it animates, so a skip,
    /// a reload or a rebuilt view can never commit the wrong step.
    struct PendingStep: Identifiable, Equatable {
        let id: Int
        let step: Table.Step
    }

    /// Where the local player stands, whatever the game: each manager maps it onto its own phases.
    enum Moment {
        case idle       // someone else's decision, or watching, joining or waiting for players
        case animating  // steps are still animating
        case deciding   // the game is waiting on this player
        case over       // the game is over and every step has been shown
    }

    /// Progress through the local turn, saved so collapsing the extension doesn't lose it. Local only, never sent.
    private struct MidTurnStash: Codable {
        let turnNumber: Int
        let decisions: [Table.Decision]
        let seenLocalSteps: Int    // how many of the steps those decisions made had already animated
        let extra: Data?           // whatever else the game keeps mid-turn (`stashExtra`)
    }

    /// How far this device has watched a game: every turn up to `through`, and the first `shown` steps of the one
    /// after it. Written down as each step lands, whoever's turn it belongs to, so the next open starts at the
    /// first step this device has not shown, whichever message that open is on.
    private struct Watched: Codable, Equatable {
        /// Part of one turn. Whose turn and how many steps it has say that it is still the turn this was written for.
        struct Part: Codable, Equatable {
            let seat: Int
            let steps: Int
            let shown: Int
        }
        let through: Int
        var next: Part? = nil
    }

    /// Where a waiting step belongs: the turn it is part of, and its place in it.
    private struct StepPlace {
        let turn: Int
        let seat: Int
        let index: Int
        var count: Int?    // how many steps that turn has; nil while the local player is still taking it
    }

    /// A turn as it is remembered for the next payload: what was decided, and the table it began on.
    private struct RecordedTurn {
        let seat: Int
        let decisions: [Table.Decision]
        let start: Table
    }

    static var unclaimedSeat: UUID { SeatedLobby.unclaimedSeat }

    @Published var extensionWidth: CGFloat = 375
    @Published var sessionID: UUID? = nil
    @Published var turnNumber: Int = 0
    @Published var mySeat: Int? = nil //nil while watching a game without a seat
    private(set) var seats: [UUID] = []
    private(set) var localParticipantID: UUID? = nil //who this device is in `seats` (head to head: its seat's fixed identifier)
    var hasPerformedInitialLoad: Bool = false //stays local. this is just for the 0.5 delay in game view when you open a message
    private(set) var is1v1: Bool = false //a two-person chat's game: no lobby, one opponent
    private(set) var chatSize: Int? = nil

    @Published var seatCardBacks: [String] = [] //parallel to `seats`; updated each turn

    // Group join flow
    @Published private(set) var isJoiningPhase: Bool = false
    @Published private(set) var isSettlingAfterJoin: Bool = false
    @Published private(set) var joinWasOverwritten: Bool = false
    private var pendingJoinState: Envelope? = nil

    // The game. Views render `displayTable`; `table` is authoritative and only MessagesViewController reads it.
    @Published private(set) var table: Table
    @Published private(set) var displayTable: Table
    @Published private(set) var pendingSteps: [PendingStep] = []
    @Published private(set) var stepsGeneration: Int = 0      // bumped on every append, replace, skip and reset
    @Published private(set) var stepsResetGeneration: Int = 0 // bumped only when the queue is replaced, skipped or reset: the view restarts its driver on these
    @Published private(set) var requiresUpdate: Bool = false  // the payload came from a newer app version
    @Published private(set) var loadFailed: Bool = false      // the opened message couldn't be read at all
    /// This device's last move never reached the conversation: the send failed, or the message is still sitting
    /// unsent in the input field. `resendLastMove` sends it again.
    @Published private(set) var hasUndeliveredMove: Bool = false

    private let placeholderTable: Table
    private var turnStartTable: Table? = nil
    private(set) var turnDecisions: [Table.Decision] = []
    private var recordedTurns: [RecordedTurn] = [] //the loaded payload's turns, to send on with the next one
    private var nextStepID: Int = 0
    /// The place of every step in `pendingSteps`, by its id. The queue is in the order things happened: turns that
    /// have been sent, then what the local player has decided so far of a turn that hasn't.
    private var places: [Int: StepPlace] = [:]
    private var localStepCount: Int = 0       //steps the local turn's own decisions have made so far
    private var hasRevealedGameEnd: Bool = false
    /// The newest payload of each game that this device has loaded since it launched, and whether it came from this
    /// person. Messages can hand back an older message than the newest one it delivered (the selected message isn't
    /// updated when new ones arrive), and opening that must not rewind the game. It is also kept on disk
    /// (`newestKey`), so the same holds after the extension is launched afresh: a move the same person made on
    /// their other device included, which this device has no other record of. (This device's own join is not kept,
    /// since a join that never went out has to be able to take its seat back.)
    private var newestLoaded: [UUID: (state: Envelope, isFromMe: Bool)] = [:]
    /// The newest turn of each game that Messages has confirmed sending from this device, since it launched.
    private var confirmedSends: [UUID: Int] = [:]
    /// The join this device last sent, the lobby it was made from, and what `newestLoaded` held before it:
    /// what `joinWasNotSent` needs to take the seat back.
    private var unconfirmedJoin: (joined: Envelope, lobby: Envelope, newestBefore: (state: Envelope, isFromMe: Bool)?)? = nil
    private var isResending: Bool = false

    // The View Controller will listen to these to know when to send the message
    var onTurnCompleted: ((Data, GameType) -> Void)?
    var onJoinCompleted: ((Data, GameType) -> Void)?

    init(placeholder: Table) {
        placeholderTable = placeholder
        table = placeholder
        displayTable = placeholder
    }

    // MARK: - What each game provides

    var gameType: GameType { .unknown }

    /// How many seats a game made in a conversation of `people` has; nil if it can't be played there.
    func seatCount(forChatOf people: Int) -> Int? { nil }
    func newTable(seatCount: Int, seed: UInt64) -> Table { placeholderTable }
    /// Whether `seat` is on the winning side of a finished `table`.
    func seatWon(_ seat: Int, in table: Table) -> Bool { false }
    /// The local player's win has just been shown for the first time on this load. Recording it must be idempotent per session.
    func recordWin(sessionID: UUID) {}
    /// A step has just visibly happened: its sound and haptic, and what assistive tech should hear.
    func didCommit(_ step: Table.Step) {}
    /// The finished game is on screen for a seated player.
    func didRevealGameEnd(didWin: Bool) {}
    /// A payload was loaded, or the session was emptied: drop any input picked but not yet played.
    /// `keepingInput` is true when a message for the game on screen arrived while it was open.
    func didLoad(keepingInput: Bool) {}
    /// One of the local player's decisions was applied; `steps` is what it did.
    func didPerform(_ decision: Table.Decision, steps: [Table.Step]) {}
    /// The turn is about to be sent: `table` is final and `turnDecisions` are the turn's.
    func willSend() {}
    /// Anything else to keep with the mid-turn stash, and its return on reopening (called after the table and queue are rebuilt).
    func stashExtra() -> Data? { nil }
    func restoreStashExtra(_ data: Data?) {}

    /// What the move just sent did, in the sender's words, for the notification and the conversation list
    /// ("Played Queen of Spades"). Set it in `willSend`; nil leaves the game's standard caption.
    var lastMoveSummary: String? { nil }
    /// What MessagesViewController puts on the message going out. A move sent again has lost its own summary.
    final var outgoingMoveSummary: String? { isResending ? nil : lastMoveSummary }
    /// The caption of the message that ends the game, where "I won in X!" / "You won in X!" / "Game over!" don't fit.
    var gameOverCaption: String? { nil }

    // GameEngine's card accessors exist for MessagesViewController's captions; games with their own card types leave them empty.
    var playerHand: [Card] { [] }
    var discardPile: [Card] { [] }

    // MARK: - State the views read

    var loadedSessionID: UUID? { sessionID }
    var lobbyIsFull: Bool { !seats.contains(SeatedLobby.unclaimedSeat) }
    var waitingForPlayers: Bool { !lobbyIsFull }
    var joinedSeatCount: Int { seats.filter { $0 != SeatedLobby.unclaimedSeat }.count }

    var needsToJoin: Bool {
        guard isJoiningPhase, !requiresUpdate, let lpID = localParticipantID else { return false }
        return !seats.contains(lpID)
    }

    /// In the conversation but not at the table: the seats were all taken. A watcher follows the game like anyone
    /// else (the animations, Skip, the result) and never gets a decision, a win or a loss.
    var isWatching: Bool { sessionID != nil && mySeat == nil && lobbyIsFull && !isJoiningPhase }

    var moment: Moment {
        guard sessionID != nil, lobbyIsFull, !isJoiningPhase else { return .idle } // nothing opens while a seat is empty
        if !pendingSteps.isEmpty { return .animating }
        if displayTable.isOver { return .over }
        guard mySeat != nil, !requiresUpdate, displayTable.actor == mySeat else { return .idle }
        return .deciding
    }

    /// The seat the table is drawn from. Watchers are anchored on seat 0.
    var viewerSeat: Int { mySeat ?? 0 }

    var displayIsGameOver: Bool { moment == .over }
    var displayPlayerHasWon: Bool { displayIsGameOver && mySeat.map { seatWon($0, in: displayTable) } == true }
    var displayOpponentHasWon: Bool { displayIsGameOver && mySeat != nil && !displayPlayerHasWon } // a watcher neither wins nor loses

    /// Returns the card-back image name for a specific seat. The local player's own seat always shows their equipped back.
    func cardBack(forSeat seat: Int) -> String {
        if seat == mySeat { return CurrentTheme.shared.selectedName }
        return seatCardBacks.indices.contains(seat) ? seatCardBacks[seat] : "cardBackRed"
    }

    // MARK: - GameEngine (authoritative, for MessagesViewController's send-time captions only)

    var isGameOver: Bool { table.isOver }
    var playerHasWon: Bool { table.isOver && mySeat.map { seatWon($0, in: table) } == true }
    var opponentHasWon: Bool { isGameOver && mySeat != nil && !playerHasWon }

    // MARK: - Step queue

    /// Called by the view once `pendingSteps.first` has visibly happened. Does nothing unless `id` is still first in line.
    func commitStep(id: Int) {
        guard let pending = pendingSteps.first, pending.id == id else { return }
        let isOfUnsentTurn = places[id]?.count == nil
        pendingSteps.removeFirst()
        places[id] = nil
        displayTable = pending.step.after
        saveWatched()
        didCommit(pending.step)
        if isOfUnsentTurn { stashMidTurn() } //how far it has been watched is on file too, should the process end without closing
        revealGameEndIfNeeded()
    }

    /// Jumps straight to the end of the queue with no per-step sounds.
    func skipPendingSteps() {
        guard let last = pendingSteps.last else { return }
        displayTable = last.step.after
        pendingSteps = []
        places = [:]
        stepsGeneration += 1
        stepsResetGeneration += 1
        saveWatched()
        if !turnDecisions.isEmpty { stashMidTurn() }
        revealGameEndIfNeeded()
    }

    /// Plays the result once per load, when the finished game is actually on screen.
    func revealGameEndIfNeeded() {
        guard pendingSteps.isEmpty, displayTable.isOver, !hasRevealedGameEnd else { return }
        hasRevealedGameEnd = true
        guard let seat = mySeat else { return } //watchers get no result sound
        let didWin = seatWon(seat, in: displayTable)
        didRevealGameEnd(didWin: didWin)
        if didWin, let sessionID {
            recordWin(sessionID: sessionID)
        }
    }

    private typealias PlacedStep = (step: Table.Step, place: StepPlace)

    private func makePending(_ steps: [PlacedStep]) -> [PendingStep] {
        steps.map { step, place in
            nextStepID += 1
            places[nextStepID] = place
            return PendingStep(id: nextStepID, step: step)
        }
    }

    /// Adds steps behind whatever is still animating.
    private func enqueue(_ steps: [PlacedStep]) {
        guard !steps.isEmpty else { return }
        pendingSteps += makePending(steps)
        stepsGeneration += 1
    }

    /// Starts the queue over: `start` on screen, and `steps` waiting.
    private func replaceQueue(displaying start: Table, with steps: [PlacedStep]) {
        displayTable = start
        places = [:]
        pendingSteps = makePending(steps)
        stepsGeneration += 1
        stepsResetGeneration += 1
    }

    /// The steps the local turn's decisions made, `earlier` of them already made before these.
    private func placed(_ steps: [Table.Step], bySeat seat: Int, after earlier: Int) -> [PlacedStep] {
        steps.enumerated().map { ($1, StepPlace(turn: turnNumber + 1, seat: seat, index: earlier + $0, count: nil)) }
    }

    // MARK: - Turns

    /// Applies one decision of the local player's. Returns false (with the error haptic) if the engine refuses it.
    @discardableResult
    func perform(_ decision: Table.Decision) -> Bool {
        guard let seat = mySeat, lobbyIsFull, !isJoiningPhase, !requiresUpdate, table.actor == seat else { return false }
        var next = table
        guard let steps = try? next.apply(decision, by: seat) else {
            HapticManager.instance.playErrorFeedback()
            return false
        }
        if turnStartTable == nil { turnStartTable = table }
        table = next
        turnDecisions.append(decision)
        enqueue(placed(steps, bySeat: seat, after: localStepCount))
        localStepCount += steps.count
        didPerform(decision, steps: steps)

        // Send as soon as the turn passes rather than after the animation: conversation.send needs a recent touch,
        // and the user may close the extension mid-animation. A seat that acts again (a trick's winner leads the
        // next one) keeps the turn, and its decisions travel together.
        if next.actor != seat {
            sendGameState()
        } else {
            stashMidTurn()
        }
        return true
    }

    private func sendGameState() {
        guard let sessionID, let seat = mySeat, let turnStart = turnStartTable else { return }
        var outgoingBacks = seatCardBacks
        if outgoingBacks.count < seats.count {
            outgoingBacks.append(contentsOf: Array(repeating: "cardBackRed", count: seats.count - outgoingBacks.count))
        }
        if outgoingBacks.indices.contains(seat) {
            outgoingBacks[seat] = CurrentTheme.shared.selectedName
        }
        // The turns this device was sent, then its own, less the oldest once there are more than a payload carries.
        let history = Array((recordedTurns + [RecordedTurn(seat: seat, decisions: turnDecisions, start: turnStart)])
            .suffix(Envelope.turnLimit(seatCount: seats.count)))
        let state = Envelope(
            sessionID: sessionID,
            turnNumber: turnNumber + 1,
            seats: seats,
            seatCardBacks: outgoingBacks,
            table: table,
            turnStartTable: history.first?.start,
            turns: history.map { SeatedTurn(seat: $0.seat, decisions: $0.decisions) },
            senderSeat: seat,
            chatSize: chatSize)
        guard let stateData = try? JSONEncoder().encode(state) else {
            print("Error: Failed to encode the \(gameType.rawValue) game state into Data.")
            return
        }

        willSend()
        seatCardBacks = outgoingBacks
        turnNumber += 1
        turnStartTable = nil
        turnDecisions = []
        recordedTurns = history
        hasUndeliveredMove = false
        SessionRecords.remove(stashKey(sessionID))
        SessionRecords.set(stateData, forKey: lastSentKey(sessionID))
        remember(state, isFromMe: true)
        // What is still animating of this turn now belongs to a turn that has been sent. If the extension closes first
        // (it always does on a send with VoiceOver, Switch Control, AssistiveTouch or Speak Selection on), the next
        // open plays the rest of it: the player is shown how their own move came out.
        for waiting in pendingSteps where places[waiting.id]?.turn == turnNumber { places[waiting.id]?.count = localStepCount }
        localStepCount = 0
        saveWatched()

        // Deferred a tick, like Crazy 8s, so SwiftUI applies the queued steps before MVC can collapse the extension.
        let type = gameType
        Task { @MainActor [weak self] in
            self?.onTurnCompleted?(stateData, type)
        }
    }

    // MARK: - A move that didn't go out (MoveResending)

    private struct PayloadHeader: Decodable {
        let sessionID: UUID
        let turnNumber: Int
    }

    /// Messages sent the move. Until the extension is next launched, being handed an older message of this game is
    /// Messages being behind, not the move being lost.
    func moveWasSent(_ stateData: Data) {
        guard let sent = try? JSONDecoder().decode(PayloadHeader.self, from: stateData) else { return }
        confirmedSends[sent.sessionID] = max(confirmedSends[sent.sessionID] ?? Int.min, sent.turnNumber)
        if sessionID == sent.sessionID, turnNumber <= sent.turnNumber { hasUndeliveredMove = false }
    }

    /// The move never reached the conversation: the send failed, or it was waiting in the input field (as it does
    /// for assistive-tech users) and was deleted from there. The move is kept: the player is offered to send it again.
    func moveWasNotSent(_ stateData: Data) {
        guard let unsent = try? JSONDecoder().decode(PayloadHeader.self, from: stateData) else { return }
        if let confirmed = confirmedSends[unsent.sessionID], confirmed <= unsent.turnNumber {
            confirmedSends[unsent.sessionID] = nil //it had only got as far as the input field
        }
        guard sessionID == unsent.sessionID, turnNumber == unsent.turnNumber,
              SessionRecords.data(forKey: lastSentKey(unsent.sessionID)) != nil else { return }
        hasUndeliveredMove = true
    }

    /// Sends this device's last move again: the same payload, so a copy that did arrive after all changes nothing for anyone.
    func resendLastMove() {
        guard hasUndeliveredMove, let sessionID, let stateData = SessionRecords.data(forKey: lastSentKey(sessionID)) else { return }
        hasUndeliveredMove = false
        let type = gameType
        Task { @MainActor [weak self] in
            self?.isResending = true //the move's own summary is gone by now: the message takes the standard caption
            self?.onTurnCompleted?(stateData, type)
            self?.isResending = false
        }
    }

    /// The join never reached the conversation (same causes as a move). The seat is given back and the Join button
    /// returns, unless the game has moved on since: then a later message already carries the seat, or settled it.
    func joinWasNotSent(_ stateData: Data) {
        guard let unsent = try? JSONDecoder().decode(PayloadHeader.self, from: stateData),
              let join = unconfirmedJoin, join.joined.sessionID == unsent.sessionID, join.joined.turnNumber == unsent.turnNumber else { return }
        unconfirmedJoin = nil
        SessionRecords.remove(joinRecordKey(unsent.sessionID))
        guard sessionID == unsent.sessionID, turnNumber == unsent.turnNumber, seats == join.joined.seats,
              turnDecisions.isEmpty, let identity = localParticipantID else { return }
        newestLoaded[unsent.sessionID] = join.newestBefore
        saveNewest(unsent.sessionID)
        load(join.lobby, as: identity, isExplicitChange: true)
    }

    // MARK: - Per-session records

    private func stashKey(_ sessionID: UUID) -> String { "midTurn_\(sessionID.uuidString)" }
    private func lastSentKey(_ sessionID: UUID) -> String { "\(gameType.rawValue)_lastSent_\(sessionID.uuidString)" }
    private func joinRecordKey(_ sessionID: UUID) -> String { "\(gameType.rawValue)_joined_\(sessionID.uuidString)" }
    private func watchedKey(_ sessionID: UUID) -> String { "\(gameType.rawValue)_watched_\(sessionID.uuidString)" }
    private func quietSeatKey(_ sessionID: UUID) -> String { "\(gameType.rawValue)_tookLastSeat_\(sessionID.uuidString)" }
    private func newestKey(_ sessionID: UUID) -> String { "\(gameType.rawValue)_newest_\(sessionID.uuidString)" }

    private func watched(_ sessionID: UUID) -> Watched? {
        SessionRecords.data(forKey: watchedKey(sessionID)).flatMap { try? JSONDecoder().decode(Watched.self, from: $0) }
    }

    /// Writes down how far this device has watched. The queue says it: everything before the first step still waiting
    /// has been shown. Called whenever a step lands or the queue changes; the record only ever moves forward.
    private func saveWatched() {
        guard let sessionID else { return }
        var now = Watched(through: turnNumber)
        if let first = pendingSteps.first, let place = places[first.id], let count = place.count { //a step of a turn that has been sent
            now = Watched(through: place.turn - 1, next: place.index > 0 ? .init(seat: place.seat, steps: count, shown: place.index) : nil)
        }
        if let before = watched(sessionID) {
            guard now.through >= before.through else { return } //an older message is on screen
            if now.through == before.through, let had = before.next {
                guard let next = now.next, next.seat != had.seat || next.steps != had.steps || next.shown > had.shown else { return }
            } else if now == before {
                return
            }
        }
        setWatched(now, sessionID)
    }

    private func setWatched(_ watched: Watched, _ sessionID: UUID) {
        guard let data = try? JSONEncoder().encode(watched) else { return }
        SessionRecords.set(data, forKey: watchedKey(sessionID))
    }

    /// How many steps of `turn` this device has already shown: 0 unless it is the turn the record was made for.
    private func shownSteps(of turn: Envelope.ReplayedTurn, by watched: Watched?) -> Int {
        guard let watched, watched.through == turn.number - 1, let part = watched.next,
              part.seat == turn.seat, part.steps == turn.steps.count, part.shown > 0, part.shown < part.steps else { return 0 }
        return part.shown
    }

    private struct KeptNewest: Codable {
        let isFromMe: Bool //head to head this device's seat follows from who sent the message
        let state: Envelope
    }

    /// The newest payload of the game this device had loaded before the extension last closed.
    private func savedNewest(_ sessionID: UUID) -> (state: Envelope, isFromMe: Bool)? {
        guard let data = SessionRecords.data(forKey: newestKey(sessionID)),
              let kept = try? JSONDecoder().decode(KeptNewest.self, from: data),
              kept.state.isWellFormed, kept.state.sessionID == sessionID else { return nil }
        return (kept.state, kept.isFromMe)
    }

    /// Writes what `newestLoaded` holds for the game through to disk, if it is a turn of a game that has started,
    /// whoever took it. Anything else there (a lobby, this device's own invite or join) clears the record: it must
    /// not outlive the process.
    private func saveNewest(_ sessionID: UUID) {
        guard let newest = newestLoaded[sessionID], !newest.state.hasOpenSeat, !newest.isFromMe || !newest.state.turns.isEmpty,
              let data = try? JSONEncoder().encode(KeptNewest(isFromMe: newest.isFromMe, state: newest.state)) else {
            SessionRecords.remove(newestKey(sessionID))
            return
        }
        SessionRecords.set(data, forKey: newestKey(sessionID))
    }

    // MARK: - Mid-turn stash

    /// (How far the catch-up got is not part of it: that is written down as it goes, `saveWatched`.)
    private func stashMidTurn() {
        guard let sessionID, mySeat != nil else { return }
        let extra = stashExtra()
        guard !turnDecisions.isEmpty || extra != nil else {
            SessionRecords.remove(stashKey(sessionID))
            return
        }
        let waiting = pendingSteps.filter { places[$0.id]?.count == nil }.count
        let stash = MidTurnStash(turnNumber: turnNumber, decisions: turnDecisions, seenLocalSteps: max(0, localStepCount - waiting), extra: extra)
        if let encoded = try? JSONEncoder().encode(stash) {
            SessionRecords.set(encoded, forKey: stashKey(sessionID))
        }
    }

    func saveMidTurnState(conversationID: String) {
        stashMidTurn()
    }

    /// MessagesViewController calls this when Messages reports a move as sent. Nothing is left to clear by then:
    /// `sendGameState` dropped the turn's stash as it sent it. And the report can come late, when this manager
    /// already holds another game, whose unfinished turn is not to be thrown away.
    func clearMidTurnState(conversationID: String) {}

    /// Takes the local turn up again where it was left: the decisions already made are applied, and those of their
    /// steps that hadn't been shown wait behind whatever is still left of the catch-up (which `load` has queued).
    private func restoreMidTurnStash() {
        guard let sessionID, let seat = mySeat,
              let data = SessionRecords.data(forKey: stashKey(sessionID)),
              let stash = try? JSONDecoder().decode(MidTurnStash.self, from: data) else { return }

        guard stash.turnNumber == turnNumber else {
            // From an older turn: stale. From a newer one: this is an older bubble than the one the stash was made
            // on (Messages handed it back after a relaunch), and the stash is still good for the newest.
            if stash.turnNumber < turnNumber { SessionRecords.remove(stashKey(sessionID)) }
            return
        }

        var localSteps: [Table.Step] = []
        if !stash.decisions.isEmpty, table.actor == seat {
            var next = table
            var applied: [Table.Decision] = []
            for decision in stash.decisions {
                guard next.actor == seat, let more = try? next.apply(decision, by: seat) else { break }
                applied.append(decision)
                localSteps += more
            }
            // A stash never holds a finished turn (that is sent, and the stash dropped): one that would end the turn is not replayed.
            if !applied.isEmpty, next.actor == seat {
                turnStartTable = table
                table = next
                turnDecisions = applied
            } else {
                localSteps = []
            }
        }

        if !localSteps.isEmpty {
            // Nothing of the turn can have been shown while the catch-up before it was still waiting.
            let seen = pendingSteps.isEmpty ? min(max(0, stash.seenLocalSteps), localSteps.count) : 0
            if seen > 0 { displayTable = localSteps[seen - 1].after }
            localStepCount = localSteps.count
            pendingSteps += makePending(Array(placed(localSteps, bySeat: seat, after: 0).dropFirst(seen)))
            stepsGeneration += 1
            stepsResetGeneration += 1
        }
        restoreStashExtra(stash.extra)
    }

    // MARK: - Loading

    private struct VersionProbe: Decodable { let schemaVersion: Int? }

    func loadState(from data: Data, isPlayersTurn: Bool, localParticipantID: UUID = UUID(), is1v1: Bool = false, conversationID: String, isExplicitChange: Bool = false) {
        guard let opened = try? JSONDecoder().decode(Envelope.self, from: data), opened.isWellFormed else {
            // Unreadable. A message that merely arrived leaves the game on screen alone; one that was opened says so,
            // and never leaves another session's game up in its place.
            guard isExplicitChange || sessionID == nil else { return }
            print("Error: Failed to decode the \(gameType.rawValue) game state from data.")
            resetToInit()
            let version = (try? JSONDecoder().decode(VersionProbe.self, from: data))?.schemaVersion ?? 0
            if version > Table.schemaVersion { requiresUpdate = true } else { loadFailed = true }
            return
        }

        // If this device already sent a later turn of the same game, open that instead of the older bubble,
        // so reopening a stale message can't let the player replay a turn and fork the session.
        var state = opened
        var isFromMe = !isPlayersTurn
        var openedBehindOwnMove = false
        var replacesUnsentMove = false
        if let sentData = SessionRecords.data(forKey: lastSentKey(opened.sessionID)),
           let sent = try? JSONDecoder().decode(Envelope.self, from: sentData), sent.isWellFormed {
            if sent.continues(opened) {
                state = sent
                isFromMe = true
                openedBehindOwnMove = true
            } else if sent.turnNumber == opened.turnNumber, sent.seats == opened.seats, sent.table != opened.table {
                // The same turn, played differently: this device's move never went out, and the player took the turn
                // again on their other device. The one in the conversation is the game. Ours is not offered again,
                // or it would replace a move the others may already have answered.
                let isWaitingToBeSent = sessionID == opened.sessionID && turnNumber == opened.turnNumber && hasUndeliveredMove
                if isExplicitChange || isWaitingToBeSent {
                    SessionRecords.remove(lastSentKey(opened.sessionID))
                    replacesUnsentMove = isWaitingToBeSent
                    if watched(opened.sessionID)?.through ?? Int.min <= opened.turnNumber {
                        setWatched(Watched(through: opened.turnNumber - 1), opened.sessionID) //what was shown of that turn was ours
                    }
                }
            } else if sent.turnNumber == opened.turnNumber, sent.seats == opened.seats, sessionID == opened.sessionID, turnNumber == opened.turnNumber {
                hasUndeliveredMove = false //the very move that was waiting to be sent again is in the conversation after all
            }
        }
        // Likewise if a later turn has already been loaded here (it arrived while the game was open, and Messages
        // is now handing back the message that was tapped before it): that one is the game.
        let known = newestLoaded[opened.sessionID] ?? savedNewest(opened.sessionID)
        if let newest = known, newest.state.continues(state) {
            state = newest.state
            isFromMe = newest.isFromMe
            openedBehindOwnMove = false
        }

        let identity = state.localIdentity(for: localParticipantID, isFromMe: isFromMe)
        guard load(state, as: identity, isExplicitChange: isExplicitChange, replacingUnsentMove: replacesUnsentMove) else { return }
        remember(state, isFromMe: isFromMe)
        if isExplicitChange {
            // The bubble that was opened is older than this device's own last move. Unless Messages confirmed sending
            // it since this launch (then Messages is only handing back a message from before), it never went out.
            hasUndeliveredMove = openedBehindOwnMove && (confirmedSends[state.sessionID] ?? Int.min) < state.turnNumber
        } else if !openedBehindOwnMove {
            hasUndeliveredMove = false //a newer message arrived while the game was open
        }
    }

    /// Keeps `state` as the newest this device knows of its game, unless what it already knows continues it.
    private func remember(_ state: Envelope, isFromMe: Bool) {
        if let known = newestLoaded[state.sessionID], known.state.continues(state) { return }
        if newestLoaded.count >= 8, newestLoaded[state.sessionID] == nil { newestLoaded.removeAll() } // a handful of games at most
        newestLoaded[state.sessionID] = (state, isFromMe)
        saveNewest(state.sessionID)
    }

    /// Returns false if the payload was ignored (an older or repeated message for the game on screen, or one for another game).
    @discardableResult
    private func load(_ incoming: Envelope, as identity: UUID, isExplicitChange: Bool, replacingUnsentMove: Bool = false) -> Bool {
        let isInitialLoad = (self.sessionID == nil) //is the game manager currently empty? (user is on main menu and hasnt tapped a bubble yet)
        let isSameSession = (self.sessionID == incoming.sessionID) //is this the game we are already looking at?
        let isNewTurn = incoming.turnNumber > self.turnNumber //is it a newer turn than what we have in memory?
        // Two people joined from the same lobby message: every device settles on the same one of the two.
        let isConcurrentWinner = isSameSession &&
                                    (incoming.turnNumber == self.turnNumber) &&
                                    (incoming.seats.map { $0.uuidString }.joined() > self.seats.map { $0.uuidString }.joined())

        guard isExplicitChange || isInitialLoad || (isSameSession && isNewTurn) || isConcurrentWinner || replacingUnsentMove else {
            return false
        }
        let inPlace = isSameSession && !isExplicitChange
        let previousTable = table
        let previousTurn = turnNumber
        let wasAnimating = !pendingSteps.isEmpty
        if isExplicitChange { resetToInit() }

        var state = incoming
        var seat = state.seats.firstIndex(of: identity)

        // A record of having joined (it holds the join's turn number), with no seat to show for it. In a lobby as new
        // as the join, someone else's join landed on top of ours. In an older one, ours never left this device.
        // Either way the Join button comes back; only the first is told as two people joining at once.
        let joinRecord = joinRecordKey(state.sessionID)
        var wasOverwritten = false
        if seat == nil, let record = SessionRecords.data(forKey: joinRecord) {
            if state.hasOpenSeat {
                let joinTurn = String(data: record, encoding: .utf8).flatMap { Int($0) }
                wasOverwritten = joinTurn.map { state.turnNumber >= $0 } ?? true
                if !wasOverwritten { SessionRecords.remove(joinRecord) }
            } else {
                SessionRecords.remove(joinRecord) //the table filled without us: watch instead
            }
        }

        // The last seat of a table that has exactly one person left to fill it is taken without a message: it is
        // the seat that acts first, so that person's first move is what tells everyone the game has begun. It is
        // still taken with the Join button (`joinGame`), once: opening the bubble alone must not seat anyone, or a
        // second device of someone already seated would take the seat meant for the person still missing.
        // (With more people than seats, two could take it at once, so there the join is a message and it decides.)
        let quietSeat = quietSeatKey(state.sessionID)
        if seat == nil, SessionRecords.data(forKey: quietSeat) != nil {
            if state.lastSeatNeedsNoMessage, let joined = state.joined(by: identity, cardBack: CurrentTheme.shared.selectedName) {
                state = joined
                seat = state.seats.firstIndex(of: identity)
                wasOverwritten = false
            } else if !state.hasOpenSeat {
                SessionRecords.remove(quietSeat) //someone else filled the table first: watch instead
            }
        }

        self.sessionID = state.sessionID
        self.turnNumber = state.turnNumber
        self.seats = state.seats
        self.mySeat = seat
        self.localParticipantID = identity
        self.is1v1 = state.isHeadToHead
        self.chatSize = state.chatSize
        self.seatCardBacks = state.cardBacks
        self.requiresUpdate = state.schemaVersion > Table.schemaVersion
        self.loadFailed = false
        self.table = state.table
        self.turnStartTable = nil
        self.turnDecisions = []
        self.localStepCount = 0
        didLoad(keepingInput: inPlace)

        // Joining phase: unclaimed seats remain
        if state.hasOpenSeat {
            self.isJoiningPhase = true
            self.pendingJoinState = state
            self.joinWasOverwritten = wasOverwritten
            self.recordedTurns = []
            replaceQueue(displaying: table, with: [])
            #if DEBUG
            simQueuedTurns = []
            simQueuedStepCounts = []
            #endif
            return true
        }

        // The game has started!
        self.isJoiningPhase = false
        self.pendingJoinState = nil
        self.joinWasOverwritten = false

        // The payload's recent turns, played out again. Which of them this device still has to show:
        //  - a message for the game on screen picks up from the table already in memory, wherever that is in them;
        //  - a bubble being opened picks up at the first step this device has not shown.
        let replayed = state.replayedTurns()
        self.recordedTurns = replayed.map { RecordedTurn(seat: $0.seat, decisions: $0.decisions, start: $0.start) }
        let watched = watched(state.sessionID)
        var firstUnseen = replayed.count
        var continuesShownTurn = false
        // The turn after the one on screen, by its number; failing that, the last one that began on that table. (A table can
        // come back: in Idiot a pile is picked up and the same cards are played again, and the turns between were all watched.)
        let nextOnScreen = replayed.firstIndex { $0.number == previousTurn + 1 && $0.start == previousTable }
            ?? (previousTable == state.table ? nil : replayed.lastIndex { $0.start == previousTable })
        if inPlace, let index = nextOnScreen {
            firstUnseen = index
            continuesShownTurn = wasAnimating
        } else if !(inPlace && previousTable == state.table) {
            firstUnseen = replayed.firstIndex { $0.number > watched?.through ?? Int.min } ?? replayed.count
        }
        let unseen = replayed[firstUnseen...]
        var steps = unseen.flatMap { turn in
            turn.steps.enumerated().map { ($1, StepPlace(turn: turn.number, seat: turn.seat, index: $0, count: turn.steps.count)) as PlacedStep }
        }
        var start = unseen.first?.start ?? table
        // The first of them may have been shown in part.
        var alreadyShown = 0
        if !continuesShownTurn, let first = unseen.first {
            alreadyShown = shownSteps(of: first, by: watched)
            if alreadyShown > 0 {
                start = first.steps[alreadyShown - 1].after
                steps.removeFirst(alreadyShown)
            }
        }
        #if DEBUG
        simQueuedTurns = unseen.map(\.number)
        simQueuedStepCounts = unseen.map(\.steps.count)
        if alreadyShown > 0 { simQueuedStepCounts[0] -= alreadyShown }
        #endif

        if continuesShownTurn {
            enqueue(steps) //behind the turn still animating, which ends exactly where these begin
        } else {
            replaceQueue(displaying: start, with: steps)
        }
        saveWatched()

        if seat != nil, !continuesShownTurn { restoreMidTurnStash() }
        return true
    }

    private func resetToInit() {
        self.sessionID = nil
        self.turnNumber = 0
        self.seats = []
        self.mySeat = nil
        self.localParticipantID = nil
        self.is1v1 = false
        self.chatSize = nil
        self.seatCardBacks = []
        self.isJoiningPhase = false
        self.isSettlingAfterJoin = false
        self.joinWasOverwritten = false
        self.pendingJoinState = nil
        self.table = placeholderTable
        self.displayTable = placeholderTable
        self.pendingSteps = []
        self.stepsGeneration += 1
        self.stepsResetGeneration += 1
        self.turnStartTable = nil
        self.turnDecisions = []
        self.recordedTurns = []
        self.places = [:]
        self.localStepCount = 0
        self.requiresUpdate = false
        self.loadFailed = false
        self.hasUndeliveredMove = false
        self.hasPerformedInitialLoad = false
        self.hasRevealedGameEnd = false
        didLoad(keepingInput: false)
    }

    // MARK: - Creating and joining

    /// `chat` is everyone in the conversation, the creator first (two entries in a two-person chat, and when texting yourself).
    func createNewGameState(seats chat: [UUID]) -> Data? {
        guard let creator = chat.first, let count = seatCount(forChatOf: chat.count), count >= 2 else { return nil }
        var seed = UInt64.random(in: 0..<(1 << 53)) //JSON-number safe
        #if DEBUG
        if SimRandom.isSeeded { seed = SimRandom.next() % (1 << 53) } // a table tester's games are repeatable from its seed
        #endif
        let newTable = newTable(seatCount: count, seed: seed)
        guard newTable.seatCount == count, newTable.isWellFormed else { return nil }
        let firstActor = min(max(newTable.actor ?? 0, 0), count - 1)

        let headToHead = chat.count <= 2 && count == 2
        // Head to head the other player moves first, so opening the invite is all it takes to start.
        let creatorSeat = headToHead ? 1 - firstActor : SeatedLobby.claimOrder(seatCount: count, firstActor: firstActor)[0]
        var seatList = headToHead ? SeatedLobby.headToHeadSeats : Array(repeating: SeatedLobby.unclaimedSeat, count: count)
        if !headToHead { seatList[creatorSeat] = creator }
        var initialBacks = Array(repeating: "cardBackRed", count: count)
        initialBacks[creatorSeat] = CurrentTheme.shared.selectedName

        let initialState = Envelope(
            sessionID: UUID(),
            turnNumber: 0,
            seats: seatList,
            seatCardBacks: initialBacks,
            table: newTable,
            senderSeat: creatorSeat,
            chatSize: chat.count)
        guard let data = try? JSONEncoder().encode(initialState) else { return nil }
        self.is1v1 = headToHead //MessagesViewController writes it into the invite's URL
        return data
    }

    /// The Join button. The last seat of a table with one person left to fill it is taken on this device only
    /// (see `load`), as is any seat with `shouldBroadcast: false`; every other join is a message.
    func joinGame(shouldBroadcast: Bool = true) {
        guard let state = pendingJoinState,
              let lpID = localParticipantID,
              let joined = state.joined(by: lpID, cardBack: CurrentTheme.shared.selectedName),
              let joinData = try? JSONEncoder().encode(joined) else { return }
        let isMessage = shouldBroadcast && !state.lastSeatNeedsNoMessage

        joinWasOverwritten = false
        pendingJoinState = nil
        if isMessage {
            SessionRecords.set(Data(String(joined.turnNumber).utf8), forKey: joinRecordKey(state.sessionID))
            unconfirmedJoin = (joined, state, newestLoaded[state.sessionID])
        } else if state.lastSeatNeedsNoMessage {
            SessionRecords.set(Data([1]), forKey: quietSeatKey(state.sessionID)) //so reopening the bubble keeps the seat
        }
        load(joined, as: lpID, isExplicitChange: false)
        if isMessage {
            remember(joined, isFromMe: true)
            onJoinCompleted?(joinData, gameType)
        }

        if isJoiningPhase {
            isSettlingAfterJoin = true
            Task { @MainActor in
                try? await Task.sleep(nanoseconds: 2_000_000_000) // 2s
                self.isSettlingAfterJoin = false
            }
        }
    }

    // MARK: - TableSim (debug builds only): what is the same for every game

    #if DEBUG
    /// The turn numbers whose steps the last load queued to be shown.
    private(set) var simQueuedTurns: [Int] = []
    /// How many steps of each of them it queued (fewer than the turn has, for a turn already shown in part).
    private(set) var simQueuedStepCounts: [Int] = []
    var simTurnNumber: Int { turnNumber }
    var simSeats: [UUID] { seats }
    var simIsHeadToHead: Bool { is1v1 }
    var simActors: [UUID] {
        if !lobbyIsFull { return [SeatedLobby.unclaimedSeat] }
        guard !table.isOver, let actor = table.actor, seats.indices.contains(actor) else { return [] }
        return [seats[actor]]
    }
    var simLocalSeatActs: Bool { lobbyIsFull && !table.isOver && mySeat != nil && table.actor == mySeat }
    var simIsGameOver: Bool { table.isOver }
    var simLocalPlayerWon: Bool { displayPlayerHasWon }
    var simHasUndeliveredMove: Bool { hasUndeliveredMove }
    var simLoadFailed: Bool { loadFailed }
    var simPendingStepCount: Int { pendingSteps.count }
    var simMidTurnDecisionCount: Int { turnDecisions.count }
    /// What the game would stash. The harness compares it before a close and after the reopen, so input that a
    /// game's `stashExtra()` leaves out is invisible to that check: a game whose views hold picked input anywhere
    /// else overrides this to describe all of it (Whot does).
    var simPendingInput: Data? { stashExtra() }
    func simResend() { resendLastMove() }
    func simSendFailed(_ stateData: Data) { moveWasNotSent(stateData) }
    func simSendSucceeded(_ stateData: Data) { moveWasSent(stateData) }
    func simJoinFailed(_ stateData: Data) { joinWasNotSent(stateData) }
    func simSkipAnimations() { skipPendingSteps() }
    func simCommitNextStep() -> Bool {
        guard let first = pendingSteps.first else { return false }
        commitStep(id: first.id)
        return true
    }
    func simQueueDidEmpty() {
        hasPerformedInitialLoad = true
        revealGameEndIfNeeded()
    }
    private var simDevice = 0
    private var simDeviceMemories: [Int: (newest: [UUID: (state: Envelope, isFromMe: Bool)], confirmed: [UUID: Int])] = [:]
    func simSwitchDevice(to device: Int) {
        guard device != simDevice else { return }
        simDeviceMemories[simDevice] = (newestLoaded, confirmedSends)
        newestLoaded = simDeviceMemories[device]?.newest ?? [:]
        confirmedSends = simDeviceMemories[device]?.confirmed ?? [:]
        unconfirmedJoin = nil //the harness settles a join before it changes device
        simDevice = device
    }
    func simProcessWasKilled(on device: Int) {
        if device == simDevice {
            newestLoaded = [:]
            confirmedSends = [:]
            unconfirmedJoin = nil
        } else {
            simDeviceMemories[device] = nil
        }
    }
    #endif
}

// MARK: - Per-session records

/// The small things a device remembers about each game it has played in (its mid-turn stash, its last sent move,
/// the newest turn it has loaded, that it joined, how far it has watched), kept in the standard defaults under
/// keys that end in the session's id. Only the most recently touched sessions are kept, so a long history of games
/// doesn't pile up there.
enum SessionRecords {
    private static let indexKey = "tableSessionRecordKeys"
    private static let orderKey = "tableSessionRecordOrder"
    private static let sessionLimit = 40

    static func data(forKey key: String) -> Data? {
        UserDefaults.standard.data(forKey: key)
    }

    static func set(_ data: Data, forKey key: String) {
        UserDefaults.standard.set(data, forKey: key)
        touch(key)
    }

    static func remove(_ key: String) {
        UserDefaults.standard.removeObject(forKey: key)
    }

    /// Notes the key under its session, and forgets every record of the sessions that fell off the end of the list.
    private static func touch(_ key: String) {
        guard let session = key.split(separator: "_").last.map(String.init) else { return }
        let defaults = UserDefaults.standard
        var index = defaults.dictionary(forKey: indexKey) as? [String: [String]] ?? [:]
        var order = defaults.stringArray(forKey: orderKey) ?? []
        let known = index[session] ?? []
        if known.contains(key), order.last == session { return } //nothing new to note
        if !known.contains(key) { index[session] = known + [key] }
        if order.last != session {
            order.removeAll { $0 == session }
            order.append(session)
        }
        while order.count > sessionLimit {
            let old = order.removeFirst()
            index[old]?.forEach { defaults.removeObject(forKey: $0) }
            index[old] = nil
        }
        defaults.set(index, forKey: indexKey)
        defaults.set(order, forKey: orderKey)
    }
}

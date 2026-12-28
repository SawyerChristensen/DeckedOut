import Foundation

// One chat's worth of people playing one game through the real manager, with no views and no
// Messages: every payload a device would send is handed to the next device as its message would be.
// The manager is a singleton, so the harness is one device at a time (as TableSim's hot seat is):
// it becomes a participant, opens a message as them, and swaps the per-session defaults with them.

struct Options {
    var games = 200
    var chatSizes: [Int] = [2, 3, 4, 5, 6]
    var seed: UInt64 = 1
    var verbose = false
    var messageCap = 6000
    var stopOnFailure = false
    /// The extra checks (out-of-turn taps, repeated and stale deliveries, stale bubbles, join races,
    /// closing mid-turn). Off, the harness only plays each game straight through.
    var chaos = true
    /// Among the extra checks: opening copies of real messages with numbers and lists tampered with.
    var tampering = true
}

/// What the harness was doing, for the line printed if the process dies there (a Swift trap can't be caught, and
/// one in the extension takes a bubble down for everyone who opens it).
enum CrashNote {
    static let buffer: UnsafeMutablePointer<CChar> = {
        let pointer = UnsafeMutablePointer<CChar>.allocate(capacity: 1024)
        pointer.initialize(repeating: 0, count: 1024)
        return pointer
    }()
    static func set(_ text: String) {
        let bytes = Array(text.utf8.prefix(1000))
        for (index, byte) in bytes.enumerated() { buffer[index] = CChar(bitPattern: byte) }
        buffer[bytes.count] = 0
    }
    static func install() {
        _ = buffer
        for number in [SIGTRAP, SIGILL, SIGSEGV, SIGBUS, SIGABRT] {
            signal(number) { _ in
                let lead = "\nCRASHED "
                _ = lead.withCString { write(2, $0, strlen($0)) }
                _ = write(2, CrashNote.buffer, strlen(CrashNote.buffer))
                _ = write(2, "\nFAILED\n", 8)
                _exit(133)
            }
        }
    }
}

struct Envelope {
    enum Kind: String { case invite, join, move }
    let seq: Int
    let sender: Int
    let kind: Kind
    let data: Data
    let is1v1: Bool
    let turnNumber: Int
    let session: String
    var urlLength: Int { 40 + (data.count + 2) / 3 * 4 } // ?is1v1=…&gameType=…&gameState=<base64>
}

enum Outcome: String, CaseIterable {
    case completed          // played to the end and every check passed
    case notCreatable       // createNewGameState returned nil for this chat size
    case deadLobby          // more seats than people: the lobby can never fill
    case failed             // a stall, a fork, a disagreement, a refused check
}

struct GameReport {
    var outcome: Outcome = .completed
    var failures: [String] = []
    var messages = 0
    var joins = 0
    var actions = 0
    var maxURLLength = 0
    var seats = 0
    var result = ""
    var headToHead = false
    var lostSends = 0        // moves that never left the device and had to be sent again
    var lostDevices = 0      // times a participant came back with none of its saved records
    var catchUps = 0         // opens that had more than one turn to show
    var closedAfterArrivals = 0 // times someone closed part of the way through a move that had arrived as they watched
    var ownMovesOutOfReach = 0 // times a sender came back to a move of theirs they hadn't seen land, and no payload carried it any more
}

@MainActor
final class TableRun {
    typealias Engine = any (GameEngine & TableSimPlayable)
    static let unclaimedSeat = UUID(uuidString: "00000000-0000-0000-0000-000000000000")!

    let engine: Engine
    let gameType: GameType
    let players: Int
    let options: Options
    var messages: [Envelope] = []
    var report = GameReport()
    private var stashes: [Int: [String: Any]] = [:]
    private var trace: [String] = []
    private var aborted = false
    /// The next move a manager sends never reaches the conversation.
    private var loseNextMove = false
    private var lostMove: Data?
    /// Likewise the next join.
    private var loseNextJoin = false
    private var lostJoin: Data?
    /// Who has pressed Join. Nobody else may ever be seated: opening a bubble is not joining.
    private var tappedJoin: Set<Int> = []
    /// The newest turn each participant has been shown in full (or sent).
    private var shownThrough: [Int: Int] = [:]
    /// The turn each participant had been shown part of when they closed, their own or anyone else's, and how many
    /// of its steps were left. (Their own move, sent and closed on at once, is here with all of its steps.)
    private var partway: [Int: (turn: Int, steps: Int)] = [:]
    /// Participants whose saved records were wiped since they last sent: a device like that can't know a bubble is stale.
    private var wipedSinceSend: Set<Int> = []
    /// No catch-up accounting across a staged race or a lost device.
    private var catchUpUnknown: Set<Int> = []
    /// The turn each participant's running extension was told Messages had sent (gone when its process is killed).
    private var confirmedInProcess: [Int: Int] = [:]

    init(engine: Engine, gameType: GameType, players: Int, options: Options) {
        self.engine = engine
        self.gameType = gameType
        self.players = players
        self.options = options
    }

    static func uuid(_ participant: Int) -> UUID {
        UUID(uuidString: String(format: "5EA7%04X-0000-4000-8000-000000000000", participant + 1))!
    }
    private func participant(of id: UUID) -> Int? { (0..<players).first { Self.uuid($0) == id } }
    private func back(_ participant: Int) -> String { "simBack\(participant)" }
    private func names(_ ids: [UUID]) -> String {
        "[" + ids.map { $0 == Self.unclaimedSeat ? "open seat" : participant(of: $0).map { "P\($0)" } ?? "someone not in the chat" }.joined(separator: ", ") + "]"
    }

    private func note(_ line: String) {
        trace.append(line)
        if trace.count > 400 { trace.removeFirst(trace.count - 400) }
        if options.verbose { print("    " + line) }
    }

    private func fail(_ what: String) {
        report.outcome = .failed
        report.failures.append(what)
        aborted = true
        note("FAIL " + what)
    }

    /// Who the game is waiting on. Head to head the seats aren't participants: a message goes out exactly when
    /// the turn passes, so it is whoever didn't send the newest one.
    private func waitingParticipants() -> [Int] {
        if engine.simIsHeadToHead {
            guard !engine.simIsGameOver, let last = messages.last else { return [] }
            return players >= 2 ? [1 - last.sender] : [0]
        }
        return engine.simActors.compactMap { participant(of: $0) }
    }

    /// Lets the manager's deferred work (its `Task { @MainActor in … }` sends and silent joins) run.
    private func settle() async {
        for _ in 0..<4 { await Task.yield() }
    }

    // MARK: Messages

    /// Whatever a manager sends while it is being shown a tampered message goes nowhere.
    private var tampering = false

    private func post(_ kind: Envelope.Kind, _ data: Data) {
        if tampering { return }
        if kind == .move, loseNextMove {
            loseNextMove = false
            lostMove = data
            report.lostSends += 1
            note("P\(Harness.identity)'s move never left the device")
            return
        }
        if kind == .join, loseNextJoin {
            loseNextJoin = false
            lostJoin = data
            report.lostSends += 1
            note("P\(Harness.identity)'s join never left the device")
            return
        }
        if kind == .move {
            wipedSinceSend.remove(Harness.identity)
        }
        let json = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
        let turn = json?["turnNumber"] as? Int ?? -1
        let session = json?["sessionID"] as? String ?? ""
        let envelope = Envelope(seq: messages.count + 1, sender: Harness.identity, kind: kind, data: data,
                                is1v1: engine.is1v1, turnNumber: turn, session: session)
        if json == nil { fail("\(kind.rawValue) #\(envelope.seq) from P\(Harness.identity) isn't a JSON object") }
        if let last = messages.last {
            if session != last.session { fail("#\(envelope.seq) changed the session id") }
            if kind == .move, turn <= last.turnNumber, !raceInProgress {
                fail("FORK: P\(Harness.identity) sent turn \(turn) after turn \(last.turnNumber) was already sent (#\(last.seq) by P\(last.sender))")
            }
        }
        messages.append(envelope)
        if turn >= 0 {
            // A move counts as shown to its own sender once its steps have played out (`drain`). A sender who closes
            // at once (as the extension does on every send with VoiceOver or AssistiveTouch on) has still to be shown
            // how their own move came out: the next cold open must queue that turn again.
            let shown = kind == .move && engine.simPendingStepCount > 0 ? turn - 1 : turn
            shownThrough[Harness.identity] = max(shownThrough[Harness.identity] ?? -1, shown)
            partway[Harness.identity] = kind == .move && engine.simPendingStepCount > 0 ? (turn, engine.simPendingStepCount) : nil
        }
        // Messages reports the send as done, unless the extension was closed before it could (chaos only).
        if kind == .move, !options.chaos || SimRandom.chance(5, in: 6) {
            engine.simSendSucceeded(data)
            confirmedInProcess[Harness.identity] = turn
        }
        report.messages += 1
        if kind == .join { report.joins += 1 }
        report.maxURLLength = max(report.maxURLLength, envelope.urlLength)
        note("#\(envelope.seq) \(kind.rawValue) by P\(Harness.identity) turn=\(turn) url≈\(envelope.urlLength) | \(engine.simSummary)")
    }
    private var raceInProgress = false

    private func wire() {
        engine.onTurnCompleted = { [weak self] data, _ in self?.post(.move, data) }
        if let group = engine as? any GroupChatCapable {
            group.onJoinCompleted = { [weak self] data, _ in self?.post(.join, data) }
        }
    }

    /// Each participant is a different device with its own record of what it joined, sent and won,
    /// all kept in the defaults under the game's session.
    private func become(_ participant: Int) {
        guard participant != Harness.identity else { return }
        if let session = messages.first?.session, !session.isEmpty {
            let defaults = UserDefaults.standard
            let mine = defaults.dictionaryRepresentation().filter { $0.key.contains(session) }
            stashes[Harness.identity] = mine
            mine.keys.forEach { defaults.removeObject(forKey: $0) }
            stashes[participant]?.forEach { defaults.set($0.value, forKey: $0.key) }
        }
        Harness.identity = participant
        engine.simSwitchDevice(to: participant)
        CurrentTheme.shared.selectedName = back(participant)
    }

    private func load(_ envelope: Envelope, explicit: Bool) {
        // Texting yourself, every message also arrives as a received copy, and that is the one a tester taps:
        // it is never "from me", which is how one person plays both sides of a two-player game.
        engine.loadState(from: envelope.data, isPlayersTurn: players <= 1 ? true : envelope.sender != Harness.identity,
                         localParticipantID: Self.uuid(Harness.identity), is1v1: envelope.is1v1,
                         conversationID: Self.uuid(Harness.identity).uuidString, isExplicitChange: explicit)
    }

    /// Opens message `seq` as `participant`. In place = the game was already open on the message
    /// before when this one arrived (`didReceive`); otherwise the bubble is tapped open.
    private func open(_ participant: Int, _ seq: Int, inPlace: Bool = false) async {
        become(participant)
        wire()
        let envelope = messages[seq - 1]
        if inPlace, seq >= 2, messages[seq - 2].kind == .move, envelope.kind == .move {
            load(messages[seq - 2], explicit: true)
            await settle()
            if SimRandom.chance(1, in: 2) { drain() } // the earlier move had finished animating, or hadn't
            load(envelope, explicit: false)
            if options.chaos, SimRandom.chance(1, in: 3) {
                // Collapsing and expanding again reloads the selected message, and Messages doesn't move the
                // selection when a new message arrives: the game is handed the message from before, as a fresh open.
                await settle()
                note("P\(participant) collapses and expands; Messages hands back #\(seq - 1), the message tapped earlier")
                load(messages[seq - 2], explicit: true)
            }
        } else {
            load(envelope, explicit: true)
        }
        await settle()
    }

    /// The view's part: each waiting animation step is applied in order, or all at once (Skip).
    private func drain() {
        if SimRandom.chance(1, in: 4) {
            engine.simSkipAnimations()
        } else {
            var guardCount = 0
            while engine.simCommitNextStep() {
                guardCount += 1
                if guardCount > 5000 { fail("the animation queue never emptied"); break }
            }
        }
        engine.simQueueDidEmpty()
        partway[Harness.identity] = nil
        if engine.simTurnNumber >= 0 { shownThrough[Harness.identity] = max(shownThrough[Harness.identity] ?? -1, engine.simTurnNumber) }
    }

    // MARK: A game

    func play() async -> GameReport {
        Harness.identity = 0
        engine.simSwitchDevice(to: 0)
        for device in 0..<max(players, 1) { processWasKilled(device) } // every game starts on fresh processes
        CurrentTheme.shared.selectedName = back(0)
        WinTracker.shared.recorded = [:]
        wire()
        let chat = players <= 1 ? [Self.uuid(0), Self.uuid(0)] : (0..<players).map(Self.uuid)
        guard let invite = engine.createNewGameState(seats: chat) else {
            report.outcome = .notCreatable
            return report
        }
        post(.invite, invite)
        await settle()

        // Nothing is loaded on the creator's own device after an invite: the next person opens it.
        var next = players > 1 ? 1 : 0
        while !aborted {
            if messages.count >= options.messageCap {
                fail("no end after \(messages.count) messages")
                break
            }
            let seq = messages.count
            if options.chaos { await probes(before: next, seq: seq) }
            if aborted { break }

            if options.chaos, options.tampering, SimRandom.chance(1, in: 40) { await tamper(seq, as: next) }
            if options.chaos, SimRandom.chance(1, in: 14) { loseDevice(next) }
            let inPlace = options.chaos && SimRandom.chance(1, in: 3)
            await open(next, seq, inPlace: inPlace)
            checkSeatTookATap(next, seq)
            if !inPlace { checkCatchUp(next, seq) }
            if options.chaos, SimRandom.chance(1, in: 6) { await redeliver(seq) }
            if options.chaos, SimRandom.chance(1, in: 10) { loseNextMove = true }
            let sent = await takeTurn()
            loseNextMove = false
            if aborted { break }
            if !sent {
                if engine.simIsGameOver { break }
                await explainStall(next, seq)
                break
            }
            if !options.chaos || SimRandom.chance(3, in: 4) {
                drain(); await settle() // the sender watches their own move land,
            } else if SimRandom.chance(1, in: 2), engine.simPendingStepCount > 1 {
                // or part of it,
                let watched = 1 + SimRandom.below(engine.simPendingStepCount - 1)
                for _ in 0..<watched { _ = engine.simCommitNextStep() }
                partway[Harness.identity]?.steps -= watched
                note("P\(Harness.identity) watches \(watched) step(s) of their move and closes with \(engine.simPendingStepCount) still to come")
            } // or closes at once
            if engine.simIsGameOver { break }
            guard let following = await whoIsNext() else { break }
            next = following
        }

        if report.outcome == .completed { await finalTour() }
        // A failed game's last send is still on its way: let it land here and not in the next game.
        if report.outcome == .failed { await settle() }
        if report.outcome == .failed { report.failures.append("trace:\n      " + trace.suffix(options.verbose ? 60 : 14).joined(separator: "\n      ")) }
        cleanDefaults()
        return report
    }

    /// Acts as the local participant until a message goes out. False if they had nothing to do.
    private func takeTurn() async -> Bool {
        let before = messages.count
        var idle = 0
        var steps = 0
        while messages.count == before, !aborted {
            steps += 1
            if steps > 3000 { fail("P\(Harness.identity) took 3000 actions without the turn ending | \(engine.simSummary)"); break }
            if let group = engine as? any GroupChatCapable, group.isJoiningPhase {
                let unseated = !engine.simSeats.contains(Self.uuid(Harness.identity))
                if options.chaos, unseated, SimRandom.chance(1, in: 5), await raceAJoin() { continue }
                if options.chaos, unseated, SimRandom.chance(1, in: 8) { loseNextJoin = true }
                if unseated { tappedJoin.insert(Harness.identity) }
                group.joinGame(shouldBroadcast: true) // the Join button; does nothing for someone already seated
                await settle()
                loseNextJoin = false // the last seat of a full chat's table is taken without a message: nothing to lose
                if lostJoin != nil { await recoverLostJoin(); continue }
                // A seat taken without a message is only safe when nobody else is left to take it: at a table smaller
                // than the chat, two people would both sit in the last seat and one would be dropped without a word.
                if unseated, messages.count == before, engine.simSeats.contains(Self.uuid(Harness.identity)), engine.simSeats.count != players {
                    fail("QUIET SEAT AT AN OPEN TABLE: P\(Harness.identity) took a seat with no message in a chat of \(players) at a table of \(engine.simSeats.count) | \(engine.simSummary)")
                    break
                }
                if messages.count != before { break }
            }
            drain()
            if let action = engine.simAutoplay() {
                report.actions += 1
                idle = 0
                note("P\(Harness.identity): \(action)")
                // A game's own self-play can try a tap the game has to refuse (an illegal card, a second confirm) and
                // says so by answering "BUG: ..." if the game took it.
                if action.hasPrefix("BUG:") { fail("\(action) | \(engine.simSummary)"); break }
                await settle()
                if lostMove != nil { await recoverLostMove(); continue }
                if options.chaos, messages.count == before, SimRandom.chance(1, in: 8) { await closeAndReopen() }
            } else {
                idle += 1
                await settle()
                if idle >= 3 { break }
            }
        }
        return messages.count != before
    }

    /// From the state of the device that just sent, as on TableSim: who the game is waiting on.
    private func whoIsNext() async -> Int? {
        let actors = engine.simActors
        let seats = engine.simSeats
        report.seats = seats.count
        report.headToHead = engine.simIsHeadToHead
        if engine.simIsHeadToHead {
            if let next = waitingParticipants().first { return next }
            fail("after #\(messages.count) the head-to-head game waits on nobody but isn't over | \(engine.simSummary)")
            return nil
        }
        if actors.contains(Self.unclaimedSeat) {
            if let unseated = (0..<players).first(where: { !seats.contains(Self.uuid($0)) }) { return unseated }
            report.outcome = .deadLobby
            report.failures.append("\(seats.filter { $0 == Self.unclaimedSeat }.count) of \(seats.count) seats still open with all \(players) people seated")
            aborted = true
            return nil
        }
        let waitingOn = actors.compactMap { participant(of: $0) }
        if let next = waitingOn.first(where: { $0 != Harness.identity }) ?? waitingOn.first { return next }
        fail("after #\(messages.count) the game waits on \(names(actors)), but nobody like that is in the chat | \(engine.simSummary)")
        return nil
    }

    private func explainStall(_ who: Int, _ seq: Int) async {
        var views: [String] = []
        let stuckSummary = engine.simSummary
        let stuckActors = names(engine.simActors)
        for p in 0..<players {
            await open(p, seq)
            drain()
            views.append("P\(p) sees: waiting on \(names(engine.simActors)) | \(engine.simSummary)")
        }
        fail("STALL at #\(seq): P\(who) opened it and had nothing to do and sent nothing. Their device: waiting on \(stuckActors) | \(stuckSummary)\n      " + views.joined(separator: "\n      "))
    }

    // MARK: Checks along the way

    /// Before the right person opens message `seq`: people who shouldn't be able to do anything.
    private func probes(before next: Int, seq: Int) async {
        let envelope = messages[seq - 1]
        guard envelope.kind == .move else { return }
        // Someone the game isn't waiting on opens the bubble: nothing they tap may send.
        if SimRandom.chance(1, in: 4), players > 1 {
            let actors = Set(waitingParticipants())
            let others = (0..<players).filter { !actors.contains($0) && $0 != next }
            if let other = SimRandom.pick(others) {
                let recordsLost = catchUpUnknown.contains(other)
                await open(other, seq)
                checkCatchUp(other, seq)
                if aborted { return }
                if !recordsLost, engine.simPendingStepCount > 1, SimRandom.chance(1, in: 3) {
                    watchPartAndClose(other, seq)
                } else {
                    drain()
                    let count = messages.count
                    if let action = engine.simAutoplay() {
                        await settle()
                        fail("OUT OF TURN: P\(other) is not who the game waits on after #\(seq), but could act (\(action))\(messages.count != count ? " and it SENT a message" : "") | \(engine.simSummary)")
                    }
                }
            }
        }
        // Someone else is catching up on the message before as this one arrives.
        if !aborted, SimRandom.chance(1, in: 4), seq >= 2, messages[seq - 2].kind == .move {
            let actors = Set(waitingParticipants())
            let others = (0..<players).filter { !actors.contains($0) && $0 != next && $0 != envelope.sender && !catchUpUnknown.contains($0) && (shownThrough[$0] ?? -1) < messages[seq - 2].turnNumber }
            if let other = SimRandom.pick(others) { await watchAsItArrives(other, seq) }
        }
        // The person who just moved taps the bubble they moved from: they mustn't get to move again.
        if !aborted, SimRandom.chance(1, in: 8), seq >= 2, messages[seq - 2].kind == .move, envelope.sender != messages[seq - 2].sender,
           !wipedSinceSend.contains(envelope.sender) {
            let mover = envelope.sender
            await open(mover, seq - 1)
            drain()
            if engine.simHasUndeliveredMove, confirmedInProcess[mover] == envelope.turnNumber {
                fail("FALSE ALARM: P\(mover)'s move #\(seq) was sent and Messages said so, but on being handed #\(seq - 1) again the manager offers to send it again | \(engine.simSummary)")
            }
            let count = messages.count
            if let action = engine.simAutoplay() {
                await settle()
                // More than one tap may be needed before anything is sent: finish the turn if it lets them.
                var taps = 0
                while messages.count == count, taps < 60, engine.simAutoplay() != nil { taps += 1; await settle(); drain() }
                if messages.count != count {
                    fail("STALE BUBBLE: P\(mover) reopened #\(seq - 1), which they had already moved from, and sent another move (\(action))")
                } else {
                    note("P\(mover) could tap on stale #\(seq - 1) (\(action)) but nothing was sent")
                }
            }
        }
    }

    /// What the last load queued: each turn, and how many of its steps.
    private var queuedTurns: [(turn: Int, steps: Int)] { Array(zip(engine.simQueuedTurns, engine.simQueuedStepCounts)).map { (turn: $0.0, steps: $0.1) } }

    /// `participant` watches the next `count` steps of `queue`, which is what is waiting on their screen.
    private func watch(_ count: Int, of queue: inout [(turn: Int, steps: Int)], as participant: Int) {
        for _ in 0..<count {
            guard engine.simCommitNextStep(), let first = queue.first else { return }
            if first.steps > 1 {
                queue[0].steps -= 1
                shownThrough[participant] = max(shownThrough[participant] ?? -1, first.turn - 1)
                partway[participant] = (first.turn, first.steps - 1)
            } else {
                queue.removeFirst()
                shownThrough[participant] = max(shownThrough[participant] ?? -1, first.turn)
                partway[participant] = nil
            }
        }
    }

    /// Someone watches part of what a cold open queued and closes. What they saw must not be shown again, whichever
    /// message they open next, and all the rest must (`checkCatchUp` holds them to what was left).
    private func watchPartAndClose(_ participant: Int, _ seq: Int) {
        let queued = engine.simPendingStepCount
        var queue = queuedTurns
        let watched = 1 + SimRandom.below(queued - 1)
        watch(watched, of: &queue, as: participant)
        closeQuietly(participant)
        note("P\(participant) opens #\(seq), watches \(watched) of \(queued) step(s) and closes")
    }

    private func closeQuietly(_ participant: Int) {
        engine.saveMidTurnState(conversationID: Self.uuid(participant).uuidString)
        if SimRandom.chance(1, in: 2) { processWasKilled(participant) } // Messages kept the extension alive, or didn't
    }

    /// Someone is still catching up on the message before when `seq` arrives while their table is open: it plays
    /// behind what they are watching. They close somewhere in it, and open the bubble again.
    private func watchAsItArrives(_ participant: Int, _ seq: Int) async {
        await open(participant, seq - 1)
        guard engine.simTurnNumber == messages[seq - 2].turnNumber else { return } // they have had #seq already: it can't arrive again
        checkCatchUp(participant, seq - 1)
        guard !aborted, engine.simPendingStepCount > 0 else { drain(); return }
        var queue = queuedTurns
        let first = SimRandom.below(engine.simPendingStepCount)
        watch(first, of: &queue, as: participant)
        load(messages[seq - 1], explicit: false)
        await settle()
        queue += queuedTurns
        guard queue.reduce(0, { $0 + $1.steps }) == engine.simPendingStepCount else {
            fail("LOST STEPS: P\(participant) was watching #\(seq - 1) when #\(seq) arrived; \(queue.map { "\($0.steps) step(s) of turn \($0.turn)" }.joined(separator: ", ")) should be waiting, and \(engine.simPendingStepCount) are | \(engine.simSummary)")
            return
        }
        let second = SimRandom.below(engine.simPendingStepCount)
        watch(second, of: &queue, as: participant)
        closeQuietly(participant)
        note("P\(participant) opens #\(seq - 1), watches \(first) step(s), gets #\(seq) in place, watches \(second) more and closes with \(engine.simPendingStepCount) still to come")
        report.closedAfterArrivals += 1
        await open(participant, seq)
        checkCatchUp(participant, seq)
        if !aborted { drain() }
    }

    /// The same message arriving again, and the one before it arriving late: neither may change anything.
    private func redeliver(_ seq: Int) async {
        let before = engine.simSummary
        load(messages[seq - 1], explicit: false)
        await settle()
        if seq >= 2, messages[seq - 2].turnNumber < messages[seq - 1].turnNumber { // not the other half of a join race: that one is settled by its seats
            load(messages[seq - 2], explicit: false)
            await settle()
        }
        // Something unreadable arriving for a game that is open changes nothing either.
        for junk in [Data("not json".utf8), Data(messages[seq - 1].data.prefix(messages[seq - 1].data.count / 2)), Data("{}".utf8)] {
            engine.loadState(from: junk, isPlayersTurn: true, localParticipantID: Self.uuid(Harness.identity), is1v1: messages[seq - 1].is1v1,
                             conversationID: Self.uuid(Harness.identity).uuidString, isExplicitChange: false)
            await settle()
        }
        let after = engine.simSummary
        if before != after {
            fail("REDELIVERY changed the game for P\(Harness.identity) at #\(seq):\n      before: \(before)\n      after:  \(after)")
        }
    }

    /// The extension is closed part-way through a turn and the bubble opened again.
    private func closeAndReopen() async {
        let seq = messages.count
        engine.saveMidTurnState(conversationID: Self.uuid(Harness.identity).uuidString)
        let held = engine.simMidTurnDecisionCount
        let heldInput = Self.readable(engine.simPendingInput)
        if SimRandom.chance(1, in: 2) { processWasKilled(Harness.identity) } // Messages kept the extension alive, or didn't
        note("P\(Harness.identity) closes mid-turn and reopens #\(seq)")
        // Messages doesn't move its selection when a message arrives, so the game can be handed the message from
        // before first. What the player had already done this turn must still be there once the newest is open.
        if options.chaos, seq >= 2, SimRandom.chance(1, in: 3) {
            note("Messages hands P\(Harness.identity) #\(seq - 1) first, the message tapped earlier")
            load(messages[seq - 2], explicit: true)
            await settle()
            // The newest message was someone else's move and this device has had it open: being handed the one
            // before must not take the game back to it (a waiting screen on the player's own turn), relaunched or not.
            let newest = messages[seq - 1]
            if newest.kind == .move, players <= 1 || newest.sender != Harness.identity, engine.simTurnNumber != newest.turnNumber {
                fail("REWOUND: P\(Harness.identity) had #\(seq) open, was handed #\(seq - 1) again, and the game went back to turn \(engine.simTurnNumber) from turn \(newest.turnNumber) | \(engine.simSummary)")
                return
            }
        }
        load(messages[seq - 1], explicit: true)
        await settle()
        if engine.simMidTurnDecisionCount != held {
            fail("LOST INPUT: P\(Harness.identity) had made \(held) decision(s) of a turn, closed and reopened #\(seq), and now holds \(engine.simMidTurnDecisionCount) | \(engine.simSummary)")
        } else if Self.readable(engine.simPendingInput) != heldInput {
            // What was picked but not yet played (raised cards, a bid, a half-built combination) is part of the turn too.
            fail("LOST INPUT: P\(Harness.identity) closed and reopened #\(seq) holding \(heldInput) and now holds \(Self.readable(engine.simPendingInput)) | \(engine.simSummary)")
        }
    }

    /// A game's stashed input as text that reads the same whatever order its JSON keys were written in.
    private static func readable(_ input: Data?) -> String {
        guard let input else { return "nothing picked" }
        guard let json = try? JSONSerialization.jsonObject(with: input, options: [.fragmentsAllowed]),
              let sorted = try? JSONSerialization.data(withJSONObject: json, options: [.sortedKeys, .fragmentsAllowed]) else {
            return input.base64EncodedString()
        }
        return String(decoding: sorted, as: UTF8.self)
    }

    /// Two people tap Join on the same lobby message. True if it was staged (both joins are posted).
    private func raceAJoin() async -> Bool {
        let first = Harness.identity
        let seq = messages.count
        let seats = engine.simSeats
        guard seats.contains(Self.unclaimedSeat),
              let second = (0..<players).first(where: { $0 != first && !seats.contains(Self.uuid($0)) }),
              let group = engine as? any GroupChatCapable else { return false }
        let before = messages.count
        tappedJoin.insert(first)
        group.joinGame(shouldBroadcast: true)
        await settle()
        guard messages.count == before + 1 else { return messages.count != before }
        raceInProgress = true
        await open(second, seq) // the same lobby message, before the first join reached them
        if let group = engine as? any GroupChatCapable, group.isJoiningPhase {
            tappedJoin.insert(second)
            group.joinGame(shouldBroadcast: true)
            await settle()
        }
        raceInProgress = false
        catchUpUnknown.formUnion([first, second])
        note("JOIN RACE: P\(first) and P\(second) both joined from #\(seq)")
        return true
    }

    private func processWasKilled(_ participant: Int) {
        engine.simProcessWasKilled(on: participant)
        confirmedInProcess[participant] = nil
    }

    /// The participant's device comes back with none of what it had saved about this game (its last sent move,
    /// what it had seen, its mid-turn stash, that it joined): restored from a backup, or the defaults were lost.
    private func loseDevice(_ participant: Int) {
        guard let session = messages.first?.session, !session.isEmpty else { return }
        if participant == Harness.identity {
            let defaults = UserDefaults.standard
            defaults.dictionaryRepresentation().keys.filter { $0.contains(session) && !$0.contains("_wins_counted_") }.forEach { defaults.removeObject(forKey: $0) }
        } else {
            stashes[participant] = stashes[participant]?.filter { $0.key.contains("_wins_counted_") }
        }
        processWasKilled(participant)
        wipedSinceSend.insert(participant)
        catchUpUnknown.insert(participant)
        report.lostDevices += 1
        note("P\(participant)'s device lost its saved records")
    }

    /// A bubble opened cold has to show everything since this participant last looked, as far back as a payload reaches.
    private func checkCatchUp(_ participant: Int, _ seq: Int) {
        let envelope = messages[seq - 1]
        defer { catchUpUnknown.remove(participant) }
        guard envelope.kind == .move, !catchUpUnknown.contains(participant), let last = shownThrough[participant],
              let json = (try? JSONSerialization.jsonObject(with: envelope.data)) as? [String: Any],
              let turns = json["turns"] as? [[String: Any]], !turns.isEmpty else { return }
        // The moves between what they last saw and this message, as far back as the payload's turns go.
        let window = Set(messages[..<seq].filter { $0.kind == .move }.suffix(turns.count).map(\.turnNumber))
        let missed = messages[..<seq].filter { $0.kind == .move && $0.turnNumber > last && window.contains($0.turnNumber) }
        let again = engine.simQueuedTurns.filter { $0 <= last }
        if !again.isEmpty {
            fail("SHOWN AGAIN: P\(participant) opened #\(seq) having already seen everything up to turn \(last), and turns \(again) are queued to be shown once more | \(engine.simSummary)")
            return
        }
        // A turn they were part of the way through when they closed: exactly what was left of it, no more and no less.
        if let part = partway[participant], let index = engine.simQueuedTurns.firstIndex(of: part.turn),
           engine.simQueuedStepCounts.indices.contains(index), engine.simQueuedStepCounts[index] != part.steps {
            let queued = engine.simQueuedStepCounts[index]
            fail("\(queued > part.steps ? "SEEN STEPS SHOWN AGAIN" : "STEPS NOT SHOWN"): P\(participant) closed with \(part.steps) step(s) of turn \(part.turn) still to see, opened #\(seq), and \(queued) are queued | \(engine.simSummary)")
            return
        }
        // A move of their own that no payload reaches back to any more is never shown out: counted, not failed
        // (a seat that sits a hand out, or is skipped round after round, can be away for any number of turns).
        if let part = partway[participant], !window.contains(part.turn) {
            if messages.first(where: { $0.kind == .move && $0.turnNumber == part.turn })?.sender == participant { report.ownMovesOutOfReach += 1 }
            partway[participant] = nil
        }
        guard !missed.isEmpty else { return }
        if missed.count > 1 { report.catchUps += 1 }
        let queued = Set(engine.simQueuedTurns)
        let unshown = missed.filter { !queued.contains($0.turnNumber) }
        if !unshown.isEmpty {
            fail("NOT SHOWN: P\(participant) opened #\(seq) having last seen turn \(last). Since then: \(missed.map { "turn \($0.turnNumber) by P\($0.sender)" }.joined(separator: ", ")). Queued to be shown: turns \(engine.simQueuedTurns). Never shown: \(unshown.map { "turn \($0.turnNumber)" }.joined(separator: ", ")) | \(engine.simSummary)")
        }
    }

    /// The move just made never reached the conversation. The player has to be able to get it out, whether the
    /// extension was told the send failed or not (a message left unsent in the input field reports nothing), and
    /// must not be able to play the turn differently.
    // MARK: Tampered messages

    /// Copies of message `seq` with one number pushed out of range, or a list a card short or a card long, opened
    /// by `participant`. Each must be refused or lived with. Nothing this does is kept: the device's records and
    /// wins are put back, and its process starts over.
    private func tamper(_ seq: Int, as participant: Int) async {
        guard let root = (try? JSONSerialization.jsonObject(with: messages[seq - 1].data)) as? [String: Any],
              let session = messages.first?.session, !session.isEmpty else { return }
        become(participant)
        wire()
        let defaults = UserDefaults.standard
        let saved = defaults.dictionaryRepresentation().filter { $0.key.contains(session) }
        let savedWins = WinTracker.shared.recorded
        tampering = true

        var numbers: [[Any]] = []
        var lists: [[Any]] = []
        func walk(_ node: Any, _ path: [Any]) {
            if let dictionary = node as? [String: Any] {
                for key in dictionary.keys.sorted() { walk(dictionary[key] as Any, path + [key]) }
            } else if let array = node as? [Any] {
                lists.append(path)
                for (index, element) in array.enumerated() { walk(element, path + [index]) }
            } else if let number = node as? NSNumber, CFGetTypeID(number) != CFBooleanGetTypeID() {
                numbers.append(path)
            }
        }
        walk(root, [])
        func replacing(_ node: Any, at path: ArraySlice<Any>, with change: (Any) -> Any) -> Any {
            guard let head = path.first else { return change(node) }
            if let key = head as? String, var dictionary = node as? [String: Any], let child = dictionary[key] {
                dictionary[key] = replacing(child, at: path.dropFirst(), with: change)
                return dictionary
            }
            if let index = head as? Int, var array = node as? [Any], array.indices.contains(index) {
                array[index] = replacing(array[index], at: path.dropFirst(), with: change)
                return array
            }
            return node
        }
        func name(_ path: [Any]) -> String { path.map { "\($0)" }.joined(separator: ".") }

        var variants: [(what: String, json: Any)] = []
        let extremes: [Int] = [Int.max, Int.min, -1, 99, 1 << 40]
        // The message's own header (its turn number, the size of the chat, who sent it) at every extreme, then a
        // sample of the table's numbers and lists.
        for path in numbers where path.count == 1 {
            for value in extremes { variants.append(("\(name(path)) = \(value)", replacing(root, at: path[...]) { _ in value })) }
        }
        // Whose turn each recorded turn was: a bubble names people by that number.
        let seatCount = (root["seats"] as? [Any])?.count ?? 0
        for path in numbers where path.count == 3 && (path[0] as? String) == "turns" && (path[2] as? String) == "seat" {
            for value in [Int.max, Int.min, -1, seatCount] { variants.append(("\(name(path)) = \(value)", replacing(root, at: path[...]) { _ in value })) }
        }
        for _ in 0..<10 {
            guard let path = SimRandom.pick(numbers), let value = SimRandom.pick(extremes) else { break }
            variants.append(("\(name(path)) = \(value)", replacing(root, at: path[...]) { _ in value }))
        }
        for _ in 0..<3 {
            guard let path = SimRandom.pick(lists) else { break }
            if SimRandom.chance(1, in: 2) {
                variants.append(("\(name(path)) one short", replacing(root, at: path[...]) { ($0 as? [Any]).map { Array($0.dropLast()) } ?? $0 }))
            } else {
                variants.append(("\(name(path)) with its first item twice", replacing(root, at: path[...]) { node in
                    guard let array = node as? [Any], let first = array.first else { return node }
                    return array + [first]
                }))
            }
        }

        for variant in variants {
            guard let data = try? JSONSerialization.data(withJSONObject: variant.json) else { continue }
            CrashNote.set("on a tampered copy of #\(seq) (\(variant.what)) opened by P\(participant). Run again with this --seed and --verbose to see the game.")
            engine.loadState(from: data, isPlayersTurn: players <= 1 ? true : messages[seq - 1].sender != participant,
                             localParticipantID: Self.uuid(participant), is1v1: messages[seq - 1].is1v1,
                             conversationID: Self.uuid(participant).uuidString, isExplicitChange: true)
            await settle()
            var steps = 0
            while steps < 3000, engine.simCommitNextStep() { steps += 1 }
            engine.simQueueDidEmpty()
            _ = engine.simSummary
            _ = engine.simResult
            _ = engine.simActors
            for _ in 0..<4 {
                guard engine.simAutoplay() != nil else { break }
                await settle()
                var more = 0
                while more < 3000, engine.simCommitNextStep() { more += 1 }
            }
            _ = engine.simSummary
        }
        CrashNote.set("after the tampered copies of #\(seq)")

        tampering = false
        defaults.dictionaryRepresentation().keys.filter { $0.contains(session) }.forEach { defaults.removeObject(forKey: $0) }
        saved.forEach { defaults.set($0.value, forKey: $0.key) }
        WinTracker.shared.recorded = savedWins
        processWasKilled(participant)
        note("P\(participant) was shown \(variants.count) tampered copies of #\(seq)")
    }

    /// Opening a lobby must never seat anyone. (It once did, for the last seat of a table: a second device of someone
    /// already seated then took the seat meant for the person still missing, just by looking.)
    private func checkSeatTookATap(_ participant: Int, _ seq: Int) {
        guard !engine.simIsHeadToHead, !tappedJoin.contains(participant), messages.indices.contains(seq - 1) else { return }
        let json = (try? JSONSerialization.jsonObject(with: messages[seq - 1].data)) as? [String: Any]
        let sent = (json?["seats"] as? [String] ?? []).compactMap { UUID(uuidString: $0) }
        let me = Self.uuid(participant)
        if !sent.contains(me), engine.simSeats.contains(me) {
            fail("SEATED WITHOUT A TAP: P\(participant) only opened #\(seq), whose seats are \(names(sent)), and is now seated: \(names(engine.simSeats)) | \(engine.simSummary)")
        }
    }

    /// A join that never reached the conversation must leave its sender able to join again, not seated at a table
    /// nobody else can see them at.
    private func recoverLostJoin() async {
        guard let lost = lostJoin else { return }
        lostJoin = nil
        let seq = messages.count
        let me = Harness.identity
        let how: String
        if SimRandom.chance(1, in: 2) { // Messages reports the failure, or the user deleted the join from the input field
            how = "the send reported an error"
            engine.simJoinFailed(lost)
            await settle()
            if SimRandom.chance(1, in: 2) {
                note("P\(me) reopens #\(seq) after the failed join")
                load(messages[seq - 1], explicit: true)
                await settle()
            }
        } else { // the extension was closed before Messages reported anything
            how = "nothing was reported before the extension closed"
            processWasKilled(me)
            note("P\(me) reopens #\(seq) after the lost join")
            load(messages[seq - 1], explicit: true)
            await settle()
        }
        let stillJoining = (engine as? any GroupChatCapable)?.isJoiningPhase ?? false
        if engine.simSeats.contains(Self.uuid(me)) || !stillJoining {
            fail("LOST JOIN: P\(me)'s join never left the device (\(how)), but their device still shows them seated: \(names(engine.simSeats)). Everyone else waits for them and they wait for everyone else | \(engine.simSummary)")
        } else if (engine as? any GroupChatCapable)?.joinWasOverwritten == true {
            fail("LOST JOIN: P\(me)'s join never left the device (\(how)), and they are told someone else joined at the same time, which nobody did | \(engine.simSummary)")
        }
    }

    private func recoverLostMove() async {
        guard let lost = lostMove else { return }
        lostMove = nil
        let seq = messages.count
        let me = Harness.identity
        let how: String
        switch SimRandom.below(4) {
        case 0: // Messages reports the failure
            how = "the send reported an error"
            engine.simSendFailed(lost)
            if SimRandom.chance(1, in: 2) {
                note("P\(me) reopens #\(seq) after the failed send")
                load(messages[seq - 1], explicit: true)
                await settle()
            }
        case 3: // it waited in the input field (assistive tech), which Messages reports as done, and the user deleted it there
            how = "it was deleted from the input field"
            engine.simSendSucceeded(lost)
            engine.simSendFailed(lost)
            if SimRandom.chance(1, in: 2) {
                note("P\(me) reopens #\(seq) after deleting the move from the input field")
                load(messages[seq - 1], explicit: true)
                await settle()
            }
        case 1: // the extension was closed before Messages reported anything
            how = "nothing was reported before the extension closed"
            processWasKilled(me)
            note("P\(me) reopens #\(seq) after the lost send")
            load(messages[seq - 1], explicit: true)
            await settle()
        default: // the message was left unsent in the input field, which Messages reports as done (Voice Control)
            how = "it was left unsent in the input field"
            engine.simSendSucceeded(lost)
            processWasKilled(me) // nothing can tell until the extension is next launched
            note("P\(me) comes back to #\(seq): the move was never sent from the input field")
            load(messages[seq - 1], explicit: true)
            await settle()
        }
        let told = how
        drain()
        if !engine.simHasUndeliveredMove {
            fail("LOST MOVE: P\(Harness.identity)'s move never left the device (\(told)), and the manager doesn't offer to send it again | \(engine.simSummary)")
            return
        }
        if let action = engine.simAutoplay() {
            fail("LOST MOVE: with a move waiting to be sent again, P\(Harness.identity) could make another (\(action))")
            return
        }
        let before = messages.count
        engine.simResend()
        await settle()
        guard messages.count == before + 1 else {
            fail("LOST MOVE: sending it again sent \(messages.count - before) message(s)")
            return
        }
        if messages[before].data != lost {
            fail("LOST MOVE: what was sent again isn't the move that was lost")
        }
    }

    // MARK: The end

    private func finalTour() async {
        let seq = messages.count
        var results: [String] = []
        var winners: [Int] = []
        let seated = Set(messages.isEmpty ? [] : seatsAtEnd())
        // Texting yourself, one person played both sides: their one device holds the winning side's win, and the
        // copy of the last message they open may be the losing side's.
        let playedBothSides = players <= 1
        for p in 0..<max(players, 1) {
            let hapticsBefore = HapticManager.instance.errorCount
            await open(p, seq)
            if !engine.simIsGameOver { fail("P\(p) opened the last message (#\(seq)) and doesn't see the game as over | \(engine.simSummary)"); return }
            drain()
            await settle()
            results.append(engine.simResult)
            let won = engine.simLocalPlayerWon
            if won { winners.append(p) }
            let recorded = WinTracker.shared.recorded[p]?.count ?? 0
            if playedBothSides {
                if recorded > 1 { fail("texting yourself, \(recorded) wins were recorded for one game") }
            } else {
                if won, recorded != 1 { fail("P\(p) won but \(recorded) wins were recorded on their device") }
                if !won, recorded != 0 { fail("P\(p) didn't win but \(recorded) win(s) were recorded on their device") }
            }
            if won, !seated.contains(p) { fail("P\(p) has no seat but is shown as a winner") }
            if let action = engine.simAutoplay() {
                await settle()
                fail("P\(p) could still act after the game was over (\(action))")
            }
            _ = hapticsBefore
            // Opening the finished game twice mustn't count the win twice.
            await open(p, seq)
            drain()
            await settle()
            if (WinTracker.shared.recorded[p]?.count ?? 0) > 1 { fail("P\(p)'s win was counted twice after reopening the finished game") }
        }
        if Set(results).count > 1 { fail("the participants disagree about the result: \(results)") }
        if winners.isEmpty, !seated.isEmpty, !playedBothSides { fail("the game ended with no winner on any device | \(results.first ?? "")") }
        if seated.count > 1, winners.count >= seated.count { fail("every seated player was shown as the winner: \(winners)") }
        report.result = results.first ?? ""
    }

    private func seatsAtEnd() -> [Int] {
        engine.simIsHeadToHead ? Array(0..<min(players, 2)) : engine.simSeats.compactMap { participant(of: $0) }
    }

    private func cleanDefaults() {
        guard let session = messages.first?.session, !session.isEmpty else { return }
        let defaults = UserDefaults.standard
        defaults.dictionaryRepresentation().keys.filter { $0.contains(session) }.forEach { defaults.removeObject(forKey: $0) }
    }
}

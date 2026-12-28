//
//  TableSimPlayable.swift
//  DeckedOut
//
//  What a game's manager gives the two table testers so a table can play itself: TableSim (a whole
//  chat on one simulator, Utility/TableSim.swift) and the table harness (thousands of whole games on
//  the Mac with no simulator, docs/testing/table-harness). One small extension per game, beside its
//  manager (`<Game>TableSim.swift`). Debug builds only: none of this is compiled into a release.
//
//  Everything an extension does must go through the same entry points the game's views call (the
//  manager's own tap handlers), never around them, so that what the testers play is what a player
//  can play.
//

#if DEBUG
import Foundation

protocol TableSimPlayable: AnyObject {
    /// The table's seats as the manager holds them, open ones as the game's `unclaimedSeat`.
    var simSeats: [UUID] { get }
    /// Who the game is waiting on, from the authoritative state (not the animated one): the
    /// participants who may act now, the game's `unclaimedSeat` alone while a seat is still open,
    /// and nobody once the game is over.
    var simActors: [UUID] { get }
    /// The authoritative state says the game is finished.
    var simIsGameOver: Bool { get }
    /// If the local player has something to do right now (seated, their decision, nothing still
    /// animating, the lobby full), does ONE thing a player could do, chosen with `SimRandom`, and
    /// says what it was. Nil when there is nothing for this player to do. A choice that needs
    /// several taps (picking three cards, then confirming) is one tap per call.
    func simAutoplay() -> String?
    /// What the Skip button does: every waiting animation step is applied at once.
    func simSkipAnimations()
    /// What the game view does when one animation step has finished: applies the first waiting
    /// step, exactly as the view's driver would. False when nothing is waiting.
    func simCommitNextStep() -> Bool
    /// What the game view does once its step driver has reached the end of the queue, which is also
    /// what it does on appearing with nothing waiting (revealing a finished game, for one). The
    /// harness has no view, so it calls this after every drain; TableSim never does (the view is real).
    func simQueueDidEmpty()
    /// Once the game is over and nothing is still animating: did the local player win, by the same
    /// reading the win screen uses.
    var simLocalPlayerWon: Bool { get }
    /// The outcome from the authoritative state, written the same on every device whatever seat it
    /// has (winning seats, final scores): the harness checks every participant reads the same one.
    var simResult: String { get }
    /// One line of state for the log.
    var simSummary: String { get }

    // What `TableSession` answers for every game built on it; the defaults below are for a manager that isn't.

    /// A two-person chat's game with no lobby, where a device knows its seat from who sent the message:
    /// `simSeats` and `simActors` then hold the two fixed head-to-head seats, not participants.
    var simIsHeadToHead: Bool { get }
    /// From the authoritative state: the game is waiting on the local player.
    var simLocalSeatActs: Bool { get }
    /// The opened message couldn't be read.
    var simLoadFailed: Bool { get }
    /// How many animation steps are waiting.
    var simPendingStepCount: Int { get }
    /// How many decisions the local player has made this turn that have not been sent yet (a turn of several taps).
    var simMidTurnDecisionCount: Int { get }
    /// What else the game is holding of an unfinished turn (raised cards, a picked bid): what it would stash.
    var simPendingInput: Data? { get }
    /// The turn the manager holds, and the turn numbers whose steps its last load queued to be shown.
    var simTurnNumber: Int { get }
    var simQueuedTurns: [Int] { get }
    /// How many steps of each of those turns it queued: fewer than the turn has, if part of it was already shown.
    var simQueuedStepCounts: [Int] { get }
    /// The manager knows its last move never reached the conversation, and offers to send it again.
    var simHasUndeliveredMove: Bool { get }
    /// What MessagesViewController does when Messages reports a send as failed or as done, and what the
    /// "send again" button does.
    func simSendFailed(_ stateData: Data)
    func simSendSucceeded(_ stateData: Data)
    func simResend()
    /// And when a join's send fails.
    func simJoinFailed(_ stateData: Data)
    /// The harness plays every participant through one manager. What a manager keeps in memory between loads
    /// belongs to one device's process, so the harness says whose turn it is to be that process, and when a
    /// device's process was killed (its memory is gone; what it saved to disk is not).
    func simSwitchDevice(to device: Int)
    func simProcessWasKilled(on device: Int)
}

extension TableSimPlayable {
    var simIsHeadToHead: Bool { false }
    var simLocalSeatActs: Bool { false }
    var simLoadFailed: Bool { false }
    var simPendingStepCount: Int { 0 }
    var simMidTurnDecisionCount: Int { 0 }
    var simPendingInput: Data? { nil }
    var simTurnNumber: Int { -1 }
    var simQueuedTurns: [Int] { [] }
    var simQueuedStepCounts: [Int] { [] }
    var simHasUndeliveredMove: Bool { false }
    func simSendFailed(_ stateData: Data) {}
    func simSendSucceeded(_ stateData: Data) {}
    func simJoinFailed(_ stateData: Data) {}
    func simResend() {}
    func simSwitchDevice(to device: Int) {}
    func simProcessWasKilled(on device: Int) {}
}

/// The testers' dice, so a run can be played again from its seed.
enum SimRandom {
    private static var state: UInt64 = 0x9E3779B97F4A7C15

    /// Once a tester has seeded it, a new game's deal comes from here too, so a failure can be played again exactly.
    private(set) static var isSeeded = false

    static func seed(_ seed: UInt64) {
        state = seed &+ 0x9E3779B97F4A7C15
        isSeeded = true
    }

    static func next() -> UInt64 { //SplitMix64
        state &+= 0x9E3779B97F4A7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58476D1CE4E5B9
        z = (z ^ (z >> 27)) &* 0x94D049BB133111EB
        return z ^ (z >> 31)
    }

    /// 0..<bound
    static func below(_ bound: Int) -> Int { bound <= 1 ? 0 : Int(next() % UInt64(bound)) }

    static func pick<T>(_ items: [T]) -> T? { items.isEmpty ? nil : items[below(items.count)] }

    /// True `numerator` times in `denominator`.
    static func chance(_ numerator: Int, in denominator: Int) -> Bool { below(denominator) < numerator }
}
#endif

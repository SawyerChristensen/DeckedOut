import Foundation

// Stand-ins for what the three managers use of the app. One of each per device where the app has one per device.

/// Time, for everyone at once: nothing waits for real, so a four-second penalty takes no time to test, and what happens
/// first is always what would have.
@MainActor
enum Clock {
    private(set) static var now: UInt64 = 0
    private static var order = 0
    private static var sleepers: [(wake: UInt64, order: Int, resume: CheckedContinuation<Void, Never>)] = []
    /// What the tables on screen do about a change, as SwiftUI's onChange would. True if anything was done.
    static var redraw: () -> Bool = { false }

    /// Tasks started or woken that haven't got going yet. On a busy Mac that can take a while, and time may not pass meanwhile.
    nonisolated(unsafe) private static var starting = 0

    static func sleep(nanoseconds: UInt64) async throws {
        await withCheckedContinuation { sleepers.append((now + nanoseconds, order, $0)); order += 1 }
        starting -= 1
    }

    /// In place of `Task { @MainActor in }`. Only ever called on the main thread.
    nonisolated static func task(@_implicitSelfCapture _ body: @escaping @MainActor () async -> Void) {
        starting += 1
        Task { @MainActor in
            starting -= 1
            await body()
        }
    }

    /// Lets everything that can run now run.
    static func settle() async {
        repeat { repeat { await Task.yield() } while starting > 0 } while redraw()
    }

    /// Runs on for `seconds`, or with nil until nobody is waiting for anything.
    static func run(seconds: Double? = nil) async {
        let end = seconds.map { now + UInt64($0 * 1_000_000_000) }
        await settle()
        while let next = sleepers.indices.min(by: { (sleepers[$0].wake, sleepers[$0].order) < (sleepers[$1].wake, sleepers[$1].order) }) {
            if let end, sleepers[next].wake > end { break }
            let sleeper = sleepers.remove(at: next)
            now = max(now, sleeper.wake)
            starting += 1
            sleeper.resume.resume()
            await settle()
        }
        if let end { now = max(now, end) }
    }
}

final class DeviceServices {
    let defaults = Defaults()
    let theme = Theme()
    var reducesMotion = false
    lazy var wins = Wins(defaults: defaults)
}

final class Defaults {
    var values: [String: Any] = [:]
    func data(forKey key: String) -> Data? { values[key] as? Data }
    func integer(forKey key: String) -> Int { values[key] as? Int ?? 0 }
    func bool(forKey key: String) -> Bool { values[key] as? Bool ?? false }
    func set(_ value: Any?, forKey key: String) { values[key] = value }
    func removeObject(forKey key: String) { values[key] = nil }
}

final class Theme { var selectedName = "cardBackRed" }

final class Wins {
    let defaults: Defaults
    var count = 0
    init(defaults: Defaults) { self.defaults = defaults }
    func incrementWins(for title: String) { count += 1 }
    func recordWinOnce(for title: String, sessionID: UUID) {
        let key = "counted_\(sessionID)"
        guard !defaults.bool(forKey: key) else { return }
        defaults.set(true, forKey: key)
        count += 1
    }
}

final class HapticManager {
    static let instance = HapticManager()
    func playErrorFeedback() {}
    func playCardReorder() {}
    func playCardSlap() {}
}

final class SoundManager {
    static let instance = SoundManager()
    func playGameEnd(didWin: Bool) {}
    func playCardSlap() {}
    func playCardDeal() {}
}

final class GameCenterManager {
    static let shared = GameCenterManager()
    enum Achievement {
        case firstWinGin, firstWinCrazy8s, firstWinGolf, ginMaster, golfHoleInOne, golfMaster
        case discardEight, discardTwo, discardQueen, discardAce, crazy8sMaster
    }
    func reportWin(firstWin: Achievement) {}
    func report(_ achievement: Achievement) {}
    func report(achievement: Achievement) {}
}

struct Animation {
    static func easeInOut(duration: Double) -> Animation { Animation() }
    func speed(_ speed: Double) -> Animation { self }
}
func withAnimation<Result>(_ animation: Animation? = nil, _ body: () throws -> Result) rethrows -> Result { try body() }

/// The harness's dice, so a run can be played again from its seed.
struct Dice: RandomNumberGenerator {
    var state: UInt64
    init(_ seed: UInt64) { state = seed &+ 0x9E3779B97F4A7C15 }
    mutating func next() -> UInt64 { //SplitMix64
        state &+= 0x9E3779B97F4A7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58476D1CE4E5B9
        z = (z ^ (z >> 27)) &* 0x94D049BB133111EB
        return z ^ (z >> 31)
    }
    mutating func below(_ bound: Int) -> Int { Int(next() % UInt64(max(bound, 1))) }
    mutating func chance(_ percent: Int) -> Bool { below(100) < percent }
}

/// The words the invite bubble spells out in cards, which no game here reads.
enum DeckInviteChant { static func words(for type: GameType) -> [String] { [] } }

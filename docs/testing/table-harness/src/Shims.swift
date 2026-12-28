import Foundation

// Stand-ins for the app's singletons that the game managers call, so the real managers build and
// run outside the app. They do nothing audible or tactile; the ones the harness cares about keep count.

final class HapticManager {
    static let instance = HapticManager()
    /// How often a manager buzzed "no": a tap its guards refused.
    var errorCount = 0
    func playErrorFeedback() { errorCount += 1 }
    func playCardReorder() {}
    func playCardSlap() {}
    func playCardFlip() {}
    func playWinFeedback() {}
    func playLossFeedback() {}
}

final class SoundManager {
    static let instance = SoundManager()
    var gameEnds: [Bool] = []
    func playGameEnd(didWin: Bool) { gameEnds.append(didWin) }
    func playCardSlap() {}
    func playCardDeal() {}
    func playCardFlip() {}
    func playCardShuffle() {}
}

final class CurrentTheme {
    static let shared = CurrentTheme()
    /// The harness gives every participant their own back, to check each seat's back reaches everyone.
    var selectedName: String = "cardBackRed"
}

/// Counts a win once per session per device, as the app's does (the harness swaps the per-session
/// defaults with the participant, so "per device" holds here too).
final class WinTracker {
    static let shared = WinTracker()
    /// participant -> titles recorded, for the game in progress.
    var recorded: [Int: [String]] = [:]
    func recordWinOnce(for gameTitle: String, sessionID: UUID) {
        let key = "\(gameTitle)_wins_counted_\(sessionID.uuidString)"
        guard !UserDefaults.standard.bool(forKey: key) else { return }
        UserDefaults.standard.set(true, forKey: key)
        recorded[Harness.identity, default: []].append(gameTitle)
    }
}

final class GameCenterManager {
    static let shared = GameCenterManager()
    enum Achievement: String {
        case firstWinGin, firstWinCrazy8s, firstWinGolf, firstWinCribbage, firstWinSpades, firstWinHearts, firstWinEuchre
        case firstWinIdiot, firstWinScopa, firstWinWhot, firstWinYaniv
    }
    func reportWin(firstWin: Achievement) {}
}

/// Who the harness is being right now; the shims above read it.
enum Harness {
    static var identity = 0
}

/// The device's settings store, kept in memory for the length of a run. Declared here, it takes the place of
/// Foundation's for everything the harness compiles. The real one answers through a system service that every
/// harness process on the Mac shares: it was the slowest part of a run (about six times slower), and one run
/// clearing its settings at the end cleared them for every other run in progress.
final class UserDefaults {
    static let standard = UserDefaults()
    private var values: [String: Any] = [:]

    init() {}
    convenience init?(suiteName: String?) { self.init() }

    func object(forKey key: String) -> Any? { values[key] }
    func set(_ value: Any?, forKey key: String) { values[key] = value } // nil removes, as the real one does
    func removeObject(forKey key: String) { values[key] = nil }
    func data(forKey key: String) -> Data? { values[key] as? Data }
    func string(forKey key: String) -> String? { values[key] as? String }
    func bool(forKey key: String) -> Bool { values[key] as? Bool ?? false }
    func integer(forKey key: String) -> Int { values[key] as? Int ?? 0 }
    func double(forKey key: String) -> Double { values[key] as? Double ?? 0 }
    func array(forKey key: String) -> [Any]? { values[key] as? [Any] }
    func stringArray(forKey key: String) -> [String]? { values[key] as? [String] }
    func dictionary(forKey key: String) -> [String: Any]? { values[key] as? [String: Any] }
    func dictionaryRepresentation() -> [String: Any] { values }
    func removePersistentDomain(forName name: String) { values = [:] }
    func register(defaults: [String: Any]) { for (key, value) in defaults where values[key] == nil { values[key] = value } }
    @discardableResult func synchronize() -> Bool { true }
}

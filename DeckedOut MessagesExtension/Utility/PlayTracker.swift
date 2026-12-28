//
//  PlayTracker.swift
//  DeckedOut
//

import Foundation

/// How many games of each kind the player has played on this device, for the menu to open on the one they
/// play most. A game counts once, from the player's first move in it: an invite nobody took up doesn't.
enum PlayTracker {
    private static let countsKey = "gamesPlayed"           // by GameType's raw value
    private static let sessionsKey = "gamesPlayedSessions" // the games already counted, the latest ones
    /// Far more games than anyone has going at once. One older than that would count again on its next move.
    private static let sessionLimit = 300

    static func gamesPlayed(_ gameType: GameType, in defaults: UserDefaults = .standard) -> Int {
        (defaults.dictionary(forKey: countsKey) as? [String: Int])?[gameType.rawValue] ?? 0
    }

    /// The player has made a move in the game `sessionID`.
    static func recordMove(in gameType: GameType, sessionID: UUID, defaults: UserDefaults = .standard) {
        var sessions = defaults.stringArray(forKey: sessionsKey) ?? []
        guard !sessions.contains(sessionID.uuidString) else { return }
        sessions.append(sessionID.uuidString)
        defaults.set(Array(sessions.suffix(sessionLimit)), forKey: sessionsKey)

        var counts = defaults.dictionary(forKey: countsKey) as? [String: Int] ?? [:]
        counts[gameType.rawValue, default: 0] += 1
        defaults.set(counts, forKey: countsKey)
    }
}

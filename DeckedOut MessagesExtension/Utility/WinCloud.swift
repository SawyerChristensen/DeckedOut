//
//  WinCloud.swift
//  DeckedOut
//
//  Carries the player's wins between their devices, over the iCloud key-value store the theme
//  entitlements already ride on (`SharedEntitlements`), and in the shape PocketPoker's stats travel in
//  (`PlayerStatsCloud`): one snapshot per device, which only that device writes.
//
//      wins.DeckedOut.<device A> -> { every win counted on A }
//      wins.DeckedOut.<device B> -> { every win counted on B }
//
//  The player's wins are the sum of them. A single shared number couldn't work: taking the newer of two
//  devices' counts throws the other's wins away, and adding them up counts every win again on each sync.
//
//  One win can be counted on two devices, though: a finished game's bubble counts it wherever it's
//  opened. So a snapshot also names the games it counted, and a game two devices both name counts once.
//

import Foundation

/// The key-value store this talks to; a protocol so that the tests can stand in for iCloud
/// (scripts/tests/win_sync.swift). Its names are unlike `NSUbiquitousKeyValueStore`'s own, which
/// would otherwise satisfy it with themselves.
protocol WinCloudBackend: AnyObject {
    func winData(forKey key: String) -> Data?
    func setWinData(_ data: Data, forKey key: String)
    var winEntries: [String: Any] { get }
    func pushWins()
}

extension NSUbiquitousKeyValueStore: WinCloudBackend {
    func winData(forKey key: String) -> Data? { data(forKey: key) }
    func setWinData(_ data: Data, forKey key: String) { set(data, forKey: key) }
    var winEntries: [String: Any] { dictionaryRepresentation }
    func pushWins() { synchronize() }
}

/// The wins one device has counted, by `WinTracker`'s key for each game.
struct WinSnapshot: Codable, Equatable {
    var wins: [String: Int] = [:]
    /// The finished games behind those wins (`WinCloud.sessionTag`), as far as they're known: a win
    /// played out on the table in Gin or Crazy 8s is only ever counted there, and isn't named.
    var sessions: [String: [String]] = [:]

    init(wins: [String: Int] = [:], sessions: [String: [String]] = [:]) {
        self.wins = wins
        self.sessions = sessions
    }

    /// Tolerant of missing fields: the writer may be another device, on another version.
    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        wins = try values.decodeIfPresent([String: Int].self, forKey: .wins) ?? [:]
        sessions = try values.decodeIfPresent([String: [String]].self, forKey: .sessions) ?? [:]
    }

    /// Two accounts of the *same* device's wins as one. They only ever go up, so the larger count is
    /// the later one. The two differ after a phone is restored from an older backup.
    func caughtUp(with other: WinSnapshot) -> WinSnapshot {
        var result = self
        result.wins.merge(other.wins, uniquingKeysWith: max)
        for (game, theirs) in other.sessions {
            let ours = result.sessions[game] ?? []
            let known = Set(ours)
            result.sessions[game] = Array((theirs.filter { !known.contains($0) } + ours).suffix(WinCloud.sessionLimit))
        }
        return result
    }
}

enum WinCloud {
    static let keyPrefix = "wins.\(SharedEntitlements.appKey)."

    /// The most games a device names, the latest ones, so its snapshot stays around 15 KB a game at
    /// the very worst. The store holds 1 MB, shared with the themes and PocketPoker's stats.
    static let sessionLimit = 1000

    /// A game's name in a snapshot: half its ID, which is plenty to tell a player's games apart.
    static func sessionTag(_ id: UUID) -> String {
        withUnsafeBytes(of: id.uuid) { Data($0.prefix(8)).base64EncodedString().replacingOccurrences(of: "=", with: "") }
    }

    /// Writes this device's snapshot, unless the store already says the same.
    static func publish(_ snapshot: WinSnapshot, as deviceID: String, to backend: WinCloudBackend) {
        let key = keyPrefix + deviceID
        guard own(deviceID, in: backend) != snapshot, let data = try? JSONEncoder().encode(snapshot) else { return }
        backend.setWinData(data, forKey: key)
        backend.pushWins()
    }

    /// What this device last published.
    static func own(_ deviceID: String, in backend: WinCloudBackend) -> WinSnapshot? {
        backend.winData(forKey: keyPrefix + deviceID).flatMap { try? JSONDecoder().decode(WinSnapshot.self, from: $0) }
    }

    /// Every other device's snapshot.
    static func others(than deviceID: String, in backend: WinCloudBackend) -> [WinSnapshot] {
        backend.winEntries
            .filter { $0.key.hasPrefix(keyPrefix) && $0.key != keyPrefix + deviceID }
            .compactMap { ($0.value as? Data).flatMap { try? JSONDecoder().decode(WinSnapshot.self, from: $0) } }
    }

    /// The wins other devices add to this one's, by game: theirs added up, less the games already
    /// counted here or on another of them.
    static func added(by others: [WinSnapshot], to local: WinSnapshot) -> [String: Int] {
        var result: [String: Int] = [:]
        for game in Set(others.flatMap { $0.wins.keys }) {
            var counted = Set(local.sessions[game] ?? [])
            for device in others {
                let named = Set(device.sessions[game] ?? [])
                let again = named.intersection(counted).count
                result[game, default: 0] += max(0, (device.wins[game] ?? 0) - again)
                counted.formUnion(named)
            }
        }
        return result
    }
}

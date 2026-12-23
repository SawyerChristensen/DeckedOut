//
//  WinTracker.swift
//  DeckedOut
//
//  Created by Sawyer Christensen on 4/25/26.
//

import Foundation

/// The player's wins in each game: those counted on this device, kept in its defaults, and those from
/// their other devices, over iCloud (`WinCloud`).
final class WinTracker: @unchecked Sendable { // `added` is behind `lock`; the rest is constant, or safe from any thread
    static let shared = WinTracker()

    /// Posted on the main thread when wins from another device have changed the counts.
    static let didChange = Notification.Name("WinTracker.didChange")

    static let gameTitles = ["Gin Rummy", "Crazy 8s", "Golf", "Cribbage", "Spades", "Hearts", "Euchre", "Idiot", "Scopa", "Whot", "Yaniv"]

    private static let legacyGinKey = "ginWins" // <- set for deprecation on a later update
    private static let deviceIDKey = "winsDeviceID"
    private static let sessionsKey = "winsCountedSessions"

    private let defaults: UserDefaults
    private let cloud: WinCloudBackend
    private var observer: NSObjectProtocol?

    /// Whether this device's name (`deviceID`) has settled, and can be published under. Messages can
    /// have several of the extension's processes up at once, each making up a name the first time; by
    /// `namingDelay` later they've all read back the one that stuck. Published under two names, a
    /// device's wins would count twice for good. Main thread only, once `init` is done.
    private var isNamed: Bool

    private let lock = NSLock()
    /// The wins other devices add to this one's, by key. Worked out when either side changes, as the
    /// counts are read on every frame of the menu's animations.
    private var added: [String: Int] = [:]

    init(defaults: UserDefaults = .standard, cloud: WinCloudBackend = NSUbiquitousKeyValueStore.default, namingDelay: TimeInterval = 2) {
        self.defaults = defaults
        self.cloud = cloud
        isNamed = defaults.string(forKey: Self.deviceIDKey) != nil
        // Move the old Gin count to its new key, once.
        let ginKey = Self.key(for: "Gin Rummy")
        let legacyWins = defaults.integer(forKey: Self.legacyGinKey)
        if legacyWins > 0, defaults.object(forKey: ginKey) == nil {
            defaults.set(legacyWins, forKey: ginKey)
            defaults.removeObject(forKey: Self.legacyGinKey)
        }
        observer = NotificationCenter.default.addObserver(
            forName: NSUbiquitousKeyValueStore.didChangeExternallyNotification,
            object: cloud,
            queue: .main
        ) { [weak self] _ in
            self?.sync()
        }
        sync()
        if !isNamed {
            DispatchQueue.main.asyncAfter(deadline: .now() + namingDelay) { [weak self] in
                self?.isNamed = true
                self?.sync()
            }
        }
    }

    deinit {
        if let observer { NotificationCenter.default.removeObserver(observer) }
    }

    private static func key(for gameTitle: String) -> String {
        return "\(gameTitle.lowercased().replacingOccurrences(of: " ", with: "_"))_wins"
    }

    // MARK: - Counts

    func getWinCount(for gameTitle: String) -> Int {
        let key = Self.key(for: gameTitle)
        return defaults.integer(forKey: key) + lock.withLock { added[key] ?? 0 }
    }

    var totalWins: Int {
        Self.gameTitles.reduce(0) { $0 + getWinCount(for: $1) }
    }

    func incrementWins(for gameTitle: String) {
        let key = Self.key(for: gameTitle)
        defaults.set(defaults.integer(forKey: key) + 1, forKey: key)
        sync()
    }

    func recordWinOnce(for gameTitle: String, sessionID: UUID) {
        let gameKey = Self.key(for: gameTitle)
        let countedKey = gameKey + Self.countedInfix + sessionID.uuidString
        guard !defaults.bool(forKey: countedKey) else { return }
        var sessions = countedSessions() // before the flag is set, which it may be made from
        defaults.set(true, forKey: countedKey)
        sessions[gameKey] = Array(((sessions[gameKey] ?? []) + [WinCloud.sessionTag(sessionID)]).suffix(WinCloud.sessionLimit))
        defaults.set(sessions, forKey: Self.sessionsKey)
        incrementWins(for: gameTitle)
    }

    // MARK: - Sync

    /// Publishes this device's wins and takes in the other devices'. Costs little, and writes nothing
    /// when nothing has changed; called on each opening of the app and each win, and when iCloud
    /// brings something in.
    func sync() {
        let deviceID = deviceID
        var local = localSnapshot()
        // Restored from an older backup, this device has said more than it now remembers.
        if let published = WinCloud.own(deviceID, in: cloud) {
            let caughtUp = local.caughtUp(with: published)
            if caughtUp != local {
                for (key, wins) in caughtUp.wins { defaults.set(wins, forKey: key) }
                defaults.set(caughtUp.sessions, forKey: Self.sessionsKey)
                local = caughtUp
            }
        }
        if isNamed, !local.wins.isEmpty {
            WinCloud.publish(local, as: deviceID, to: cloud)
        }
        let fresh = WinCloud.added(by: WinCloud.others(than: deviceID, in: cloud), to: local)
        let changed = lock.withLock {
            defer { added = fresh }
            return added != fresh
        }
        guard changed else { return }
        // Never at once: the first count asked for may be asked for by a view being drawn.
        DispatchQueue.main.async { NotificationCenter.default.post(name: Self.didChange, object: self) }
    }

    /// This device's name in iCloud. Kept beside the counts, not in the App Group, so that the two go
    /// together: deleting the app takes both, and the old name's snapshot then counts as another
    /// device's, which brings the wins back when the app is installed again.
    private var deviceID: String {
        if let known = defaults.string(forKey: Self.deviceIDKey) { return known }
        let minted = UUID().uuidString
        defaults.set(minted, forKey: Self.deviceIDKey)
        return minted
    }

    private func localSnapshot() -> WinSnapshot {
        var wins: [String: Int] = [:]
        for key in Self.gameTitles.map(Self.key) {
            let count = defaults.integer(forKey: key)
            if count > 0 { wins[key] = count }
        }
        return WinSnapshot(wins: wins, sessions: countedSessions())
    }

    private static let countedInfix = "_counted_"

    /// The games counted here, by key. Made the first time from the flags `recordWinOnce` has always
    /// left behind, for the wins from before they were synced.
    private func countedSessions() -> [String: [String]] {
        if let known = defaults.dictionary(forKey: Self.sessionsKey) as? [String: [String]] { return known }
        var sessions: [String: [String]] = [:]
        for flag in defaults.dictionaryRepresentation().keys.sorted() {
            guard let infix = flag.range(of: Self.countedInfix), let id = UUID(uuidString: String(flag[infix.upperBound...])) else { continue }
            sessions[String(flag[..<infix.lowerBound]), default: []].append(WinCloud.sessionTag(id))
        }
        sessions = sessions.mapValues { Array($0.suffix(WinCloud.sessionLimit)) }
        defaults.set(sessions, forKey: Self.sessionsKey)
        return sessions
    }
}

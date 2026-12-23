//
//  win_sync.swift
//  DeckedOut
//
//  Standalone scenarios for the wins' sync between devices (`WinTracker`, `WinCloud`), on the real
//  types with a stand-in for iCloud. From the repository's root:
//
//    swiftc -o /tmp/win_sync -parse-as-library \
//      "DeckedOut MessagesExtension/Themes/SharedEntitlements.swift" \
//      "DeckedOut MessagesExtension/Utility/WinCloud.swift" \
//      "DeckedOut MessagesExtension/Utility/WinTracker.swift" \
//      scripts/tests/win_sync.swift && /tmp/win_sync
//

import Foundation

final class FakeCloud: WinCloudBackend {
    var store: [String: Data] = [:]
    var writes = 0
    func winData(forKey key: String) -> Data? { store[key] }
    func setWinData(_ data: Data, forKey key: String) { store[key] = data; writes += 1 }
    var winEntries: [String: Any] { store }
    func pushWins() {}
}

/// A device: its defaults, and the tracker its app runs. `relaunch` starts the app again.
final class Device {
    let suite = "win_sync.\(UUID().uuidString)"
    let defaults: UserDefaults
    let cloud: FakeCloud
    private(set) var wins: WinTracker!

    init(_ cloud: FakeCloud, setUp: (UserDefaults) -> Void = { _ in }) {
        self.cloud = cloud
        defaults = UserDefaults(suiteName: suite)!
        setUp(defaults)
        relaunch()
    }
    func relaunch() {
        wins = WinTracker(defaults: defaults, cloud: cloud, namingDelay: 0)
        settle()
    }
    deinit { defaults.removePersistentDomain(forName: suite) }
}

func settle() { RunLoop.main.run(until: Date().addingTimeInterval(0.05)) }

@main
enum WinSyncTests {
    static var failures = 0

    static func expect(_ got: Int, _ wanted: Int, _ what: String) {
        if got != wanted { failures += 1 }
        print(got == wanted ? "ok  " : "FAIL", what, got == wanted ? "" : "— got \(got), wanted \(wanted)")
    }

    static func main() {
        do {
            let cloud = FakeCloud()
            let phone = Device(cloud), pad = Device(cloud)
            for _ in 0..<3 { phone.wins.incrementWins(for: "Gin Rummy") }
            pad.wins.incrementWins(for: "Gin Rummy")
            pad.wins.incrementWins(for: "Golf")
            phone.wins.sync(); pad.wins.sync()
            expect(phone.wins.getWinCount(for: "Gin Rummy"), 4, "two devices' wins add up")
            expect(pad.wins.getWinCount(for: "Gin Rummy"), 4, "and the same on the other")
            expect(phone.wins.totalWins, 5, "total across games")
            let writes = cloud.writes
            for _ in 0..<5 { phone.wins.sync(); pad.wins.sync(); phone.relaunch() }
            expect(phone.wins.getWinCount(for: "Gin Rummy"), 4, "syncing again counts nothing twice")
            expect(cloud.writes, writes, "nor writes anything")
            phone.wins.incrementWins(for: "Gin Rummy")
            expect(phone.wins.getWinCount(for: "Gin Rummy"), 5, "a win after a sync counts once")
            expect(phone.defaults.integer(forKey: "gin_rummy_wins"), 4, "only its own wins are kept on a device")
        }
        do {
            let cloud = FakeCloud()
            let phone = Device(cloud), pad = Device(cloud), old = Device(cloud)
            let game = UUID()
            for device in [phone, pad, old] {
                device.wins.recordWinOnce(for: "Golf", sessionID: game)
                device.wins.recordWinOnce(for: "Golf", sessionID: game)
            }
            pad.wins.recordWinOnce(for: "Golf", sessionID: UUID())
            for device in [phone, pad, old] { device.wins.sync() }
            for device in [phone, pad, old] {
                expect(device.wins.getWinCount(for: "Golf"), 2, "a game opened on three devices counts once")
            }
        }
        do {
            // From before the sync: counts, flags, and the oldest Gin key.
            let cloud = FakeCloud(), game = UUID()
            let before: (UserDefaults) -> Void = {
                $0.set(7, forKey: "ginWins")
                $0.set(2, forKey: "golf_wins")
                $0.set(true, forKey: "golf_wins_counted_\(game.uuidString)")
                $0.set(true, forKey: "golf_wins_counted_\(UUID().uuidString)")
            }
            let phone = Device(cloud, setUp: before)
            expect(phone.wins.getWinCount(for: "Gin Rummy"), 7, "the oldest Gin count is kept")
            expect(phone.wins.getWinCount(for: "Golf"), 2, "existing wins are kept")
            phone.wins.recordWinOnce(for: "Golf", sessionID: game)
            expect(phone.wins.getWinCount(for: "Golf"), 2, "a game counted before the sync isn't counted again")
            let pad = Device(cloud) { $0.set(1, forKey: "golf_wins"); $0.set(true, forKey: "golf_wins_counted_\(game.uuidString)") }
            expect(pad.wins.getWinCount(for: "Golf"), 2, "nor when both devices had counted it by then")
            expect(pad.wins.getWinCount(for: "Gin Rummy"), 7, "existing wins reach a new device")
        }
        do {
            let cloud = FakeCloud()
            let phone = Device(cloud)
            for _ in 0..<4 { phone.wins.incrementWins(for: "Crazy 8s") }
            let again = Device(cloud)
            expect(again.wins.getWinCount(for: "Crazy 8s"), 4, "deleted and installed again, the wins come back")

            // Restored from a backup made two wins ago: same name, fewer wins.
            phone.defaults.set(2, forKey: "crazy_8s_wins")
            phone.relaunch()
            expect(phone.wins.getWinCount(for: "Crazy 8s"), 4, "an older backup catches up")
            expect(again.wins.getWinCount(for: "Crazy 8s"), 4, "and doesn't take wins from the others")
        }
        do {
            let cloud = FakeCloud()
            cloud.store["playerStats.PocketPoker.x"] = Data("{}".utf8)
            cloud.store[WinCloud.keyPrefix + "broken"] = Data("nonsense".utf8)
            cloud.store[WinCloud.keyPrefix + "later"] = Data(#"{"wins":{"golf_wins":3},"other":1}"#.utf8)
            let phone = Device(cloud)
            expect(phone.wins.getWinCount(for: "Golf"), 3, "other data is passed over, and missing fields allowed")
        }
        do {
            let cloud = FakeCloud()
            let phone = Device(cloud), pad = Device(cloud)
            var told = 0
            let token = NotificationCenter.default.addObserver(forName: WinTracker.didChange, object: phone.wins, queue: .main) { _ in told += 1 }
            pad.wins.incrementWins(for: "Golf")
            NotificationCenter.default.post(name: NSUbiquitousKeyValueStore.didChangeExternallyNotification, object: cloud)
            settle()
            expect(told, 1, "the menu is told of wins from elsewhere")
            NotificationCenter.default.post(name: NSUbiquitousKeyValueStore.didChangeExternallyNotification, object: cloud)
            settle()
            expect(told, 1, "but not when nothing has changed")
            NotificationCenter.default.removeObserver(token)
        }
        do {
            // Two processes, each up for the first time at once.
            let cloud = FakeCloud()
            let phone = Device(cloud) { $0.set(5, forKey: "golf_wins") }
            expect(cloud.store.count, 1, "one device, one name")
            let fresh = UserDefaults(suiteName: "win_sync.race.\(UUID().uuidString)")!
            fresh.set(5, forKey: "golf_wins")
            let raceCloud = FakeCloud()
            let first = WinTracker(defaults: fresh, cloud: raceCloud, namingDelay: 0.02)
            expect(raceCloud.store.count, 0, "nothing is published under a name just made up")
            fresh.set("the-other-process's", forKey: "winsDeviceID")
            settle()
            expect(raceCloud.store.count, 1, "only under the one that stuck")
            expect(first.getWinCount(for: "Golf"), 5, "and the wins count once")
            _ = phone
        }
        print(failures == 0 ? "All passed." : "\(failures) FAILED")
        exit(failures == 0 ? 0 : 1)
    }
}

import Foundation

// Stand-ins for the app's singletons that the shared views and the theme files name, beside the ones the table
// harness already has for the managers (its Shims.swift is compiled too: sounds, haptics, wins, Game Center, and
// a settings store kept in memory). Nothing here reaches the store, iCloud or the disk.

@MainActor final class StoreManager {
    static let shared = StoreManager()
    let themeAvailabilityRevision = 0
    let storefrontCountryCode: String? = nil
    func directlyOwns(_ productID: String?) -> Bool { false }
}

enum SharedEntitlements {
    static let appGroupID = "render.nowhere"
    static let appKey = "DeckedOut"
}

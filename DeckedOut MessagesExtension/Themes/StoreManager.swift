//
//  StoreManager.swift
//  DeckedOut
//
//  Created by Sawyer Christensen on 5/20/26.
//

import Foundation
import StoreKit

@MainActor
final class StoreManager: ObservableObject {
    static let shared = StoreManager()

    @Published private(set) var products: [String: Product] = [:]
    @Published private(set) var ownedProductIDs: Set<String> = []
    @Published private(set) var purchaseInFlight: String? = nil // productID currently being purchased, if any
    /// The App Store storefront's country, as an ISO 3166-1 *alpha-3* code (e.g. `"AUS"`). `nil` until
    /// `start()` has resolved the storefront. Used as an additional signal for region-gated themes.
    @Published private(set) var storefrontCountryCode: String? = nil

    /// Canonical IDs (e.g. `"Theme.Koi"`) owned through the sister app, PocketPoker. Merged into
    /// `isOwned` / `directlyOwns` so a theme bought in either app is usable in both.
    /// See `SharedEntitlements` for how this crosses the app boundary.
    @Published private(set) var sisterCanonicalIDs: Set<String> = []

    /// Non-consumable IAP that grants every other paid IAP.
    static let masterUnlockProductID = "Sawyer.DeckedOut.MasterUnlock"

    /// A master unlock is deliberately a master unlock for *both* games: bought in either app, it
    /// grants every paid theme here too. The sister app only ever publishes the master unlock
    /// itself (not the themes it implies), so this check is what expands it on the far side.
    var ownsMasterUnlock: Bool {
        ownedProductIDs.contains(Self.masterUnlockProductID)
            || sisterCanonicalIDs.contains(SharedEntitlements.masterUnlockCanonical)
    }

    /// Consumables sold beside the themes — PocketPoker's chip packs. Set both before `start()`.
    var consumableProductIDs: [String] = []
    /// Handed every verified consumable transaction before it's finished: one just bought, one
    /// that went through while the app was away (Ask to Buy, an interrupted purchase), or one
    /// since refunded (`revocationDate` set). A consumable is gone from the App Store's ledger
    /// once finished, so this is the only chance to pay it out. It can be handed the same
    /// transaction more than once, and has to pay out once.
    var consumableHandler: ((Transaction) -> Void)?

    private var updatesTask: Task<Void, Never>?
    private var cloudObserver: NSObjectProtocol?
    private var hasStarted = false

    private init() {}

    deinit {
        if let cloudObserver { NotificationCenter.default.removeObserver(cloudObserver) }
    }

    /// Idempotent: starts the transaction listener and loads products + entitlements.
    func start() async {
        guard !hasStarted else { return }
        hasStarted = true
        if let storefront = await Storefront.current {
            storefrontCountryCode = storefront.countryCode
        }
        observeSisterEntitlements()
        updatesTask = listenForTransactions()
        await loadProducts()
        await refreshEntitlements()
    }

    /// Re-read what the sister app owns. Two plist reads and no StoreKit round-trip, so this is
    /// cheap enough to call on every activation — which is necessary: a same-device purchase in the
    /// sister app just writes the App Group, with no notification this process would otherwise see.
    /// Call from `willBecomeActive(with:)`.
    func refreshSisterEntitlements() {
        SharedEntitlements.synchronizeCloud()
        sisterCanonicalIDs = SharedEntitlements.fromSisterApps()
    }

    /// Covers the other direction: a purchase made in the sister app on *another* device, which
    /// arrives as an iCloud change rather than an activation.
    private func observeSisterEntitlements() {
        SharedEntitlements.synchronizeCloud()
        cloudObserver = NotificationCenter.default.addObserver(
            forName: NSUbiquitousKeyValueStore.didChangeExternallyNotification,
            object: NSUbiquitousKeyValueStore.default,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                self?.sisterCanonicalIDs = SharedEntitlements.fromSisterApps()
            }
        }
    }

    func loadProducts() async {
        let ids = DeckTheme.all.compactMap(\.productID) + consumableProductIDs
        guard !ids.isEmpty else { return }
        do {
            let fetched = try await Product.products(for: ids)
            products = Dictionary(uniqueKeysWithValues: fetched.map { ($0.id, $0) })
        } catch {
            // Network unavailable, sandbox not signed in, etc. UI falls back to "—".
        }
    }

    func refreshEntitlements() async {
        var owned: Set<String> = []
        for await result in Transaction.currentEntitlements {
            if case .verified(let transaction) = result {
                owned.insert(transaction.productID)
            }
        }
        ownedProductIDs = owned
        SharedEntitlements.publish(localProductIDs: owned)
        sisterCanonicalIDs = SharedEntitlements.fromSisterApps()
    }

    /// Returns true if the purchase completed (or was already owned). False on cancel/pending/failure.
    @discardableResult
    func purchase(_ productID: String) async -> Bool {
        if isOwned(productID) { return true }
        guard let product = products[productID] else { return false }

        purchaseInFlight = productID
        defer { purchaseInFlight = nil }

        do {
            let result = try await product.purchase()
            switch result {
            case .success(let verification):
                if case .verified(let transaction) = verification {
                    ownedProductIDs.insert(transaction.productID)
                    await transaction.finish()
                    SharedEntitlements.publish(localProductIDs: ownedProductIDs)
                    return true
                }
                return false
            case .userCancelled, .pending:
                return false
            @unknown default:
                return false
            }
        } catch {
            return false
        }
    }

    /// Buys a consumable and hands it to `consumableHandler`. True once it's been paid out.
    /// False on cancel/pending/failure — a pending one arrives through `Transaction.updates` if
    /// it's approved later.
    @discardableResult
    func purchaseConsumable(_ productID: String) async -> Bool {
        guard let product = products[productID], let consumableHandler else { return false }

        purchaseInFlight = productID
        defer { purchaseInFlight = nil }

        guard let result = try? await product.purchase(),
              case .success(.verified(let transaction)) = result else { return false }
        consumableHandler(transaction)
        await transaction.finish()
        return true
    }

    /// Required for non-consumable IAPs. Wire up to a "Restore Purchases" button.
    ///
    /// Note this only restores *this* app's ledger — `AppStore.sync()` cannot see PocketPoker's
    /// purchases. Themes bought there come back via `SharedEntitlements` instead, which needs
    /// either PocketPoker installed on this device or the same iCloud account signed in.
    func restore() async {
        try? await AppStore.sync()
        await refreshEntitlements()
    }

    /// Convenience: free themes (productID == nil) always count as owned.
    /// Owning the master-unlock IAP also counts as owning any individual paid IAP.
    func isOwned(_ productID: String?) -> Bool {
        guard let id = productID else { return true }
        if ownsMasterUnlock { return true }
        return ownedProductIDs.contains(id)
            || sisterCanonicalIDs.contains(SharedEntitlements.canonical(id))
    }

    /// True only if this exact IAP was purchased directly — master unlock does NOT count.
    /// Used to keep a region-gated flag visible after the player leaves that region: only a flag
    /// they truly bought should follow them abroad. Master-unlock owners see out-of-region flags
    /// only while they're in that region (and equip them free via `isOwned`).
    func directlyOwns(_ productID: String?) -> Bool {
        guard let id = productID else { return true }
        return ownedProductIDs.contains(id)
            || sisterCanonicalIDs.contains(SharedEntitlements.canonical(id))
    }

    /// Localized price for a product ID, or nil if products haven't loaded yet or IAPs are disabled.
    func displayPrice(for productID: String) -> String? {
        //guard let product = products[productID] else { return nil}
            
        // Reformat $1.00 -> $1
        //return product.price.formatted(
        //    product.priceFormatStyle.precision(.fractionLength(0...2))
        //)
        return products[productID]?.displayPrice
    }

    private func listenForTransactions() -> Task<Void, Never> {
        return Task { [weak self] in
            for await result in Transaction.updates {
                guard case .verified(let transaction) = result else { continue }
                if transaction.productType == .consumable {
                    // Left unfinished where nothing can pay it out — the Messages extension sees
                    // the app's transactions too — so it's still there for the process that can.
                    guard let handler = self?.consumableHandler else { continue }
                    handler(transaction)
                    await transaction.finish()
                    continue
                }
                await transaction.finish()
                // Full recompute, not an insert: a revocation has to be able to *shrink* the
                // snapshot published to the sister app, not just grow it.
                await self?.refreshEntitlements()
            }
        }
    }
}

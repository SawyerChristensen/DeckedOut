//
//  StoreManager.swift
//  DeckedOut
//
//  Created by Sawyer Christensen on 5/20/26.
//

import Foundation
import OSLog
import StoreKit

/// What `work` answers, or nil if it hasn't within `limit`: it's cancelled then, and not waited for.
@MainActor
func answer<T: Sendable>(within limit: Duration, of work: @escaping @MainActor () async -> T) async -> T? {
    let (answers, answered) = AsyncStream<T?>.makeStream()
    let asking = Task { @MainActor in answered.yield(await work()) }
    let clock = Task { @MainActor in
        try? await Task.sleep(for: limit)
        answered.yield(nil)
    }
    defer {
        asking.cancel()
        clock.cancel()
    }
    for await first in answers { return first }
    return nil
}

private let storeLog = Logger(subsystem: Bundle.main.bundleIdentifier ?? "", category: "Store")

@MainActor
final class StoreManager: ObservableObject {
    static let shared = StoreManager()

    @Published private(set) var products: [String: Product] = [:]
    /// Each product's price as the App Store last gave it, kept in the App Group for every launch
    /// after: the App Store takes seconds to answer after a launch, and until it did the Chip Bank
    /// opened with every price blank and no Pocket Poker+ shelf, then re-laid itself out as they
    /// arrived (docs/performance.md §2g). `displayPrice(for:)` falls back on it; a purchase waits for
    /// the real product. Replaced wholesale by each answer, so a product no longer sold here goes
    /// within seconds of a launch.
    private var lastDisplayPrices: [String: String]
    private static let lastDisplayPricesKey = "lastDisplayPrices.\(SharedEntitlements.appKey)"
    private static var groupDefaults: UserDefaults? { UserDefaults(suiteName: SharedEntitlements.appGroupID) }
    @Published private(set) var ownedProductIDs: Set<String> = [] { didSet { themeAvailabilityRevision += 1 } }
    @Published private(set) var purchaseInFlight: String? = nil // productID currently being purchased, if any
    /// Why the last purchase failed, in a few characters: "systemError.ASD:500", "noProduct.slow",
    /// "unverified.invalidSignature" (`code(for:)`). Nil if it went through, was cancelled or is pending.
    private(set) var purchaseFailure: String?
    /// Why the products aren't here, the same way: "slow" while they're still being fetched.
    private var productsFailure: String?
    /// The App Store storefront's country, as an ISO 3166-1 *alpha-3* code (e.g. `"AUS"`). `nil` until
    /// `start()` has resolved the storefront. Used as an additional signal for region-gated themes.
    @Published private(set) var storefrontCountryCode: String? = nil { didSet { themeAvailabilityRevision += 1 } }

    /// Canonical IDs (e.g. `"Theme.Koi"`) owned through the sister app, PocketPoker. Merged into
    /// `isOwned` / `directlyOwns` so a theme bought in either app is usable in both.
    /// See `SharedEntitlements` for how this crosses the app boundary.
    @Published private(set) var sisterCanonicalIDs: Set<String> = [] { didSet { themeAvailabilityRevision += 1 } }

    /// Bumped whenever anything `DeckTheme.available` reads from here changes, so that list can be
    /// worked out once per change rather than on every read — the menu reads it dozens of times a frame.
    private(set) var themeAvailabilityRevision = 0

    /// Non-consumable IAP that grants every other paid IAP.
    static let masterUnlockProductID = "Sawyer.DeckedOut.MasterUnlock"

    /// A master unlock is deliberately a master unlock for *both* games: bought in either app, it
    /// grants every paid theme here too. The sister app only ever publishes the master unlock
    /// itself (not the themes it implies), so this check is what expands it on the far side.
    var ownsMasterUnlock: Bool {
        ownedProductIDs.contains(Self.masterUnlockProductID)
            || sisterCanonicalIDs.contains(SharedEntitlements.masterUnlockCanonical)
    }

    /// Pocket Poker+, PocketPoker's monthly subscription, sold at the foot of its Chip Bank: while it
    /// lasts, every paid card back is the player's (`isOwned`) — in the app and its Messages extension,
    /// never across to the sister app. The rest of its perks are the server's, on the wallet. Nil in
    /// DeckedOut, which sells no subscription.
    static let plusProductID: String? = nil

    /// Pocket Poker+ while it's in effect: its latest transaction, as `Transaction.currentEntitlements`
    /// has it — so not once it's expired or been refunded — signed, for PocketPoker's server. Nil
    /// without it.
    @Published private(set) var plus: Subscription?

    struct Subscription: Equatable {
        let transactionID: UInt64
        /// When the period paid for ends.
        let expirationDate: Date?
        /// The transaction as the App Store signed it (`jwsRepresentation`).
        let jws: String
    }

    /// Whether Pocket Poker+ is in effect now.
    var ownsPlus: Bool {
        guard let plus else { return false }
        return (plus.expirationDate ?? .distantFuture) > .now
    }

    /// The themes Pocket Poker+ unlocks: every one that's sold, the backs and the full decks — not the
    /// starter pack's own back, which stays the starter's.
    private static let plusThemes = Set(DeckTheme.all.filter { !$0.isPackExclusive }.compactMap(\.productID))

    /// Consumables sold beside the themes — PocketPoker's chip packs. Set both before `start()`.
    var consumableProductIDs: [String] = []
    /// Handed every verified consumable transaction, with its signed form, before it's finished: one
    /// just bought, one that went through while the app was away (Ask to Buy, an interrupted
    /// purchase), or one since refunded (`revocationDate` set). Answers whether it's been paid out —
    /// PocketPoker's server has credited it — and only then is it finished: a consumable is gone from
    /// the App Store's ledger once finished. Until then it's handed over again, at launch and by
    /// `retryUnfinishedConsumables()`. It can be handed the same transaction more than once, and has
    /// to pay out once.
    var consumableHandler: ((VerificationResult<Transaction>) async -> Bool)?

    private var updatesTask: Task<Void, Never>?
    private var cloudObserver: NSObjectProtocol?
    private var hasStarted = false
    private var isRetryingConsumables = false
    /// The fetch under way, for a second caller to wait on rather than start another.
    private var productsFetch: Task<Void, Never>?
    /// Consumables `purchaseConsumable` is paying out right now, left to it. Handed over again
    /// meanwhile — as unfinished, say, on the return from the App Store's sheet — a purchase was
    /// posted to the server twice, and the repeat's answer could arrive first: the chips on the
    /// stack with nothing to say they'd just been bought, and the first answer, which had the
    /// chips fly in, then thrown away as older.
    private var payingOut: Set<UInt64> = []

    private init() {
        lastDisplayPrices = Self.groupDefaults?.dictionary(forKey: Self.lastDisplayPricesKey) as? [String: String] ?? [:]
    }

    deinit {
        if let cloudObserver { NotificationCenter.default.removeObserver(cloudObserver) }
    }

    /// Idempotent: starts the transaction listener and loads products + entitlements.
    func start() async {
        guard !hasStarted else { return }
        hasStarted = true
        observeSisterEntitlements()
        updatesTask = listenForTransactions()
        // The products first — the Chip Bank is waiting on their prices — with the storefront asked
        // for alongside them rather than ahead of them.
        async let storefront = Storefront.current
        await loadProducts()
        if let storefront = await storefront {
            storefrontCountryCode = storefront.countryCode
        }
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

    /// Everything the App Store sells here. A pack-exclusive theme has no product of its own, and
    /// asking for one would leave `loadProductsIfMissing` fetching again on every activation.
    private var productIDs: [String] {
        DeckTheme.all.filter { !$0.isPackExclusive }.compactMap(\.productID) + consumableProductIDs + [Self.plusProductID].compactMap { $0 }
    }

    /// Fetches every product. A second call while one is under way waits for that one's answer.
    func loadProducts() async {
        if let productsFetch { return await productsFetch.value }
        let ids = productIDs
        guard !ids.isEmpty else { return }
        productsFailure = "slow"
        let fetch = Task { @MainActor [self] in
            do {
                let fetched = try await Product.products(for: ids)
                // An empty answer is a failed fetch too; keep whatever an earlier one found.
                guard !fetched.isEmpty else {
                    productsFailure = "empty"
                    return
                }
                productsFailure = nil
                products = Dictionary(uniqueKeysWithValues: fetched.map { ($0.id, $0) })
                lastDisplayPrices = Dictionary(uniqueKeysWithValues: fetched.map { ($0.id, $0.displayPrice) })
                Self.groupDefaults?.set(lastDisplayPrices, forKey: Self.lastDisplayPricesKey)
            } catch {
                // Network unavailable, sandbox not signed in, etc. UI falls back to the last price
                // seen, or "—", until `loadProductsIfMissing()` tries again.
                productsFailure = Self.code(for: error)
            }
        }
        productsFetch = fetch
        await fetch.value
        productsFetch = nil
    }

    /// Fetches the products again if any are missing. `start()` fetches once per process, and a
    /// Messages extension's process lives across many openings, so a fetch that failed at launch
    /// (offline, the App Store slow to answer) would otherwise leave every paid theme at "—", with
    /// nothing to buy, until the system killed it. Call on every activation.
    func loadProductsIfMissing() async {
        guard hasStarted, productIDs.contains(where: { products[$0] == nil }) else { return }
        await loadProducts()
    }

    /// The product to buy. If the App Store hasn't sent it yet — the price showing is an earlier
    /// launch's — it's waited for, but only `productPatience`: a tap on a price never sits spinning.
    /// The fetch goes on without the tap, for the next one to find it there.
    private func productToBuy(_ productID: String) async -> Product? {
        purchaseFailure = nil
        if products[productID] == nil {
            _ = await answer(within: Self.productPatience) { await self.loadProducts() }
        }
        guard let product = products[productID] else {
            failed(productID, "noProduct." + (productsFailure ?? "notSold"))
            return nil
        }
        return product
    }

    private static let productPatience: Duration = .seconds(3)

    /// Keeps why buying `productID` failed: in `purchaseFailure`, for whoever counts purchases, and with
    /// the whole of `error` in the device's log.
    private func failed(_ productID: String, _ why: String, _ error: (any Error)? = nil) {
        purchaseFailure = why
        storeLog.error("Buying \(productID, privacy: .public) failed: \(why, privacy: .public) \(error.map { String(reflecting: $0) } ?? "")")
    }

    /// `error` in a few characters: its case if it's one of StoreKit's, and the domain and code of it, or
    /// of each error under it, otherwise.
    private static func code(for error: any Error) -> String {
        var parts: [String] = []
        var next: (any Error)? = error
        while let error = next, parts.count < 4 {
            next = nil
            switch error {
            case StoreKitError.systemError(let under):
                parts.append("systemError")
                next = under
            case StoreKitError.networkError(let under):
                parts.append("networkError")
                next = under
            case is StoreKitError, is Product.PurchaseError, is VerificationResult<Transaction>.VerificationError:
                parts.append(String(describing: error))
            default:
                let error = error as NSError
                parts.append("\(error.domain.replacingOccurrences(of: "ErrorDomain", with: "")):\(error.code)")
                next = error.userInfo[NSUnderlyingErrorKey] as? any Error
            }
        }
        return parts.joined(separator: ".")
    }

    func refreshEntitlements() async {
        var owned: Set<String> = []
        var plus: Subscription?
        for await result in Transaction.currentEntitlements {
            if case .verified(let transaction) = result {
                owned.insert(transaction.productID)
                if transaction.productID == Self.plusProductID,
                   (transaction.expirationDate ?? .distantFuture) > (plus?.expirationDate ?? .distantPast) {
                    plus = Subscription(transactionID: transaction.id, expirationDate: transaction.expirationDate,
                                        jws: result.jwsRepresentation)
                }
            }
        }
        ownedProductIDs = owned
        if plus != self.plus { self.plus = plus }
        publishOwned()
        sisterCanonicalIDs = SharedEntitlements.fromSisterApps()
        noticePlusEnding()
    }

    /// Once Pocket Poker+ is found to have ended — here, or since the app or its extension last looked —
    /// a theme it unlocked that's still equipped, and that nothing else unlocks, goes back to the
    /// default — a full deck's faces with it. The last answer is kept in the App Group under this app's name, for both to see.
    private func noticePlusEnding() {
        guard Self.plusProductID != nil, let defaults = UserDefaults(suiteName: SharedEntitlements.appGroupID) else { return }
        let key = "plusWasActive.\(SharedEntitlements.appKey)"
        if ownsPlus {
            defaults.set(true, forKey: key)
        } else if defaults.bool(forKey: key) {
            defaults.removeObject(forKey: key)
            if let id = DeckTheme.theme(forLogoCard: CurrentTheme.shared.selectedName)?.productID,
               Self.plusThemes.contains(id), !isOwned(id) {
                CurrentTheme.shared.selectedName = CurrentTheme.defaultName
            }
        }
    }

    /// Hands what's bought here to the sister app: everything but the subscription, whose backs stay
    /// in this app.
    private func publishOwned() {
        SharedEntitlements.publish(localProductIDs: ownedProductIDs.filter { $0 != Self.plusProductID })
    }

    /// Returns true if the purchase completed (or was already owned). False on cancel/pending/failure.
    @discardableResult
    func purchase(_ productID: String) async -> Bool {
        if isOwned(productID) { return true }
        guard let product = await productToBuy(productID) else { return false }

        purchaseInFlight = productID
        defer { purchaseInFlight = nil }

        do {
            let result = try await product.purchase()
            switch result {
            case .success(let verification):
                switch verification {
                case .verified(let transaction):
                    ownedProductIDs.insert(transaction.productID)
                    await transaction.finish()
                    publishOwned()
                    return true
                case .unverified(_, let error):
                    failed(productID, "unverified." + Self.code(for: error), error)
                    return false
                }
            case .userCancelled, .pending:
                return false
            @unknown default:
                failed(productID, "unknownResult")
                return false
            }
        } catch {
            failed(productID, Self.code(for: error), error)
            return false
        }
    }

    /// How buying a consumable went, for the caller to tell the player. Everything but `paidOut` and
    /// `cancelled` needs saying: a consumable that was paid for and not paid out is money taken with
    /// nothing shown for it.
    enum ConsumablePurchase: Equatable {
        /// Bought, paid out by `consumableHandler`, and finished.
        case paidOut
        /// Bought and charged, but `consumableHandler` couldn't pay it out yet. It's left unfinished,
        /// and handed over again by `retryUnfinishedConsumables()` until it is.
        case notPaidOut
        /// Waiting on someone's approval (Ask to Buy) or a bank's check. Arrives through
        /// `Transaction.updates` if it goes through.
        case pending
        case cancelled
        /// The App Store didn't complete it, or what came back couldn't be verified. Not charged.
        case failed
    }

    /// Buys a consumable and hands it to `consumableHandler`, finishing it once that's paid it out.
    @discardableResult
    func purchaseConsumable(_ productID: String) async -> ConsumablePurchase {
        guard let product = await productToBuy(productID) else { return .failed }
        guard let consumableHandler else {
            failed(productID, "noHandler")
            return .failed
        }

        purchaseInFlight = productID
        defer { purchaseInFlight = nil }

        let result: Product.PurchaseResult
        do {
            result = try await product.purchase()
        } catch {
            failed(productID, Self.code(for: error), error)
            return .failed
        }
        switch result {
        case .success(let verification):
            let transaction: Transaction
            switch verification {
            case .verified(let verified):
                transaction = verified
            case .unverified(_, let error):
                failed(productID, "unverified." + Self.code(for: error), error)
                return .failed
            }
            payingOut.insert(transaction.id)
            defer { payingOut.remove(transaction.id) }
            guard await consumableHandler(verification) else { return .notPaidOut }
            await transaction.finish()
            return .paidOut
        case .pending:
            return .pending
        case .userCancelled:
            return .cancelled
        @unknown default:
            failed(productID, "unknownResult")
            return .failed
        }
    }

    /// How subscribing went, for the caller to tell the player.
    enum SubscriptionPurchase: Equatable {
        /// Subscribed, and in `plus`.
        case subscribed
        /// Waiting on someone's approval (Ask to Buy). Arrives through `Transaction.updates` if it goes
        /// through.
        case pending
        case cancelled
        /// The App Store didn't complete it, or what came back couldn't be verified. Not charged.
        case failed
    }

    /// Subscribes to `productID` — Pocket Poker+ — and has it in `plus` once the App Store says so.
    func purchaseSubscription(_ productID: String) async -> SubscriptionPurchase {
        guard let product = await productToBuy(productID) else { return .failed }

        purchaseInFlight = productID
        defer { purchaseInFlight = nil }

        let result: Product.PurchaseResult
        do {
            result = try await product.purchase()
        } catch {
            failed(productID, Self.code(for: error), error)
            return .failed
        }
        switch result {
        case .success(let verification):
            let transaction: Transaction
            switch verification {
            case .verified(let verified):
                transaction = verified
            case .unverified(_, let error):
                failed(productID, "unverified." + Self.code(for: error), error)
                return .failed
            }
            await transaction.finish()
            await refreshEntitlements()
            return .subscribed
        case .pending:
            return .pending
        case .userCancelled:
            return .cancelled
        @unknown default:
            failed(productID, "unknownResult")
            return .failed
        }
    }

    /// Whether Pocket Poker+ renews when the period paid for ends, as the App Store has it — false once
    /// the player has turned it off. Nil without it, or if the App Store couldn't say.
    func plusWillRenew() async -> Bool? {
        guard let id = Self.plusProductID, plus != nil,
              let statuses = try? await products[id]?.subscription?.status else { return nil }
        for status in statuses {
            if case .verified(let transaction) = status.transaction, transaction.productID == id,
               case .verified(let renewal) = status.renewalInfo {
                return renewal.willAutoRenew
            }
        }
        return nil
    }

    /// Hands every consumable still unfinished to `consumableHandler` again — one it couldn't pay out
    /// before, say because the server couldn't be reached — and finishes each it pays out now. Call on
    /// every return to the app, and whenever paying out may have become possible (signing in).
    func retryUnfinishedConsumables() async {
        guard let consumableHandler, !isRetryingConsumables else { return }
        isRetryingConsumables = true
        defer { isRetryingConsumables = false }
        for await result in Transaction.unfinished {
            guard case .verified(let transaction) = result, transaction.productType == .consumable,
                  !payingOut.contains(transaction.id) else { continue }
            if await consumableHandler(result) { await transaction.finish() }
        }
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
    /// Owning the master-unlock IAP also counts as owning any individual paid IAP, but not a theme
    /// that only comes with a pack (`DeckTheme.isPackExclusive`).
    func isOwned(_ productID: String?) -> Bool {
        guard let id = productID else { return true }
        if ownsMasterUnlock, !DeckTheme.packExclusiveProductIDs.contains(id) { return true }
        if ownsPlus, Self.plusThemes.contains(id) { return true }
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

    /// Localized price for a product ID — the App Store's, or the last it gave in an earlier launch
    /// while this one's is still to come. Nil before the first answer ever, or if it isn't sold here.
    func displayPrice(for productID: String) -> String? {
        products[productID]?.displayPrice ?? lastDisplayPrices[productID]
    }

    private func listenForTransactions() -> Task<Void, Never> {
        return Task { [weak self] in
            for await result in Transaction.updates {
                guard case .verified(let transaction) = result else { continue }
                if transaction.productType == .consumable {
                    // Left unfinished where nothing can pay it out — the Messages extension sees
                    // the app's transactions too — so it's still there for the process that can.
                    guard let handler = self?.consumableHandler,
                          self?.payingOut.contains(transaction.id) == false else { continue }
                    if await handler(result) { await transaction.finish() }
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

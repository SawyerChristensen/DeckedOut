//
//  CurrentTheme.swift
//  DeckedOut
//
//  Created by Sawyer Christensen on 5/19/26.
//

import SwiftUI
#if canImport(PocketPokerKit)
import PocketPokerKit
#endif

final class CurrentTheme: ObservableObject {
    static let shared = CurrentTheme()
    static let defaultName = "cardBackRed"
    private static let legacyStorageKey = "selected_card_back"

    /// The equipped back lives in the App Group so the app and its Messages extension share one
    /// selection. Keyed per app: the sister app uses the same group but equips its own theme.
    private static let storageKey = "selected_card_back.\(SharedEntitlements.appKey)"
    private static let groupDefaults = UserDefaults(suiteName: SharedEntitlements.appGroupID) ?? .standard

    /// Darwin notifications cross process boundaries, so a pick in one process reaches the other
    /// while both are alive (e.g. the app and Messages side by side on iPad).
    private static let changeNotification = "\(SharedEntitlements.appGroupID).\(storageKey)" as CFString

    @Published var selectedName: String {
        didSet {
            guard Self.groupDefaults.string(forKey: Self.storageKey) != selectedName else { return }
            Self.groupDefaults.set(selectedName, forKey: Self.storageKey)
            CFNotificationCenterPostNotification(CFNotificationCenterGetDarwinNotifyCenter(),
                                                 CFNotificationName(Self.changeNotification), nil, nil, true)
        }
    }

    /// The player's pick, per deck (keyed by card-back name), between enlarged cards (`true`: drawn,
    /// `CardFace`) and shrunk ones (`false`: the painted fronts), made with the switch at the end of a
    /// hand's button row. Only picks that differ from the deck's default are kept, so a deck with no pick
    /// follows its default — including a default changed in a later update.
    @Published private var frontPicks: [String: Bool] {
        didSet { Self.groupDefaults.set(frontPicks, forKey: Self.frontPicksKey) }
    }
    private static let frontPicksKey = "drawn_fronts.\(SharedEntitlements.appKey)"

    /// Whether the equipped deck's playing cards are dealt enlarged — drawn (`CardFace`): the rank as
    /// big as the corner will hold, in the deck's own suits — rather than as the painted fronts. Every
    /// card on the table follows it, an opponent's included (each still in its own deck's look). The
    /// player's pick for this deck if they've made one; otherwise shrunk, or enlarged for a deck whose
    /// painted fronts can't be read in a hand (`DeckTheme.startsEnlarged`) and for a player whose
    /// text size is above the default (Settings > Display & Brightness > Text Size, or Accessibility >
    /// Display & Text Size > Larger Text) — someone who wants the card readable at a glance, which a
    /// painted front's small index isn't. At the default size or below, other decks start shrunk. A
    /// deck with no painted fronts (`DeckTheme.hasPaintedFronts`) is always enlarged, whatever was picked.
    func drawsFronts(at size: DynamicTypeSize) -> Bool {
        drawsFronts(of: selectedName, at: size)
    }

    /// The same for any deck, by its card back: how it would be dealt were it the equipped one.
    func drawsFronts(of back: String, at size: DynamicTypeSize) -> Bool {
        guard Self.hasPaintedFronts(back) else { return true }
        return frontPicks[back] ?? defaultDrawsFronts(of: back, at: size)
    }

    /// Whether the equipped deck has painted fronts to shrink its cards to, so the switch at the end of a
    /// hand's button row can flip it. False for a deck whose cards are only drawn.
    var canSwitchFronts: Bool { Self.hasPaintedFronts(selectedName) }

    private static func hasPaintedFronts(_ back: String) -> Bool {
        DeckTheme.theme(forLogoCard: back)?.hasPaintedFronts != false
    }

    /// Records the player's pick for the equipped deck — or clears it, when it's the deck's default.
    func setDrawsFronts(_ draws: Bool, at size: DynamicTypeSize) {
        frontPicks[selectedName] = draws == defaultDrawsFronts(of: selectedName, at: size) ? nil : draws
    }

    private func defaultDrawsFronts(of back: String, at size: DynamicTypeSize) -> Bool {
        DeckTheme.theme(forLogoCard: back)?.startsEnlarged == true
            || size > .large //`.large` is iOS's default text size
    }

    /// Memoizes `UIImage(named:)` existence checks. `UIImage(named:)` decodes the asset on
    /// the main thread, so the validating resolvers below (used in transcript/game views to
    /// guard against peer-sent names from a newer version) would otherwise re-decode on every
    /// SwiftUI layout pass. Resolving each name once keeps the checks off the hot path.
    /// Must be accessed from the main thread, which is the case for all SwiftUI `body` callers.
    private static var assetExistenceCache: [String: Bool] = [:]

    /// Looks in the shared catalog (the backs) and in this target's own (the extension's jokers).
    static func imageExists(_ name: String) -> Bool {
        if let cached = assetExistenceCache[name] { return cached }
        let exists = UIImage(named: name, in: .kit, with: nil) != nil || UIImage(named: name) != nil
        assetExistenceCache[name] = exists
        return exists
    }

    /// Resolves a card-back asset name to one that actually exists in this build,
    /// falling back to the default red back when it doesn't. Guards transcript and
    /// game views against blank cards when a peer sends a card-back name from a newer
    /// version — e.g. a theme the recipient won't have until they update.
    static func existingBackName(_ name: String) -> String {
        return imageExists(name) ? name : defaultName
    }

    /// The "Base" image used for letter cards. Falls back to `selectedName` when no `…Base` asset exists.
    var baseName: String {
        let candidate = selectedName + "Base"
        return Self.imageExists(candidate) ? candidate : selectedName
    }

    /// Applies the selected theme's front-card suffix (e.g. `aceClubs` → `aceClubsEnchanted`),
    /// falling back to the un-themed `base` when the theme defines no suffix *or* when the themed
    /// asset doesn't exist in this build. The per-card existence check is memoized by `imageExists`,
    /// so it costs at most one decode per unique name. This lets a theme ship a *partial* set of
    /// custom fronts — e.g. the American Flag theme themes only the jokers and leaves every other
    /// card on the default artwork. Returns `base` when the theme defines no front suffix.
    func themedFrontName(for base: String) -> String {
        Self.themedFrontName(for: base, of: selectedName)
    }

    /// The same for any deck, by its card back.
    static func themedFrontName(for base: String, of back: String) -> String {
        guard let suffix = DeckTheme.theme(forLogoCard: back)?.fronts else { return base }
        let themed = base + suffix
        return imageExists(themed) ? themed : base
    }

    /// Resolves the themed front name for `base`, falling back to the default artwork when the
    /// theme defines no front suffix or the themed asset is absent. Equivalent to
    /// `themedFrontName(for:)` — which now validates per card — and kept for untrusted contexts
    /// (transcript/game views that may render a name sent by a newer version).
    func frontName(for base: String) -> String {
        return themedFrontName(for: base)
    }

    /// Accent color of the currently selected theme. Falls back to `salmonRed` if the
    /// stored card-back name doesn't match a known theme (e.g. a removed/renamed asset).
    var selectedColor: Color {
        return DeckTheme.theme(forLogoCard: selectedName)?.rulesColor ?? Color.salmonRed
    }

    var textColor: Color {
        return DeckTheme.theme(forLogoCard: selectedName)?.textColor ?? Color(.white)
    }

    /// Re-reads the shared selection, picking up a change the other process made while this one
    /// wasn't listening (it was suspended, or the notification was coalesced).
    func reload() {
        guard let stored = Self.groupDefaults.string(forKey: Self.storageKey), stored != selectedName else { return }
        selectedName = stored
    }

    private init() {
        self.frontPicks = Self.groupDefaults.dictionary(forKey: Self.frontPicksKey) as? [String: Bool] ?? [:]

        // Before the App Group, each process kept its own pick in standard defaults. The first
        // process to launch after updating carries its pick over.
        if let stored = Self.groupDefaults.string(forKey: Self.storageKey) {
            self.selectedName = stored
        } else {
            let legacy = UserDefaults.standard.string(forKey: Self.legacyStorageKey) ?? Self.defaultName
            self.selectedName = legacy
            Self.groupDefaults.set(legacy, forKey: Self.storageKey)
        }

        CFNotificationCenterAddObserver(CFNotificationCenterGetDarwinNotifyCenter(),
                                        Unmanaged.passUnretained(self).toOpaque(),
                                        { _, observer, _, _, _ in
                                            guard let observer else { return }
                                            let theme = Unmanaged<CurrentTheme>.fromOpaque(observer).takeUnretainedValue()
                                            DispatchQueue.main.async { theme.reload() }
                                        },
                                        Self.changeNotification, nil, .deliverImmediately)
    }
}

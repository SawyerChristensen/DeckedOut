//
//  SoundManager.swift
//  DeckedOut
//
//  Created by Sawyer Christensen on 12/19/25.
//

import Foundation

/// Every sound the game makes, and how loud. The mixing, the threading, the audio session and
/// everything the system can throw at them live in `AudioEngine`; this only picks files and
/// volumes. Every method returns immediately and is safe from any thread, and any number of
/// sounds can play at once, over the music.
nonisolated final class SoundManager: @unchecked Sendable {
    static let instance = SoundManager()

    private enum Effect {
        static let cardDeal = AudioEngine.Sound("CardDeal", "aac")
        /// Without the encoder's padding it starts with, so that it's heard as the card lands and not 46 ms later.
        static let cardSlap = AudioEngine.Sound("CardSlap", "aac", leadIn: 0.046)
        /// PocketPoker's `card_flip.caf`.
        static let cardFlip = AudioEngine.Sound("CardFlip", "caf")
        static let gameWin = AudioEngine.Sound("GameWin", "mp3")
        static let gameLoss = AudioEngine.Sound("GameLoss", "mp3")

        static let all = [cardDeal, cardSlap, cardFlip, gameWin, gameLoss]
    }

    private static let songs = ["bestElevator", "genericElevator", "jazzyElevator"].map { AudioEngine.Sound($0, "mp3") }
    private static let musicVolume: Float = 0.15

    private let engine = AudioEngine(effects: Effect.all)

    /// Which view controller the music belongs to. iMessage runs several `MSMessagesAppViewController`
    /// instances inside one extension process — the app itself, plus one per live-layout bubble in
    /// the transcript — and every one of them reaches this same shared singleton. Every move sends a
    /// message, every message adds a bubble, and the transcript instances behind it are created and
    /// torn down as that happens; their `willResignActive` must not be able to stop the music
    /// playing in the game sitting on top of them.
    @MainActor private weak var musicOwner: AnyObject?

    private init() {}

    //MARK: - Effects
    func playCardDeal() { engine.play(Effect.cardDeal, volume: 0.3) }

    func playCardSlap() { engine.play(Effect.cardSlap, volume: 0.15) }

    /// A card passing through the middle of the menu's hand, once for each card a swipe or a flick
    /// carries past (see `WheelTicker`). At PocketPoker's wheel volume: a third of the 0.15 it plays
    /// a single card flip at, since a flick runs several together.
    func playWheelFlip() { engine.play(Effect.cardFlip, volume: 0.05) }

    func playGameEnd(didWin: Bool) { engine.play(didWin ? Effect.gameWin : Effect.gameLoss, volume: 0.3) }

    //MARK: - Background Music
    /// Shuffles through the elevator songs until `stopBackgroundMusic`, picking a song back up
    /// where it left off if an interruption paused it.
    @MainActor func startBackgroundMusic(owner: AnyObject) {
        musicOwner = owner
        engine.playMusic(Self.songs, volume: Self.musicVolume)
    }

    /// Only whoever started the music can stop it — see `musicOwner`. A `nil` owner means the
    /// instance that started it is gone, so there is no one left to stop it on behalf of.
    @MainActor func stopBackgroundMusic(owner: AnyObject) {
        guard musicOwner == nil || musicOwner === owner else { return }
        musicOwner = nil
        engine.stopMusic()
    }
}

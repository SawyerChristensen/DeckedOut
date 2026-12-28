//
//  AudioEngine.swift
//  DeckedOut
//
//  Created by Sawyer Christensen on 9/22/26.
//

import Foundation
import AVFoundation

/// One `AVAudioEngine` graph that plays background music and any number of overlapping sound
/// effects at once — the standard shape for game audio on iOS:
///
///     effect voices (AVAudioPlayerNode × voiceCount) → effectsMixer ─┐
///                                                                    ├→ mainMixer → speaker
///     the current song (AVAudioPlayerNode, streamed) → musicMixer ───┘
///
/// Effects are decoded into memory once, up front, and a sound is played by handing its buffer to
/// a free voice. The voices are kept running, so that costs microseconds and never touches the
/// audio session. (`AVAudioPlayer`, which this replaced, re-activated the session on every replay,
/// on whatever thread asked — iOS 27 flags that on main as a hang risk.) Songs are streamed from
/// disk rather than decoded.
///
/// Every method is fire-and-forget and safe to call from any thread: it's queued on `queue`, which
/// owns the engine and every node. The queue only orders the commands; the sounds themselves are
/// mixed together on the system's real-time audio thread.
///
/// @unchecked: every stored property is only touched on `queue` (`observers` aside, which is set
/// once in `init`).
nonisolated final class AudioEngine: @unchecked Sendable {
    /// A sound file in the main bundle.
    struct Sound: Hashable, Sendable {
        let name: String
        let ext: String
        /// Seconds of silence at the head of the file, which an effect is played without.
        let leadIn: Double

        init(_ name: String, _ ext: String, leadIn: Double = 0) {
            self.name = name
            self.ext = ext
            self.leadIn = leadIn
        }

        var url: URL? { Bundle.main.url(forResource: name, withExtension: ext) }
    }

    /// How many effects can sound at once. Past that, the one closest to finishing is cut short.
    private static let voiceCount = 10
    /// How long the engine may sit silent before it pauses itself, rather than keep rendering
    /// silence at the cost of battery. Starting back up takes ~5 ms.
    private static let idleTimeout: TimeInterval = 10
    private static let fadeDuration: TimeInterval = 1
    /// Every effect is converted to this as it loads, so any voice can play any effect. The files
    /// themselves are a mix of 44.1 and 48 kHz.
    private static let effectFormat = AVAudioFormat(standardFormatWithSampleRate: 48_000, channels: 2)!

    private let queue = DispatchQueue(label: "AudioEngine", qos: .userInteractive)
    private var observers: [NSObjectProtocol] = []

    private var engine = AVAudioEngine()
    private var effectsMixer = AVAudioMixerNode()
    private var musicMixer = AVAudioMixerNode()
    private var voices: [Voice] = []
    private var effects: [Sound: AVAudioPCMBuffer] = [:]
    /// False until the nodes have been started on a running engine, and again whenever the system
    /// stops the engine — an interruption, a route change, a media services reset. A stopped engine
    /// leaves every player node silent until it's stopped and played again, even after the engine
    /// restarts, however its `isPlaying` reads.
    private var nodesAreLive = false
    /// We paused the engine ourselves (see `pauseIfIdle`); everything in it is where we left it.
    private var isIdlePaused = false
    private var idlePause: DispatchWorkItem?

    /// The songs to shuffle through; empty when no music is wanted.
    private var playlist: [Sound] = []
    private var musicVolume: Float = 1
    private var song: Song?
    private var lastSong: Sound?
    private var songToken = 0
    /// The player has put their own audio on (`secondaryAudioShouldBeSilencedHint`), so the music
    /// sits it out, paused, until they stop.
    private var isMusicSilenced = false
    private var fade: DispatchSourceTimer?

    private struct Voice {
        let node = AVAudioPlayerNode()
        /// Uptime (ns) at which the effect it was last handed runs out.
        var busyUntil: UInt64 = 0
    }

    private struct Song {
        let sound: Sound
        let file: AVAudioFile
        let node: AVAudioPlayerNode
        let token: Int
        /// Where in the file playback last started, and when — `nil` while paused. Kept by hand
        /// because a stopped engine can't report a position, and a stop is exactly when it's needed.
        var startFrame: AVAudioFramePosition
        var playingSince: UInt64?

        mutating func pause(at now: UInt64) {
            guard let since = playingSince else { return }
            startFrame += AVAudioFramePosition(Double(now - since) / 1e9 * file.processingFormat.sampleRate)
            playingSince = nil
        }
    }

    private static var now: UInt64 { DispatchTime.now().uptimeNanoseconds }

    // MARK: - Setup

    /// Puts the audio session in the ambient category — mixing with whatever the player is
    /// listening to — right away, on the calling thread. Call it before anything can be put on
    /// screen. A view with audio of its own (SceneKit's carry an engine) that starts while the
    /// session still has the default category (solo ambient) makes iOS stop the player's Spotify or
    /// Music; their audio then reads as gone, and our music starts in its place. `init` sets the
    /// category too, but only after decoding every effect, which is too late for that. Setting a
    /// category doesn't activate the session, so this is quick enough for the main thread.
    static func claimAmbientSession() {
        do {
            try AVAudioSession.sharedInstance().setCategory(.ambient, mode: .default)
        } catch {
            print("AudioEngine: Error setting the ambient category: \(error)")
        }
    }

    /// Decodes `effects` and brings the engine up, all off the caller's thread. Effects missing
    /// from the bundle are skipped.
    init(effects sounds: [Sound]) {
        queue.async { [self] in
            effects = Self.decode(sounds)
            buildGraph()
            _ = ensureRunning()
        }
        observeSession()
    }

    private func buildGraph() {
        engine.attach(effectsMixer)
        engine.attach(musicMixer)
        // mainMixer → output is left to the engine, which re-matches it to the hardware on every start.
        do {
            try engine.link(effectsMixer, to: engine.mainMixerNode, format: Self.effectFormat)
            try engine.link(musicMixer, to: engine.mainMixerNode, format: Self.effectFormat)
            voices = try (0..<Self.voiceCount).map { _ in
                let voice = Voice()
                engine.attach(voice.node)
                try engine.link(voice.node, to: effectsMixer, format: Self.effectFormat)
                return voice
            }
        } catch {
            print("AudioEngine: Error building the graph: \(error)")
        }
        nodesAreLive = false
        isIdlePaused = false
    }

    /// Makes sure the engine is running with live nodes; every sound goes through here first.
    /// Returns false if it can't start — during a phone call, say — and the sound is dropped.
    private func ensureRunning() -> Bool {
        if engine.isRunning && nodesAreLive { return true }
        // Down without our having paused it: the system stopped it, and the notification saying
        // so hasn't reached `queue` yet — or never will: since iOS 16, a session deactivated while
        // the app was suspended stops the engine without an interruption.
        if !engine.isRunning && !isIdlePaused { nodesAreLive = false }
        do {
            if !nodesAreLive {
                // Ambient: mixes with whatever the player is listening to, and respects the silent
                // switch. Set every time, since a media services reset forgets it.
                let session = AVAudioSession.sharedInstance()
                try session.setCategory(.ambient, mode: .default)
                try session.setActive(true)
                engine.prepare()
            }
            try engine.start()
        } catch {
            print("AudioEngine: Error starting the engine: \(error)")
            return false
        }
        isIdlePaused = false
        if !nodesAreLive {
            // Started isn't heard: in a Messages extension launched in the background the hardware
            // never pulls the engine, and starting a voice there crashes (see `isBeingPulled`).
            // Stop, and start over with the next sound.
            guard engine.isBeingPulled() else {
                print("AudioEngine: \(NotPulled().localizedDescription); trying again with the next sound")
                engine.stop()
                return false
            }
            nodesAreLive = true
            reviveNodes()
        }
        scheduleIdlePause()
        return true
    }

    /// Restarts every node on a freshly started engine, and the song where it left off. Only once
    /// `ensureRunning` has seen the hardware pull the engine.
    private func reviveNodes() {
        do {
            for i in voices.indices {
                voices[i].node.stop()
                try start(voices[i].node, pulled: true)
                voices[i].busyUntil = 0
            }
        } catch {
            print("AudioEngine: Error starting the effect voices: \(error)")
        }
        musicMixer.outputVolume = isMusicSilenced ? 0 : musicVolume
        if let song {
            startSong(song.sound, from: song.startFrame, pulled: true)
        } else if !playlist.isEmpty && !isMusicSilenced {
            startSong(nextSong(), from: 0, pulled: true)
        }
    }

    /// Starts `node`, first making sure the hardware is pulling the engine — unless that was just
    /// seen (`pulled`) — since a player started on an engine it isn't raises (`isBeingPulled`). If
    /// the node can't start, every node is left for the next sound to revive (`ensureRunning`).
    private func start(_ node: AVAudioPlayerNode, pulled: Bool = false) throws {
        do {
            guard pulled || engine.isBeingPulled() else { throw NotPulled() }
            try node.startPlaying()
        } catch {
            nodesAreLive = false
            throw error
        }
    }

    private struct NotPulled: LocalizedError {
        var errorDescription: String? { "The audio hardware isn't pulling the engine" }
    }

    // MARK: - Effects

    /// Plays `sound` over whatever else is playing.
    func play(_ sound: Sound, volume: Float) {
        queue.async { [self] in
            guard let buffer = effects[sound], !voices.isEmpty, ensureRunning() else { return }
            let now = Self.now
            let i = voices.indices.first { voices[$0].busyUntil <= now }
                ?? voices.indices.min { voices[$0].busyUntil < voices[$1].busyUntil }!
            voices[i].node.volume = volume
            voices[i].node.scheduleBuffer(buffer, at: nil, options: .interrupts)
            voices[i].busyUntil = now + UInt64(Double(buffer.frameLength) / buffer.format.sampleRate * 1e9)
            scheduleIdlePause()
        }
    }

    /// Reads each effect into memory, in `effectFormat`.
    private static func decode(_ sounds: [Sound]) -> [Sound: AVAudioPCMBuffer] {
        var buffers: [Sound: AVAudioPCMBuffer] = [:]
        for sound in sounds {
            guard let url = sound.url else { continue }
            do {
                let file = try AVAudioFile(forReading: url)
                file.framePosition = min(AVAudioFramePosition(sound.leadIn * file.processingFormat.sampleRate), file.length)
                guard let source = AVAudioPCMBuffer(pcmFormat: file.processingFormat,
                                                    frameCapacity: AVAudioFrameCount(file.length)) else { continue }
                try file.read(into: source)
                buffers[sound] = try convert(source, to: effectFormat)
            } catch {
                print("AudioEngine: Error loading \(sound.name): \(error)")
            }
        }
        return buffers
    }

    private static func convert(_ buffer: AVAudioPCMBuffer, to format: AVAudioFormat) throws -> AVAudioPCMBuffer {
        if buffer.format == format { return buffer }
        let frames = Double(buffer.frameLength) * format.sampleRate / buffer.format.sampleRate
        guard let converter = AVAudioConverter(from: buffer.format, to: format),
              let output = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(frames) + 1024) // + slack for the resampler
        else { throw CocoaError(.featureUnsupported) }
        var handedOver = false
        var error: NSError?
        converter.convert(to: output, error: &error) { _, status in
            if handedOver {
                status.pointee = .endOfStream
                return nil
            }
            handedOver = true
            status.pointee = .haveData
            return buffer
        }
        if let error { throw error }
        return output
    }

    // MARK: - Music

    /// Shuffles through `songs` — never the same one twice running — until `stopMusic()`. Picks a
    /// paused song back up where it left off. Waits its turn if the player has audio of their own on.
    func playMusic(_ songs: [Sound], volume: Float) {
        queue.async { [self] in
            playlist = songs
            musicVolume = volume
            let silenced = AVAudioSession.sharedInstance().secondaryAudioShouldBeSilencedHint
            if silenced == isMusicSilenced { resumeMusic(fadingIn: false) } else { setMusicSilenced(silenced) }
        }
    }

    /// Stops the music, and drops the song so the next `playMusic` opens on a freshly picked one.
    func stopMusic() {
        queue.async { [self] in
            playlist = []
            fade?.cancel()
            fade = nil
            tearDownSong()
            scheduleIdlePause()
        }
    }

    private func resumeMusic(fadingIn: Bool) {
        guard !playlist.isEmpty, !isMusicSilenced, ensureRunning() else { return }
        let wasAudible = song?.playingSince != nil
        if fadingIn {
            if !wasAudible { musicMixer.outputVolume = 0 }
        } else {
            fade?.cancel()
            fade = nil
            musicMixer.outputVolume = musicVolume
        }
        if var song, song.playingSince == nil {
            do {
                try start(song.node)
                song.playingSince = Self.now
                self.song = song
            } catch {
                print("AudioEngine: Error resuming \(song.sound.name): \(error)")
            }
        } else if song == nil {
            startSong(nextSong(), from: 0)
        }
        if fadingIn { fadeMusic(to: musicVolume) }
    }

    private func nextSong() -> Sound? {
        let choices = playlist.count > 1 ? playlist.filter { $0 != lastSong } : playlist
        return choices.randomElement()
    }

    /// Streams `sound` from `frame` on a node of its own: a player node plays in the format it was
    /// connected with, and the songs don't share a sample rate. `pulled`: as for `start(_:pulled:)`.
    private func startSong(_ sound: Sound?, from frame: AVAudioFramePosition, pulled: Bool = false) {
        tearDownSong()
        guard let sound, let url = sound.url else { return }
        let node = AVAudioPlayerNode()
        do {
            let file = try AVAudioFile(forReading: url)
            guard file.length > 0 else { return }
            // It ran out while the engine was down — on to the next.
            if frame >= file.length { return startSong(nextSong(), from: 0, pulled: pulled) }

            engine.attach(node)
            try engine.link(node, to: musicMixer, format: file.processingFormat)
            songToken += 1
            let token = songToken
            node.scheduleSegment(file, startingFrame: frame, frameCount: AVAudioFrameCount(file.length - frame),
                                 at: nil, completionCallbackType: .dataPlayedBack) { [weak self] _ in
                self?.queue.async { self?.songDidFinish(token) }
            }
            var song = Song(sound: sound, file: file, node: node, token: token, startFrame: frame)
            self.song = song
            lastSong = sound
            guard !isMusicSilenced else { return }
            do {
                try start(node, pulled: pulled)
                song.playingSince = Self.now
                self.song = song
            } catch {
                // Kept, paused at `frame`: the next sound revives the nodes and picks it up there.
                print("AudioEngine: Error starting \(sound.name): \(error)")
            }
        } catch {
            print("AudioEngine: Error playing \(sound.name): \(error)")
            if node.engine === engine { engine.detach(node) }
        }
    }

    private func songDidFinish(_ token: Int) {
        // Stopping a node, or the engine going down, fires this too; only a song that played to the
        // end moves the playlist on.
        guard let song, song.token == token, song.playingSince != nil, engine.isRunning else { return }
        startSong(nextSong(), from: 0)
    }

    private func tearDownSong() {
        guard let song else { return }
        self.song = nil // First, so the completion that `stop()` fires finds nothing to act on
        // After a media services reset the node went with the old engine.
        guard song.node.engine === engine else { return }
        song.node.stop()
        engine.detach(song.node)
    }

    /// The player's own audio started or stopped: fade the music out and pause it, or back in.
    private func setMusicSilenced(_ silenced: Bool) {
        guard silenced != isMusicSilenced else { return }
        isMusicSilenced = silenced
        guard silenced else { return resumeMusic(fadingIn: true) }
        guard song?.playingSince != nil else { return }
        fadeMusic(to: 0) { [self] in
            guard var song, song.playingSince != nil else { return }
            song.node.pause()
            song.pause(at: Self.now)
            self.song = song
            scheduleIdlePause()
        }
    }

    private func fadeMusic(to target: Float, then completion: (() -> Void)? = nil) {
        fade?.cancel()
        let from = musicMixer.outputVolume
        let steps = 20
        var step = 0
        let timer = DispatchSource.makeTimerSource(queue: queue)
        timer.schedule(deadline: .now(), repeating: Self.fadeDuration / Double(steps))
        timer.setEventHandler { [weak self] in
            guard let self else { return }
            step += 1
            musicMixer.outputVolume = from + (target - from) * Float(step) / Float(steps)
            guard step == steps else { return }
            fade?.cancel()
            fade = nil
            completion?()
        }
        fade = timer
        timer.resume()
    }

    // MARK: - Idle

    /// Pauses the engine once nothing has played for `idleTimeout` — Apple's advice for an engine
    /// that isn't in use. Pushed back by every sound; the next one restarts it (see `ensureRunning`).
    private func scheduleIdlePause() {
        idlePause?.cancel()
        let work = DispatchWorkItem { [weak self] in self?.pauseIfIdle() }
        idlePause = work
        queue.asyncAfter(deadline: .now() + Self.idleTimeout, execute: work)
    }

    private func pauseIfIdle() {
        guard engine.isRunning, song?.playingSince == nil else { return } // The music calls again once it stops
        if voices.contains(where: { $0.busyUntil > Self.now }) { return scheduleIdlePause() }
        engine.pause()
        isIdlePaused = true
    }

    // MARK: - System events

    /// Session and engine notifications arrive on whatever thread posts them; each hops to `queue`.
    private func observeSession() {
        let center = NotificationCenter.default
        observers = [
            center.addObserver(forName: AVAudioSession.interruptionNotification, object: nil, queue: nil) { [weak self] note in
                guard let info = note.userInfo,
                      let rawType = info[AVAudioSessionInterruptionTypeKey] as? UInt,
                      let type = AVAudioSession.InterruptionType(rawValue: rawType) else { return }
                self?.queue.async { self?.handleInterruption(type) }
            },
            center.addObserver(forName: .AVAudioEngineConfigurationChange, object: nil, queue: nil) { [weak self] note in
                let stoppedEngine = note.object as AnyObject?
                self?.queue.async {
                    // The hardware's sample rate or channel count changed (headphones, AirPods, a
                    // car) and the engine stopped itself. Our connections don't depend on the
                    // hardware format (the output node converts), so a restart is all it takes.
                    guard let self, stoppedEngine === self.engine else { return }
                    self.engineWasStopped()
                    _ = self.ensureRunning()
                }
            },
            center.addObserver(forName: AVAudioSession.mediaServicesWereResetNotification, object: nil, queue: nil) { [weak self] _ in
                self?.queue.async { self?.rebuildAfterMediaServicesReset() }
            },
            center.addObserver(forName: AVAudioSession.silenceSecondaryAudioHintNotification, object: nil, queue: nil) { [weak self] note in
                guard let rawType = note.userInfo?[AVAudioSessionSilenceSecondaryAudioHintTypeKey] as? UInt,
                      let type = AVAudioSession.SilenceSecondaryAudioHintType(rawValue: rawType) else { return }
                self?.queue.async { self?.setMusicSilenced(type == .begin) }
            },
        ]
    }

    private func handleInterruption(_ type: AVAudioSession.InterruptionType) {
        switch type {
        case .began:
            engineWasStopped()
        case .ended:
            // Deliberately not gated on the `.shouldResume` option: this is ambient background
            // music at low volume for a game the user is still sitting in front of, and it
            // already sits out any audio of their own (see `setMusicSilenced`).
            _ = ensureRunning()
        @unknown default:
            break
        }
    }

    /// The system stopped the engine. Note where the song had got to, and mark every node dead.
    private func engineWasStopped() {
        nodesAreLive = false
        isIdlePaused = false
        fade?.cancel()
        fade = nil
        if var song {
            song.pause(at: Self.now)
            self.song = song
        }
    }

    /// The media server restarted: every node, and the engine itself, went with it. The decoded
    /// effects are plain memory and survive.
    private func rebuildAfterMediaServicesReset() {
        engineWasStopped()
        engine = AVAudioEngine()
        effectsMixer = AVAudioMixerNode()
        musicMixer = AVAudioMixerNode()
        buildGraph()
        _ = ensureRunning()
    }
}

// iOS 27 replaced `connect` and `play` (below) with versions that throw on failure instead of
// raising an Objective-C exception.
private extension AVAudioEngine {
    nonisolated func link(_ source: AVAudioNode, to destination: AVAudioNode, format: AVAudioFormat?) throws {
        if #available(iOS 27.0, *) {
            try connectNode(source, to: destination, format: format)
        } else {
            connect(source, to: destination, format: format)
        }
    }
}

private extension AVAudioPlayerNode {
    /// `play()`, throwing in place of the Objective-C exception where iOS 27 can. Only once
    /// `AVAudioEngine.isBeingPulled` has said yes: before iOS 27 nothing can catch what it raises,
    /// and on 27 it still blocks 5 s before it throws.
    nonisolated func startPlaying() throws {
        if #available(iOS 27.0, *) {
            try playAudio()
        } else {
            play()
        }
    }
}

private extension AVAudioEngine {
    /// Whether the audio hardware is pulling the engine right now: the main mixer's render time
    /// moves on within `timeout`. It does every IO cycle (about every 10 ms, never as much as
    /// 100 ms), on every node in the graph, playing or not.
    ///
    /// Check before starting a player node. `play()` waits up to 5 s for the next IO cycle and,
    /// if none comes, raises "player did not see an IO cycle.", an Objective-C exception that
    /// crashed PocketPoker's Messages extension, launched in the background, on this same engine.
    /// `isRunning` doesn't tell: an engine the hardware isn't pulling still reads as running, and
    /// its `lastRenderTime` stays set, only stale. Blocks the caller for up to `timeout`; a cycle
    /// or two when the hardware is running. (In step with PocketPoker's `b8fe558`.)
    nonisolated func isBeingPulled(within timeout: TimeInterval = 0.25) -> Bool {
        guard isRunning else { return false }
        let mixer = mainMixerNode
        let deadline = DispatchTime.now() + timeout
        var firstSeen: AVAudioFramePosition?
        repeat {
            if let time = mixer.lastRenderTime, time.isSampleTimeValid {
                if let firstSeen {
                    if time.sampleTime != firstSeen { return true }
                } else {
                    firstSeen = time.sampleTime
                }
            }
            usleep(1_000)
        } while DispatchTime.now() < deadline
        return false
    }
}

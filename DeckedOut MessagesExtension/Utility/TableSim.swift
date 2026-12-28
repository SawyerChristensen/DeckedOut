//
//  TableSim.swift
//  DeckedOut
//
//  A whole chat's worth of players on one simulator. Debug builds on the simulator only: none of this
//  is compiled into a release, or onto a device.
//
//  The simulator can't send an iMessage, so nothing past an invite could ever be played there. With a
//  config file in place (see docs/testing/README.md), TableSim stands in for the conversation: every
//  message the extension would send is written to a folder on the Mac instead, with its real URL
//  payload, and handed back as if it had arrived for the next person in the chat. The managers, the
//  payloads, the join lobby, the captions and the game views are all the real ones.
//
//  Two ways to run it:
//   - "hotseat": one simulator is every participant in turn. After each message it becomes whoever
//     the game is waiting on and opens that message as them, as tapping the bubble would.
//   - "multi": each simulator is one participant, and they pass messages through the shared folder,
//     so a message arrives while the game is open, as `didReceive` delivers it.
//

#if DEBUG && targetEnvironment(simulator)
import Foundation
import UIKit

// What each game gives it to play itself is `TableSimPlayable` (Utility/TableSimPlayable.swift).

@MainActor
final class TableSim {
    static let shared = TableSim()

    /// The zero UUID every manager uses for a seat nobody has taken.
    static let unclaimedSeat = UUID(uuidString: "00000000-0000-0000-0000-000000000000")!
    static let root = "/tmp/deckedout-tablesim"

    struct Config: Equatable {
        var table = "table"
        var players = 2          // people in the chat, including this one
        var me = 0               // multi: which participant this simulator is. hotseat: who creates the game
        var mode = "hotseat"     // "hotseat" or "multi"
        var autoplay = true
        var fast = false         // skip every animation
        var tick = 0.6           // seconds between autoplay actions
        var rotateDelay = 1.5    // hotseat: how long a sender's own screen stays up after sending
        var create: String? = nil // a GameType raw value: created when `nonce` changes
        var handSize = 7
        var nonce = 0            // change it to start over
        var inPlace = false      // hotseat: open the previous message first, then deliver the new one in place
        var peek: Int? = nil     // hotseat: hold on this participant's view until it's nil again
        var paused = false
        var stallSeconds = 30.0
        var maxPosts: Int? = nil // autoplay stops acting after this many messages
        var tourDwell = 4.0      // hotseat: seconds on each participant's screen once the game is over

        init(json: [String: Any]) {
            table = json["table"] as? String ?? table
            players = json["players"] as? Int ?? players
            me = json["me"] as? Int ?? me
            mode = json["mode"] as? String ?? mode
            autoplay = json["autoplay"] as? Bool ?? autoplay
            fast = json["fast"] as? Bool ?? fast
            tick = (json["tick"] as? NSNumber)?.doubleValue ?? tick
            rotateDelay = (json["rotateDelay"] as? NSNumber)?.doubleValue ?? rotateDelay
            create = json["create"] as? String
            handSize = json["handSize"] as? Int ?? handSize
            nonce = json["nonce"] as? Int ?? nonce
            inPlace = json["inPlace"] as? Bool ?? inPlace
            peek = json["peek"] as? Int
            paused = json["paused"] as? Bool ?? paused
            stallSeconds = (json["stallSeconds"] as? NSNumber)?.doubleValue ?? stallSeconds
            maxPosts = json["maxPosts"] as? Int
            tourDwell = (json["tourDwell"] as? NSNumber)?.doubleValue ?? tourDwell
        }
    }

    private struct Message {
        let seq: Int
        let sender: Int
        let kind: String
        let url: URL
    }

    private(set) var config: Config?
    private weak var host: MessagesViewController?
    private var timer: Timer?
    private let udid = ProcessInfo.processInfo.environment["SIMULATOR_UDID"] ?? "simulator"

    private var identity = 0          // the participant this simulator is right now
    private var startedNonce: Int?
    private var tableStart = Date()
    private var delivered = 0         // multi: the last message handed to this simulator
    private var loadedSession: String?
    private var posts = 0
    private var actions = 0
    private var lastSeq = 0
    private var pendingRotation: Int?
    private var rotateAt = Date()
    private var lastAutoplay = Date.distantPast
    private var lastJoinAttempt = Date.distantPast
    private var lastProgress = Date()
    private var isStalled = false
    private var isDone = false
    private var peeking: Int?
    private var tour: [Int] = []
    private var tourAt = Date()
    private var stashes: [Int: [String: Any]] = [:] // each participant's own per-session defaults (hotseat)
    private var lastLogLine = ""

    var isActive: Bool { config != nil }

    static func uuid(_ participant: Int) -> UUID {
        UUID(uuidString: String(format: "5EA7%04X-0000-4000-8000-000000000000", participant + 1))!
    }

    private func participant(of id: UUID) -> Int? {
        guard let config else { return nil }
        return (0..<max(config.players, 1)).first { Self.uuid($0) == id }
    }

    /// The chat as `normalizedSeats(for:)` should see it: this participant first, then everyone else.
    var seatsOverride: [UUID]? {
        guard let config else { return nil }
        let me = Self.uuid(identity)
        if config.players <= 1 { return [me, me] }
        return [me] + (0..<config.players).filter { $0 != identity }.map(Self.uuid)
    }

    // MARK: - Set-up

    func attach(_ host: MessagesViewController) {
        self.host = host
        reloadConfig()
        guard timer == nil else { return }
        timer = Timer.scheduledTimer(withTimeInterval: 0.25, repeats: true) { _ in
            MainActor.assumeIsolated { TableSim.shared.tick() }
        }
    }

    private var configPath: String { "\(Self.root)/\(udid).json" }
    private var logPath: String { "\(Self.root)/\(udid).log" }
    private var statusPath: String { "\(Self.root)/\(udid).status.json" }
    private var tableDir: String {
        guard let config else { return "\(Self.root)/none" }
        return "\(Self.root)/tables/\(config.table)-\(config.nonce)"
    }

    private func reloadConfig() {
        guard let data = FileManager.default.contents(atPath: configPath),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            config = nil
            return
        }
        let new = Config(json: json)
        guard new != config else { return }
        config = new
        if startedNonce != new.nonce { start(new) }
    }

    private func start(_ config: Config) {
        startedNonce = config.nonce
        identity = config.me
        tableStart = Date()
        delivered = 0
        loadedSession = nil
        posts = 0
        actions = 0
        lastSeq = 0
        pendingRotation = nil
        lastProgress = Date()
        isStalled = false
        isDone = false
        peeking = nil
        tour = []
        stashes = [:]
        try? FileManager.default.createDirectory(atPath: Self.root, withIntermediateDirectories: true)
        try? "".write(toFile: logPath, atomically: true, encoding: .utf8)
        let creates = config.create != nil
        if creates { try? FileManager.default.removeItem(atPath: tableDir) }
        try? FileManager.default.createDirectory(atPath: tableDir, withIntermediateDirectories: true)
        log("START table=\(config.table)-\(config.nonce) mode=\(config.mode) players=\(config.players) me=P\(config.me) create=\(config.create ?? "-") fast=\(config.fast) inPlace=\(config.inPlace)")
        if let create = config.create {
            // By name ("yaniv"), or by the value its messages carry.
            guard let type = GameType.allCases.first(where: { "\($0)" == create }) ?? GameType(rawValue: create), type != .unknown else {
                log("ERROR unknown game type \"\(create)\"")
                return
            }
            host?.simCreate(type, handSize: config.handSize)
        }
    }

    // MARK: - Messages

    /// In place of `conversation.insert` / `conversation.send`.
    func post(kind: String, url: URL?, caption: String?, summary: String?) {
        guard let config, let url else {
            log("ERROR \(kind) message had no URL")
            return
        }
        var seq = lastSeq + 1
        let body: [String: Any] = ["sender": identity, "kind": kind, "url": url.absoluteString,
                                   "caption": caption ?? "", "summary": summary ?? ""]
        guard let data = try? JSONSerialization.data(withJSONObject: body, options: [.sortedKeys]) else { return }
        // Two simulators can send at once (multi): the first to create a number's file has it.
        while !FileManager.default.createFile(atPath: path(seq) + ".tmp", contents: data, attributes: nil)
                || FileManager.default.fileExists(atPath: path(seq)) {
            seq += 1
            if seq > lastSeq + 500 { return }
        }
        try? FileManager.default.moveItem(atPath: path(seq) + ".tmp", toPath: path(seq))
        lastSeq = seq
        delivered = max(delivered, seq) //your own message isn't delivered back to you
        posts += 1
        lastProgress = Date()
        isStalled = false
        loadedSession = session(in: url) ?? loadedSession
        log("POST #\(seq) \(kind) by P\(identity) caption=\"\(caption ?? "")\" summary=\"\(summary ?? "")\" url=\(url.absoluteString.count) chars | \(summaryLine())")
        if config.mode == "hotseat" {
            pendingRotation = seq
            rotateAt = Date().addingTimeInterval(config.fast ? 0.3 : config.rotateDelay)
        }
    }

    private func path(_ seq: Int) -> String { String(format: "%@/%06d.json", tableDir, seq) }

    private func message(_ seq: Int) -> Message? {
        guard let data = FileManager.default.contents(atPath: path(seq)),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let sender = json["sender"] as? Int,
              let urlString = json["url"] as? String, let url = URL(string: urlString) else { return nil }
        return Message(seq: seq, sender: sender, kind: json["kind"] as? String ?? "", url: url)
    }

    /// The game session a payload belongs to, as the string its per-session defaults are keyed by.
    private func session(in url: URL) -> String? {
        guard let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems,
              let state = items.first(where: { $0.name == "gameState" })?.value,
              let data = Data(base64Encoded: state),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return nil }
        return json["sessionID"] as? String
    }

    private func deliver(_ message: Message, explicit: Bool) {
        let session = session(in: message.url)
        let opensFresh = explicit || session != loadedSession || host?.simEngine == nil
        loadedSession = session
        // Texting yourself, every message also arrives as a received copy, and that is the bubble a tester taps:
        // it is never "from me", which is how one person plays both sides of a head-to-head game.
        host?.simDeliver(url: message.url, isFromMe: (config?.players ?? 2) <= 1 ? false : message.sender == identity,
                         localParticipantID: Self.uuid(identity), isExplicitChange: opensFresh)
    }

    // MARK: - The clock

    private func tick() {
        reloadConfig()
        guard let config, host != nil else { return }
        defer { writeStatus() }

        if config.mode == "multi" {
            deliverNew()
        } else {
            if !tour.isEmpty {
                if Date() >= tourAt { tourStep() }
                return
            }
            if let peek = config.peek, peek != peeking, lastSeq > 0, pendingRotation == nil {
                peeking = peek
                log("PEEK P\(peek)")
                become(peek, opening: lastSeq)
            } else if config.peek == nil, peeking != nil {
                peeking = nil
                log("PEEK over")
                rotate(after: lastSeq)
            }
            if peeking != nil { return }
            if let seq = pendingRotation, Date() >= rotateAt {
                pendingRotation = nil
                rotate(after: seq)
            }
        }

        guard config.autoplay, !config.paused, pendingRotation == nil, !isDone else { return }
        if let max = config.maxPosts, posts >= max { return }
        guard Date().timeIntervalSince(lastAutoplay) >= config.tick else { return }
        lastAutoplay = Date()
        autoplay(config)
    }

    private func autoplay(_ config: Config) {
        guard let engine = host?.simEngine else { return }
        if let group = engine as? any GroupChatCapable, group.isJoiningPhase,
           Date().timeIntervalSince(lastJoinAttempt) >= 2 {
            lastJoinAttempt = Date()
            group.joinGame(shouldBroadcast: true) //what the Join button does; does nothing for someone already seated
        }
        guard let playable = engine as? TableSimPlayable else { return }
        if config.fast { playable.simSkipAnimations() }
        if let action = playable.simAutoplay() {
            actions += 1
            lastProgress = Date()
            isStalled = false
            log("ACT P\(identity): \(action)")
        } else if playable.simIsGameOver, config.mode == "multi", !isDone {
            isDone = true
            log("GAME OVER (P\(identity)) wins counted here: \(winsCounted()) | \(playable.simSummary)")
        } else if !isStalled, Date().timeIntervalSince(lastProgress) > config.stallSeconds {
            isStalled = true
            log("STALL nothing sent or done for \(Int(config.stallSeconds))s as P\(identity); waiting on \(names(playable.simActors)) | \(playable.simSummary)")
        }
    }

    // MARK: - Multi

    private func deliverNew() {
        while let next = message(delivered + 1) {
            delivered = next.seq
            lastSeq = max(lastSeq, next.seq)
            guard next.sender != identity else { continue }
            lastProgress = Date()
            deliver(next, explicit: false)
            log("RECV #\(next.seq) \(next.kind) from P\(next.sender) | \(summaryLine())")
        }
    }

    // MARK: - Hotseat

    /// After a message: become whoever the game is waiting on now, and open that message as them.
    private func rotate(after seq: Int) {
        guard let config else { return }
        guard let engine = host?.simEngine else {
            // Nothing is loaded on the creator's own device after an invite: the next person opens it.
            become(config.players > 1 ? (identity + 1) % config.players : identity, opening: seq)
            return
        }
        guard let playable = engine as? TableSimPlayable else {
            log("NOTE this game has no TableSimPlayable; passing to the next participant")
            become((identity + 1) % max(config.players, 1), opening: seq)
            return
        }
        if playable.simIsGameOver {
            log("GAME OVER after #\(seq) | \(playable.simSummary)")
            tour = Array(0..<config.players)
            tourAt = Date().addingTimeInterval(config.fast ? 1 : config.tourDwell)
            return
        }
        if playable.simIsHeadToHead {
            // A two-person chat has no lobby and no identifiers in its seats: the two people simply take turns,
            // so the game is waiting on whoever did not send this message.
            let sender = message(seq)?.sender ?? identity
            become(config.players > 1 ? (sender == 0 ? 1 : 0) : identity, opening: seq)
            return
        }
        let actors = playable.simActors
        let seats = playable.simSeats
        if actors.contains(Self.unclaimedSeat) {
            guard let next = (0..<config.players).first(where: { !seats.contains(Self.uuid($0)) }) else {
                isStalled = true
                let open = seats.filter { $0 == Self.unclaimedSeat }.count
                log("DEAD LOBBY \(open) seat(s) still open and all \(config.players) people in the chat are already seated | \(playable.simSummary)")
                return
            }
            become(next, opening: seq)
            return
        }
        let waitingOn = actors.compactMap { participant(of: $0) }
        guard let next = waitingOn.first(where: { $0 != identity }) ?? waitingOn.first else {
            isStalled = true
            log("STUCK after #\(seq): the game is waiting on \(actors.map(\.uuidString)), who isn't in the chat | \(playable.simSummary)")
            return
        }
        become(next, opening: seq)
    }

    private func become(_ participant: Int, opening seq: Int) {
        guard let config, let message = message(seq) else { return }
        swapDefaults(to: participant, session: session(in: message.url))
        identity = participant
        if config.inPlace, seq > 1, let previous = self.message(seq - 1),
           session(in: previous.url) == session(in: message.url), previous.kind == "move", message.kind == "move" {
            deliver(previous, explicit: true)  // the game was already open on the move before...
            deliver(message, explicit: false)  // ...when this one arrived
        } else {
            deliver(message, explicit: true)
        }
        lastProgress = Date()
        log("OPEN #\(seq) as P\(participant) | \(summaryLine())")
    }

    private func tourStep() {
        guard let config else { return }
        let participant = tour.removeFirst()
        become(participant, opening: lastSeq)
        tourAt = Date().addingTimeInterval(config.fast ? 1.5 : config.tourDwell)
        let after = participant
        DispatchQueue.main.asyncAfter(deadline: .now() + (config.fast ? 1.0 : config.tourDwell - 0.5)) { [weak self] in
            guard let self, self.identity == after else { return }
            self.log("FINAL P\(after) wins counted: \(self.winsCounted()) | \(self.summaryLine())")
            if self.tour.isEmpty {
                self.isDone = true
                self.log("DONE posts=\(self.posts) actions=\(self.actions)")
            }
        }
    }

    /// Each participant is a different device, with its own record of what it joined, sent and won.
    /// Those are all kept in the extension's defaults under the game's session, so they're swapped
    /// with the identity.
    private func swapDefaults(to participant: Int, session: String?) {
        guard participant != identity, let session else { return }
        let defaults = UserDefaults.standard
        let mine = defaults.dictionaryRepresentation().filter { $0.key.contains(session) }
        stashes[identity] = mine
        mine.keys.forEach { defaults.removeObject(forKey: $0) }
        stashes[participant]?.forEach { defaults.set($0.value, forKey: $0.key) }
    }

    private func winsCounted() -> [String] {
        guard let loadedSession else { return [] }
        return UserDefaults.standard.dictionaryRepresentation().keys
            .filter { $0.contains(loadedSession) && $0.contains("wins_counted") }.sorted()
    }

    // MARK: - Reporting

    private func names(_ ids: [UUID]) -> String {
        "[" + ids.map { $0 == Self.unclaimedSeat ? "open seat" : participant(of: $0).map { "P\($0)" } ?? $0.uuidString }.joined(separator: ", ") + "]"
    }

    private func summaryLine() -> String {
        guard let engine = host?.simEngine else { return "nothing loaded" }
        guard let playable = engine as? TableSimPlayable else { return "gameOver=\(engine.isGameOver)" }
        return "waiting on \(names(playable.simActors)) | \(playable.simSummary)"
    }

    func log(_ line: String) {
        let stamped = String(format: "%7.1f  %@\n", Date().timeIntervalSince(tableStart), line)
        lastLogLine = line
        print("TableSim", stamped, terminator: "")
        guard let data = stamped.data(using: .utf8) else { return }
        if let handle = FileHandle(forWritingAtPath: logPath) {
            handle.seekToEndOfFile()
            handle.write(data)
            handle.closeFile()
        } else {
            FileManager.default.createFile(atPath: logPath, contents: data, attributes: nil)
        }
    }

    private var lastStatus = ""
    private func writeStatus() {
        guard let config else { return }
        let engine = host?.simEngine
        let playable = engine as? TableSimPlayable
        let status: [String: Any] = [
            "table": "\(config.table)-\(config.nonce)", "identity": identity, "posts": posts, "actions": actions,
            "lastSeq": lastSeq, "stalled": isStalled, "done": isDone, "peeking": peeking ?? -1,
            "gameOver": playable?.simIsGameOver ?? (engine?.isGameOver ?? false),
            "waitingOn": playable.map { names($0.simActors) } ?? "",
            "summary": playable?.simSummary ?? "", "lastLog": lastLogLine,
        ]
        guard let data = try? JSONSerialization.data(withJSONObject: status, options: [.sortedKeys, .prettyPrinted]),
              let text = String(data: data, encoding: .utf8), text != lastStatus else { return }
        lastStatus = text
        try? text.write(toFile: statusPath, atomically: true, encoding: .utf8)
    }
}
#endif

import Foundation

// usage: harness [--games N] [--players 2,3,4] [--seed S] [--plain] [--no-tampering] [--verbose] [--stop]
// `harnessEngine` and `harnessGameType` come from the Registry.swift that run.sh writes for one game.

var options = Options()
var arguments = Array(CommandLine.arguments.dropFirst())
while !arguments.isEmpty {
    let flag = arguments.removeFirst()
    switch flag {
    case "--games": options.games = Int(arguments.removeFirst()) ?? options.games
    case "--players": options.chatSizes = arguments.removeFirst().split(separator: ",").compactMap { Int($0) }
    case "--seed": options.seed = UInt64(arguments.removeFirst()) ?? options.seed
    case "--plain": options.chaos = false
    case "--no-tampering": options.tampering = false
    case "--verbose": options.verbose = true
    case "--stop": options.stopOnFailure = true
    default: print("unknown option \(flag)"); exit(2)
    }
}

CrashNote.install()
setvbuf(stdout, nil, _IOLBF, 0) // so what was printed before a crash is not lost with the buffer

// The managers keep per-session records in the standard defaults; start and end with none.
let defaultsDomain = Bundle.main.bundleIdentifier ?? ProcessInfo.processInfo.processName
UserDefaults.standard.removePersistentDomain(forName: defaultsDomain)

print("table harness: \(harnessGameType), \(options.games) game(s) per chat size, chat sizes \(options.chatSizes), seed \(options.seed), \(options.chaos ? "with" : "without") the extra checks")
var anyFailure = false
var stop = false
for players in options.chatSizes where !stop {
    var tally: [Outcome: Int] = [:]
    var kinds: [String: Int] = [:]      // what went wrong, by its first words, and how often
    var firstOfKind: [String: String] = [:]
    var deadLobby: String?
    var messages = 0, actions = 0, maxURL = 0, maxMessages = 0, seats = 0, lostSends = 0, lostDevices = 0, catchUps = 0, closedAfterArrivals = 0, outOfReach = 0
    var headToHead = false
    for game in 0..<options.games {
        let seed = options.seed &* 1_000_003 &+ UInt64(players) &* 7919 &+ UInt64(game)
        SimRandom.seed(seed)
        // Texting yourself is a tester's convenience, not a second device: one person taps the received copy of
        // each message to play both sides. The extra checks model separate devices, so a chat of one runs without them.
        var chatOptions = options
        if players <= 1 { chatOptions.chaos = false }
        let run = TableRun(engine: harnessEngine, gameType: harnessGameType, players: players, options: chatOptions)
        if options.verbose { print("  game \(game) (\(players) in the chat, sim seed \(seed))") }
        CrashNote.set("in game \(game) of the chat of \(players) (--seed \(options.seed), sim seed \(seed))")
        let report = await run.play()
        tally[report.outcome, default: 0] += 1
        messages += report.messages
        actions += report.actions
        maxURL = max(maxURL, report.maxURLLength)
        maxMessages = max(maxMessages, report.messages)
        seats = max(seats, report.seats)
        lostSends += report.lostSends
        lostDevices += report.lostDevices
        catchUps += report.catchUps
        closedAfterArrivals += report.closedAfterArrivals
        outOfReach += report.ownMovesOutOfReach
        headToHead = headToHead || report.headToHead
        if report.outcome == .failed {
            anyFailure = true
            let first = report.failures.first ?? "failed"
            let kind = String(first.prefix { $0 != ":" && $0 != "\n" }.prefix(60))
            kinds[kind, default: 0] += 1
            if firstOfKind[kind] == nil {
                firstOfKind[kind] = "game \(game) (--seed \(options.seed), sim seed \(seed)): " + report.failures.joined(separator: "\n      ")
            }
            if options.stopOnFailure { stop = true; break }
        } else if report.outcome == .deadLobby {
            deadLobby = report.failures.first
        }
        if report.outcome == .notCreatable || report.outcome == .deadLobby { break } // every game of this size ends the same way
    }
    let played = tally.values.reduce(0, +)
    let line = Outcome.allCases.compactMap { outcome in tally[outcome].map { "\($0) \(outcome.rawValue)" } }.joined(separator: ", ")
    let completed = tally[.completed] ?? 0
    print(String(format: "  chat of %d: %@%@", players, line,
                 completed > 0 ? String(format: " | %@, avg %d messages a game (max %d), avg %d taps, longest URL ≈ %d chars | survived %d lost sends, %d lost devices; %d multi-turn catch-ups, %d closes after a move arrived, %d own moves out of a payload's reach",
                                        headToHead ? "head to head (no lobby)" : "\(seats) seats", messages / max(played, 1), maxMessages, actions / max(played, 1), maxURL, lostSends, lostDevices, catchUps, closedAfterArrivals, outOfReach) : ""))
    if let deadLobby { print("    dead lobby: " + deadLobby) }
    for (kind, count) in kinds.sorted(by: { $0.value > $1.value }) {
        print("    \(count)x \(kind)")
        if let detail = firstOfKind[kind] { print("      first: " + detail) }
    }
}
UserDefaults.standard.removePersistentDomain(forName: defaultsDomain)
print(anyFailure ? "FAILED" : "ok")
exit(anyFailure ? 1 : 0)

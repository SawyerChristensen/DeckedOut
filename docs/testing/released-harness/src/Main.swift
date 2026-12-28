import Foundation

@main
struct Main {
    @MainActor
    static func main() async {
        setvbuf(stdout, nil, _IOLBF, 0)
        var arguments = Array(CommandLine.arguments.dropFirst())
        func option(_ name: String) -> String? {
            guard let index = arguments.firstIndex(of: name), index + 1 < arguments.count else { return nil }
            defer { arguments.removeSubrange(index...index + 1) }
            return arguments[index + 1]
        }
        let versions = option("--with") ?? "new"
        let games = Int(option("--games") ?? "") ?? 300
        let seed = UInt64(option("--seed") ?? "") ?? 1
        let sizes = (option("--players") ?? "2,3,4,5,6").split(separator: ",").compactMap { Int($0) }
        let only = option("--only")
        let isVerbose = arguments.contains("--verbose"), overlaps = !arguments.contains("--no-overlaps")
        arguments.removeAll { $0.hasPrefix("--") }

        guard let what = arguments.first else { print("which: checks, gin, crazy8s or golf"); exit(2) }
        if what == "checks" { exit(await Checks.run(only: only) ? 0 : 1) }
        guard let game = Game(rawValue: what) else { print("unknown game \(what)"); exit(2) }

        var failed = false
        for players in sizes {
            var problems: [String: (count: Int, seed: UInt64)] = [:]
            for number in 0..<UInt64(games) {
                let seed = seed &* 1_000_003 &+ UInt64(players) &* 7919 &+ number
                let world = World(game: game, players: players, seed: seed) { _, dice in versions == "mixed" ? dice.chance(50) : versions == "new" }
                for device in world.devices { device.reducesMotion = world.dice.chance(25) }
                world.variant = ["crazy8s", "mauMau", "irishSwitch", "pesten"][world.dice.below(4)]
                world.overlaps = overlaps
                world.handSize = players <= 5 && world.dice.chance(30) ? 10 : 7
                if let problem = await world.play() {
                    problems[problem, default: (0, seed)].count += 1
                    if isVerbose { print("  seed \(seed) \(world.variant) hands of \(world.handSize), message \(world.messages.count): \(problem)") }
                }
                await Clock.run()
            }
            let unfinished = problems.removeValue(forKey: World.unfinished)?.count ?? 0
            let bad = problems.values.reduce(0) { $0 + $1.count }
            failed = failed || bad > 0
            print("\(what) \(versions) \(players) players: \(games - bad) of \(games) games right" + (unfinished > 0 ? " (\(unfinished) of them stopped after 600 turns)" : ""))
            for (problem, found) in problems.sorted(by: { $0.value.count > $1.value.count }) { print(String(format: "  %5d  %@", found.count, problem)) }
        }
        exit(failed ? 1 : 0)
    }
}

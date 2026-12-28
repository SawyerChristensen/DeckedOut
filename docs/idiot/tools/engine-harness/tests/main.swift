import Foundation

// Engine suite for Idiot and Vändtia (docs/idiot/SPEC.md §2, §3, §10): named scenarios, invariant fuzzing, the swap
// turn's arithmetic, the payload's own check against broken tables, and payload size/round trips.
// usage: run.sh [--games N]   (N = fuzz games per player count and per style)
let arguments = CommandLine.arguments
let gamesPerCount = arguments.firstIndex(of: "--games").flatMap { $0 + 1 < arguments.count ? Int(arguments[$0 + 1]) : nil } ?? 500
let started = Date()

runScenarios()
runVandtiaScenarios()
runSwapChecks()
runFuzz(gamesPerCount: gamesPerCount)
runWellFormed(games: gamesPerCount)
runPayloadChecks(games: gamesPerCount)

print(String(format: "%d checks, %d failures, %.1fs", checks, failures, Date().timeIntervalSince(started)))
print(failures == 0 ? "engine suite PASSED" : "engine suite FAILED")
exit(failures == 0 ? 0 : 1)

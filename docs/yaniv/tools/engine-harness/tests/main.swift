import Foundation

// Engine suite for Y2/Y3 (docs/yaniv/SPEC.md §2, §3): named scenarios, the payload's own check against broken
// tables, invariant fuzzing and payload size/round trips.
// usage: run.sh [--games N]   (N = fuzz games per player count and per style)
let arguments = CommandLine.arguments
let gamesPerCount = arguments.firstIndex(of: "--games").flatMap { $0 + 1 < arguments.count ? Int(arguments[$0 + 1]) : nil } ?? 500
let started = Date()

runScenarios()
runWellFormed(games: gamesPerCount)
runFuzz(gamesPerCount: gamesPerCount)
runPayloadChecks()

print(String(format: "%d checks, %d failures, %.1fs", checks, failures, Date().timeIntervalSince(started)))
print(failures == 0 ? "engine suite PASSED" : "engine suite FAILED")
exit(failures == 0 ? 0 : 1)

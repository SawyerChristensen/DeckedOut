import Foundation

// Engine suite for W2/W3 (docs/whot/SPEC.md §2, §3): named scenarios, the payload's own check, invariant fuzzing
// and payload size/round trips.
// usage: run.sh [--games N]   (N = fuzz games per player count 2-5 and style)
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

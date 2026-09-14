import Foundation

// Full engine suite (docs/cribbage/README.md T1): named scenarios, payload checks, and invariant fuzzing.
// usage: run.sh [--games N]
let arguments = CommandLine.arguments
let gamesPerCount = arguments.firstIndex(of: "--games").flatMap { $0 + 1 < arguments.count ? Int(arguments[$0 + 1]) : nil } ?? 2000
let started = Date()

runScenarios()
runPayloadChecks()
runFuzz(gamesPerCount: gamesPerCount)

print(String(format: "%d checks, %d failures, %.1fs", checks, failures, Date().timeIntervalSince(started)))
print(failures == 0 ? "engine suite PASSED" : "engine suite FAILED")
exit(failures == 0 ? 0 : 1)

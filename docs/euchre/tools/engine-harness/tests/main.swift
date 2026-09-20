import Foundation

// Engine suite for E2 (docs/euchre/SPEC.md §2.4): named scenarios and invariant fuzzing.
// usage: run.sh [--games N]
let arguments = CommandLine.arguments
let gamesPerCount = arguments.firstIndex(of: "--games").flatMap { $0 + 1 < arguments.count ? Int(arguments[$0 + 1]) : nil } ?? 2000
let started = Date()

runScenarios()
runFuzz(gamesPerCount: gamesPerCount)

print(String(format: "%d checks, %d failures, %.1fs", checks, failures, Date().timeIntervalSince(started)))
print(failures == 0 ? "engine suite PASSED" : "engine suite FAILED")
exit(failures == 0 ? 0 : 1)

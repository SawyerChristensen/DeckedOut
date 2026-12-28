import Foundation

// Engine suite for E2 (docs/euchre/SPEC.md §2.4): named scenarios, invariant fuzzing, and the payload's shape check.
// usage: run.sh [--games N]
let arguments = CommandLine.arguments
let gamesPerCount = arguments.firstIndex(of: "--games").flatMap { $0 + 1 < arguments.count ? Int(arguments[$0 + 1]) : nil } ?? 2000
let started = Date()

runScenarios()
var payloadTables: [EuchreTable] = []
runFuzz(gamesPerCount: gamesPerCount, samples: &payloadTables)
runFuzz(gamesPerCount: max(gamesPerCount / 10, 20), targetScore: 5, samples: &payloadTables) // the target travels with the table
runPayloadChecks(samples: payloadTables)

print(String(format: "%d checks, %d failures, %.1fs", checks, failures, Date().timeIntervalSince(started)))
print(failures == 0 ? "engine suite PASSED" : "engine suite FAILED")
exit(failures == 0 ? 0 : 1)

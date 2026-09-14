import Foundation
// Reads a JSON array of catalog keys on stdin and prints them sorted the way Xcode orders .xcstrings keys.
let input = FileHandle.standardInput.readDataToEndOfFile()
let keys = try! JSONDecoder().decode([String].self, from: input)
let sorted = keys.sorted { $0.localizedStandardCompare($1) == .orderedAscending }
let out = try! JSONEncoder().encode(sorted)
FileHandle.standardOutput.write(out)

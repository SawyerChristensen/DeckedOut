//
//  CaptionPairing.swift
//  DeckedOut MessagesExtension
//
//  How the letters of a rolling line pair up with the next line's as it rolls over — the Messages
//  menu's wins under the cards (`RollingCaption`). Mirrored from PocketPoker, whose felt captions
//  roll the same way.
//

import Foundation

/// A key for every letter of the line rolled away from and the line rolled to. A letter with the same
/// key in both is the same letter: it stays, sliding to its new place if the line around it moved, or
/// rolls over into its counterpart if it changed. A letter whose key is in one line only rolls out or
/// in where it stands.
///
/// - **Numbers** pair from the right, units with units, so a count that gains a digit rolls just the
///   digits that changed. A grouping or decimal mark between digits is part of its number ("1,234",
///   "4.99", "2.5K"), and numbers pair in order, so the 5 of "2 of 5" never pairs with the 2.
/// - **Everything else** pairs by the longest run of letters the two lines have in common, in order,
///   so "Won" stays put when "Hands" loses its "s", in any language's plural. Unless most of the
///   words are shared, though, the lines aren't one line with a different count but two different
///   lines ("Equipped" and "Owned"), and nothing pairs: the whole line rolls over rather than an
///   "ed" sliding across from one to the other.
/// - **By word**, for lines that say different things around the same marks ("$1.99 - Card Back" and
///   "$2.99 - Full Deck"), everything but the numbers pairs as whole words, however few are shared: the
///   "$" and the "-" stay, and "Back" rolls over whole rather than leave its "ck" for "Deck".
struct CaptionPairing {
    let old: [String]
    let new: [String]

    init(from: String, to: String, byWord: Bool = false) {
        let oldLetters = from.map(String.init)
        let newLetters = to.map(String.init)
        let oldNumbers = Self.numberPlaces(oldLetters)
        let newNumbers = Self.numberPlaces(newLetters)

        // The words, without the numbers, and which of them are shared.
        let oldWords = oldLetters.indices.filter { oldNumbers[$0] == nil }
        let newWords = newLetters.indices.filter { newNumbers[$0] == nil }
        let pair = byWord ? Self.commonWords : Self.commonRun
        var shared = pair(oldWords.map { oldLetters[$0] }, newWords.map { newLetters[$0] })
        if !byWord, shared.count * 2 < max(oldWords.count, newWords.count) { shared = [] }
        let partner = Dictionary(uniqueKeysWithValues: shared)
        let paired = Set(partner.values)

        var old = oldLetters.indices.map { index in
            oldNumbers[index].map { "number\($0.number).\($0.fromRight)" } ?? ""
        }
        for (word, index) in oldWords.enumerated() {
            old[index] = partner[word].map { "text\($0)" } ?? "gone\(word)"
        }
        var new = newLetters.indices.map { index in
            newNumbers[index].map { "number\($0.number).\($0.fromRight)" } ?? ""
        }
        for (word, index) in newWords.enumerated() {
            new[index] = paired.contains(word) ? "text\(word)" : "new\(word)"
        }

        self.old = old
        self.new = new
    }

    /// The first number in a line, for rolling a count up when it grows and down when it shrinks.
    static func count(in line: String) -> Double? {
        let letters = line.map(String.init)
        let places = numberPlaces(letters)
        guard let start = letters.indices.first(where: { places[$0] != nil }) else { return nil }
        var value = 0.0
        for index in start..<letters.count {
            guard let place = places[index], place.number == 0 else { break }
            if let digit = letters[index].first?.wholeNumberValue { value = value * 10 + Double(digit) }
        }
        return value
    }

    /// Marks that group a number's digits or set off its decimals, in any locale.
    private static let numberMarks: Set<String> = [",", ".", "'", "’", "\u{00A0}", "\u{202F}", "\u{066B}", "\u{066C}"]

    private static func isDigit(_ letter: String) -> Bool { letter.first?.isNumber == true }

    /// For each letter that's part of a number: which number, counted from the start of the line, and
    /// its place counted from the number's right.
    private static func numberPlaces(_ letters: [String]) -> [Int: (number: Int, fromRight: Int)] {
        var places: [Int: (number: Int, fromRight: Int)] = [:]
        var number = 0
        var index = 0
        while index < letters.count {
            guard isDigit(letters[index]) else {
                index += 1
                continue
            }
            var end = index + 1
            while end < letters.count {
                if isDigit(letters[end]) {
                    end += 1
                } else if numberMarks.contains(letters[end]), end + 1 < letters.count, isDigit(letters[end + 1]) {
                    end += 2
                } else {
                    break
                }
            }
            for place in index..<end { places[place] = (number, end - 1 - place) }
            number += 1
            index = end
        }
        return places
    }

    /// The letters of the whole words two lines share, in order, as pairs of places. A space is a word of its own.
    private static func commonWords(_ a: [String], _ b: [String]) -> [(Int, Int)] {
        func words(_ letters: [String]) -> [Range<Int>] {
            var words: [Range<Int>] = []
            for (place, letter) in letters.enumerated() {
                if let last = words.last, ![letter, letters[place - 1]].contains(where: { $0.allSatisfy(\.isWhitespace) }) {
                    words[words.count - 1] = last.lowerBound..<place + 1
                } else {
                    words.append(place..<place + 1)
                }
            }
            return words
        }
        let aWords = words(a), bWords = words(b)
        return commonRun(aWords.map { a[$0].joined() }, bWords.map { b[$0].joined() })
            .flatMap { Array(zip(aWords[$0], bWords[$1])) }
    }

    /// The longest run of letters two lines share, in order, as pairs of places: one in `a`, one in `b`.
    private static func commonRun(_ a: [String], _ b: [String]) -> [(Int, Int)] {
        guard !a.isEmpty, !b.isEmpty else { return [] }
        // lengths[i][j]: the longest shared run of a[i...] and b[j...].
        var lengths = Array(repeating: Array(repeating: 0, count: b.count + 1), count: a.count + 1)
        for i in stride(from: a.count - 1, through: 0, by: -1) {
            for j in stride(from: b.count - 1, through: 0, by: -1) {
                lengths[i][j] = a[i] == b[j] ? lengths[i + 1][j + 1] + 1 : max(lengths[i + 1][j], lengths[i][j + 1])
            }
        }
        var pairs: [(Int, Int)] = []
        var i = 0, j = 0
        while i < a.count, j < b.count {
            if a[i] == b[j] {
                pairs.append((i, j))
                i += 1
                j += 1
            } else if lengths[i + 1][j] >= lengths[i][j + 1] {
                i += 1
            } else {
                j += 1
            }
        }
        return pairs
    }
}

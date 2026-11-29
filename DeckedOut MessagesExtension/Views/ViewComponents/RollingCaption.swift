//
//  RollingCaption.swift
//  DeckedOut MessagesExtension
//
//  A line of text that rolls over to the next the way PocketPoker's felt caption does: the letters the
//  two lines share stay put, sliding along if the line around them moved, and only those that differ
//  roll out and in (`CaptionPairing`). So "2 Wins" to "1 Win" rolls the 2 and the s and
//  leaves "Win" where it is. `.numericText()` rolled the whole word over.
//

import SwiftUI

struct RollingCaption: View {
    let text: String
    /// What the roll rides on.
    var animation: Animation = .snappy

    /// The pieces on screen: runs of letters that roll together. Cut by the change being rolled, so a
    /// run either stays or goes as a whole, and stays a single `Text` — a word keeps its kerning, and
    /// an Arabic word is never cut. One piece, the whole line, while nothing is rolling.
    @State private var pieces: [Piece] = []
    @State private var rollsUp = true
    /// The line `pieces` last spelled, and which roll last set them, so a roll overtaken by the next
    /// change doesn't land on top of it.
    @State private var shown: String?
    @State private var generation = 0

    struct Piece: Identifiable, Equatable {
        let id: String
        let text: String
    }

    var body: some View {
        HStack(spacing: 0) {
            ForEach(pieces) { piece in
                Text(verbatim: piece.text)
                    .transition(.asymmetric(insertion: roll(in: true), removal: roll(in: false)))
            }
        }
        .fixedSize()
        .onAppear { settle(on: text) }
        .onChange(of: text) { old, new in
            roll(from: shown ?? old, to: new)
        }
    }

    /// Letters arriving come up from below and leaving ones go on up, rolling up; the other way down.
    private func roll(in arriving: Bool) -> AnyTransition {
        let distance: CGFloat = 10
        let below = rollsUp == arriving
        return .offset(y: below ? distance : -distance).combined(with: .opacity)
    }

    private func settle(on line: String) {
        pieces = [Piece(id: "whole", text: Self.spaced(line))]
        shown = line
    }

    private func roll(from old: String, to new: String) {
        guard old != new else { return }
        let cut = Self.cut(from: old, to: new)
        rollsUp = Self.rollsUp(from: old, to: new)
        generation += 1
        let roll = generation
        // First the old line again, cut where the change falls — the same letters in the same places
        // — then, a frame on, the new one: the runs both share keep their identity and slide, and the
        // rest roll out and in.
        var still = Transaction()
        still.disablesAnimations = true
        withTransaction(still) { pieces = cut.old }
        shown = new
        DispatchQueue.main.async {
            guard roll == generation else { return }
            withAnimation(animation) {
                pieces = cut.new
            } completion: {
                // Back to one `Text` once it has landed, so nothing is left cut.
                guard roll == generation else { return }
                withTransaction(still) { settle(on: new) }
            }
        }
    }

    private static func rollsUp(from old: String, to new: String) -> Bool {
        guard let before = CaptionPairing.count(in: old), let after = CaptionPairing.count(in: new) else { return true }
        return after >= before
    }

    /// Both lines in runs: a letter that stays is one with the same key and the same letter in each,
    /// and a run of them is cut wherever its letters stop being neighbours in either line.
    static func cut(from old: String, to new: String) -> (old: [Piece], new: [Piece]) {
        let pairing = CaptionPairing(from: old, to: new)
        let oldLetters = old.map(String.init)
        let newLetters = new.map(String.init)
        let newIndexByKey = Dictionary(pairing.new.enumerated().map { ($1, $0) }, uniquingKeysWith: { first, _ in first })

        // For each old letter that stays, where it is in the new line.
        var partner: [Int?] = oldLetters.indices.map { i in
            guard let j = newIndexByKey[pairing.old[i]], newLetters[j] == oldLetters[i] else { return nil }
            return j
        }
        var oldIndexByNew: [Int: Int] = [:]
        for (i, j) in partner.enumerated() { if let j { oldIndexByNew[j] = i } }

        // A word whose letters join (Arabic) can't be cut without its letters coming apart, so where
        // any of it changes, all of it rolls — "رابحة" over into "رابحتان" — in both lines.
        let oldWords = joinedWords(oldLetters)
        let newWords = joinedWords(newLetters)
        var settled = false
        while !settled {
            settled = true
            for word in oldWords where word.contains(where: { partner[$0] == nil }) {
                for i in word { if let j = partner[i] { partner[i] = nil; oldIndexByNew[j] = nil; settled = false } }
            }
            for word in newWords where word.contains(where: { oldIndexByNew[$0] == nil }) {
                for j in word { if let i = oldIndexByNew[j] { oldIndexByNew[j] = nil; partner[i] = nil; settled = false } }
            }
        }

        func runs(count: Int, stays: (Int) -> Int?, letters: [String], prefix: String) -> [Piece] {
            var pieces: [Piece] = []
            var start = 0
            while start < count {
                var end = start + 1
                if let other = stays(start) {
                    while end < count, let next = stays(end), next == other + (end - start) { end += 1 }
                    // A run that stays is named for where it starts in the old line, in both lines.
                    let oldStart = prefix == "old" ? start : other
                    pieces.append(Piece(id: "stay\(oldStart)", text: spaced(letters[start..<end].joined())))
                } else {
                    while end < count, stays(end) == nil { end += 1 }
                    pieces.append(Piece(id: "\(prefix)\(start)", text: spaced(letters[start..<end].joined())))
                }
                start = end
            }
            return pieces
        }

        return (runs(count: oldLetters.count, stays: { partner[$0] }, letters: oldLetters, prefix: "old"),
                runs(count: newLetters.count, stays: { oldIndexByNew[$0] }, letters: newLetters, prefix: "new"))
    }

    /// The places of each word in a line whose letters join one to the next — any word with an Arabic
    /// letter in it.
    private static func joinedWords(_ letters: [String]) -> [[Int]] {
        var words: [[Int]] = []
        var word: [Int] = []
        func close() {
            if word.contains(where: { joins(letters[$0]) }) { words.append(word) }
            word = []
        }
        for (i, letter) in letters.enumerated() {
            if letter.allSatisfy(\.isWhitespace) { close() } else { word.append(i) }
        }
        close()
        return words
    }

    private static func joins(_ letter: String) -> Bool {
        letter.unicodeScalars.contains { scalar in
            switch scalar.value {
            case 0x0600...0x06FF, 0x0750...0x077F, 0x08A0...0x08FF, 0xFB50...0xFDFF, 0xFE70...0xFEFF: true
            default: false
            }
        }
    }

    /// Spaces that don't break, so one at either end of a run still takes its room.
    private static func spaced(_ text: String) -> String {
        text.replacingOccurrences(of: " ", with: "\u{00A0}")
    }
}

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
    let animation: Animation
    /// Whether a word stays or rolls whole, for lines of different words rather than one with a different
    /// count (`CaptionPairing`).
    let byWord: Bool

    /// The line the caption is on, or rolling to.
    @State private var line: String
    /// The latest rolls, in order, and how many there have been altogether: the number everything is drawn from
    /// (`RollingLine`), animated from one whole number to the next.
    @State private var rolls: [Roll] = []
    @State private var turn = 0
    /// How wide a picture the line is drawn in: more than nearly any line takes, so it's the same one throughout.
    @ScaledMetric private var pictureWidth: CGFloat = 300

    init(text: String, animation: Animation = .snappy, byWord: Bool = false) {
        self.text = text
        self.animation = animation
        self.byWord = byWord
        _line = State(initialValue: text)
    }

    /// Runs of letters that roll together. Cut by the change being rolled, so a run either stays or goes as
    /// a whole, and stays a single `Text` — a word keeps its kerning, and an Arabic word is never cut.
    struct Piece: Identifiable, Equatable {
        let id: String
        let text: String
        /// Its place in the line being rolled away from, and in the line being rolled to: nil in the
        /// one it isn't part of.
        var old: Int? = nil
        var new: Int? = nil
    }

    /// One line rolling over into the next.
    struct Roll {
        /// Both lines' pieces: the runs they share, the old line's that go and the new line's that come.
        let pieces: [Piece]
        let isUpward: Bool

        init(from old: String, to new: String, byWord: Bool) {
            pieces = RollingCaption.both(RollingCaption.cut(from: old, to: new, byWord: byWord))
            isUpward = RollingCaption.rollsUp(from: old, to: new)
        }
    }

    /// The line's room is the whole line's, and its letters are drawn over that in one picture of a size that
    /// never changes, whatever they're cut into. SwiftUI packs the small things it draws into one sheet and
    /// shows each its own part of it. Drawn as they came, the letters were several things while they rolled and
    /// one when they stood, so the sheet was packed again at every roll, and now and then a frame showed the new
    /// sheet by the old places: a second crown where the count goes, and half of "Wins" off to the right of it.
    var body: some View {
        Text(verbatim: Self.spaced(line))
            .fixedSize()
            .hidden()
            .overlay {
                RollingLine(turn: Double(turn), line: line, rolls: rolls, firstTurn: turn - rolls.count, width: pictureWidth)
                    .padding(Self.pictureMargin)
                    .drawingGroup()
                    .padding(-Self.pictureMargin)
                    .fixedSize()
            }
            .onChange(of: text) { _, new in
                guard new != line else { return }
                withAnimation(animation) {
                    rolls = rolls.suffix(Self.rollsKept - 1) + [Roll(from: line, to: new, byWord: byWord)]
                    turn += 1
                    line = new
                }
            }
    }

    /// Room in the picture for letters off the line, and for their shadow: it cuts off what's past its edge.
    private static let pictureMargin: CGFloat = 20
    /// More rolls than can be under way at once: a flick goes past five cards at most.
    private static let rollsKept = 8

    private static func rollsUp(from old: String, to new: String) -> Bool {
        guard let before = CaptionPairing.count(in: old), let after = CaptionPairing.count(in: new) else { return true }
        return after >= before
    }

    /// Both lines' pieces in one list, each with its place in the line or lines it's in: the old line's
    /// in order, then the new line's arrivals.
    private static func both(_ cut: (old: [Piece], new: [Piece])) -> [Piece] {
        let newPlaces = Dictionary(cut.new.enumerated().map { ($1.id, $0) }, uniquingKeysWith: { first, _ in first })
        var pieces = cut.old.enumerated().map { place, piece in
            Piece(id: piece.id, text: piece.text, old: place, new: newPlaces[piece.id])
        }
        let staying = Set(pieces.map(\.id))
        for (place, piece) in cut.new.enumerated() where !staying.contains(piece.id) {
            pieces.append(Piece(id: piece.id, text: piece.text, new: place))
        }
        return pieces
    }

    /// Both lines in runs: a letter that stays is one with the same key and the same letter in each,
    /// and a run of them is cut wherever its letters stop being neighbours in either line.
    static func cut(from old: String, to new: String, byWord: Bool = false) -> (old: [Piece], new: [Piece]) {
        let pairing = CaptionPairing(from: old, to: new, byWord: byWord)
        let oldLetters = old.map(String.init)
        let newLetters = new.map(String.init)
        // An Arabic line with a price in it can run in either direction, depending on how the currency's
        // written, so where its pieces go isn't known from their order: it all rolls over at once.
        if byWord, (oldLetters + newLetters).contains(where: joins) {
            return ([Piece(id: "old0", text: spaced(old))], [Piece(id: "new0", text: spaced(new))])
        }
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

    /// The places of each word in a line whose letters join one to the next, as Arabic's do. Its numbers
    /// too: they read left to right in a line that runs right to left, so one cut into pieces would have
    /// its digits laid out backwards.
    private static func joinedWords(_ letters: [String]) -> [[Int]] {
        guard letters.contains(where: joins) else { return [] }
        return letters.indices.split { letters[$0].allSatisfy(\.isWhitespace) }.map(Array.init)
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
    fileprivate static func spaced(_ text: String) -> String {
        text.replacingOccurrences(of: " ", with: "\u{00A0}")
    }
}

/// The caption as it stands `turn` rolls along: at 2.4 it's 40% of the way through the third.
///
/// Every letter's place, height and strength come from that one number, so they go together. A roll that's
/// overtaken by the next doesn't stop or start again, the number only has further to go. With an animation to
/// each letter, those already on their way and those just starting were a few frames apart, and what was left of
/// a letter's last move was added to its next: a digit rolling out jumped most of the way in one frame.
private struct RollingLine: View, Animatable {
    var turn: Double
    let line: String
    let rolls: [RollingCaption.Roll]
    /// How many rolls there were before the first of `rolls`.
    let firstTurn: Int
    /// The row's width, unless a line is wider.
    let width: CGFloat

    var animatableData: Double {
        get { turn }
        set { turn = newValue }
    }

    var body: some View {
        let place = min(max(turn - Double(firstTurn), 0), Double(rolls.count))
        Group {
            if place > Double(rolls.count) - 0.005 { //in one piece once the last has landed
                row([.init(id: "whole", text: RollingCaption.spaced(line), old: 0, new: 0)], progress: 1)
            } else {
                let roll = rolls[Int(place)]
                row(roll.pieces, distance: roll.isUpward ? 10 : -10, progress: place.truncatingRemainder(dividingBy: 1))
            }
        }
        .transaction { $0.animation = nil } //`turn` is the animation: nothing in here is to have one of its own
    }

    /// Letters arriving come from `distance` below and leaving ones go on as far above, or the other way about
    /// where it's negative.
    private func row(_ pieces: [RollingCaption.Piece], distance: CGFloat = 0, progress: Double) -> some View {
        RollingRow(progress: progress, minWidth: width) {
            ForEach(pieces) { piece in
                Text(verbatim: piece.text)
                    .offset(y: piece.new == nil ? -distance * progress : piece.old == nil ? distance * (1 - progress) : 0)
                    .opacity(piece.new == nil ? 1 - progress : piece.old == nil ? progress : 1)
                    .layoutValue(key: RollingRow.Place.self, value: .init(old: piece.old, new: piece.new))
            }
        }
    }
}

/// The caption's pieces in a row, part of the way from the line rolled away from to the one rolled to, both
/// centred on the same middle. A piece in only one of the lines stays where that line has it: one rolling out
/// leaves from where it stood, and one rolling in arrives where it will stand.
private struct RollingRow: Layout {
    let progress: Double
    let minWidth: CGFloat

    /// A piece's place in each line, nil in a line it isn't part of.
    struct Place: LayoutValueKey {
        var old: Int?
        var new: Int?
        static let defaultValue = Place()
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let sizes = subviews.map { $0.sizeThatFits(.unspecified) }
        func width(_ place: (Place) -> Int?) -> CGFloat {
            subviews.indices.reduce(0) { place(subviews[$1][Place.self]) == nil ? $0 : $0 + sizes[$1].width }
        }
        return CGSize(width: max(width(\.old), width(\.new), minWidth), height: sizes.map(\.height).max() ?? 0)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let sizes = subviews.map { $0.sizeThatFits(.unspecified) }
        /// Where each piece of a line starts, the line centred in the bounds.
        func starts(_ place: (Place) -> Int?) -> [Int: CGFloat] {
            let line = subviews.indices
                .compactMap { i in place(subviews[i][Place.self]).map { (piece: i, place: $0) } }
                .sorted { $0.place < $1.place }
            var x = bounds.midX - line.reduce(0) { $0 + sizes[$1.piece].width } / 2
            var starts: [Int: CGFloat] = [:]
            for (piece, _) in line {
                starts[piece] = x
                x += sizes[piece].width
            }
            return starts
        }
        let old = starts(\.old)
        let new = starts(\.new)
        for i in subviews.indices {
            guard let from = old[i] ?? new[i], let to = new[i] ?? old[i] else { continue } //every piece is in one of them
            subviews[i].place(at: CGPoint(x: from + (to - from) * progress, y: bounds.midY), anchor: .leading, proposal: ProposedViewSize(sizes[i]))
        }
    }
}

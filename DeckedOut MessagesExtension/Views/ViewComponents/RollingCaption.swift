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
    /// Whether a word stays or rolls whole, for lines of different words rather than one with a different
    /// count (`CaptionPairing`).
    var byWord = false

    /// The pieces on screen: runs of letters that roll together. Cut by the change being rolled, so a
    /// run either stays or goes as a whole, and stays a single `Text` — a word keeps its kerning, and
    /// an Arabic word is never cut. One piece, the whole line, while nothing is rolling.
    ///
    /// While a roll is under way both lines' pieces are here at once — the runs they share, the old
    /// line's that are going and the new line's that are coming — and `landed` says which of the two
    /// lines the row is laid out as.
    @State private var pieces: [Piece] = []
    @State private var landed = true
    @State private var rollsUp = true
    /// The line `pieces` last spelled, and which roll last set them, so a roll overtaken by the next
    /// change doesn't land on top of it.
    @State private var shown: String?
    @State private var generation = 0

    struct Piece: Identifiable, Equatable {
        let id: String
        let text: String
        /// Its place in the line being rolled away from, and in the line being rolled to: nil in the
        /// one it isn't part of.
        var old: Int? = nil
        var new: Int? = nil
    }

    var body: some View {
        RollingRow(landed: landed) {
            ForEach(pieces.isEmpty ? [Self.whole(text)] : pieces) { piece in //empty until `onAppear`, a frame after a line sliding in has to have its width
                let lift = lift(of: piece)
                Text(verbatim: piece.text)
                    .offset(y: lift)
                    .opacity(lift == 0 ? 1 : 0)
                    .layoutValue(key: RollingRow.Place.self, value: .init(old: piece.old, new: piece.new))
            }
        }
        .fixedSize()
        .onAppear { settle(on: text) }
        .onChange(of: text) { old, new in
            roll(from: shown ?? old, to: new)
        }
    }

    /// How far a piece is off the line: letters arriving come up from below and leaving ones go on
    /// up, rolling up; the other way down. Nothing for a piece in the line the row is laid out as.
    private func lift(of piece: Piece) -> CGFloat {
        let distance: CGFloat = 10
        if landed, piece.new == nil { return rollsUp ? -distance : distance }
        if !landed, piece.old == nil { return rollsUp ? distance : -distance }
        return 0
    }

    private func settle(on line: String) {
        pieces = [Self.whole(line)]
        landed = true
        shown = line
    }

    private static func whole(_ line: String) -> Piece {
        Piece(id: "whole", text: spaced(line), old: 0, new: 0)
    }

    private func roll(from old: String, to new: String) {
        guard old != new else { return }
        let cut = Self.cut(from: old, to: new, byWord: byWord)
        generation += 1
        let roll = generation
        // First the old line again, cut where the change falls — the same letters in the same places
        // — with the new line's arrivals waiting off it; then, a frame on, the row laid out as the new
        // line: the runs both share slide, and the rest roll out and in where they stand.
        //
        // The ones going stay in the row, rather than leave it with a transition: a view on its way
        // out is drawn where it last stood in whatever layer holds it, and the menu holds this line
        // in layers that start at its left end — which, as the line narrows and centres itself again,
        // moves, and took a rolling-out "s" off to one side with it.
        var still = Transaction()
        still.disablesAnimations = true
        withTransaction(still) {
            pieces = Self.both(cut)
            landed = false
            rollsUp = Self.rollsUp(from: old, to: new)
        }
        shown = new
        DispatchQueue.main.async {
            guard roll == generation else { return }
            withAnimation(animation) {
                landed = true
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
    private static func spaced(_ text: String) -> String {
        text.replacingOccurrences(of: " ", with: "\u{00A0}")
    }
}

/// The caption's pieces in a row, laid out as the line rolled away from or the one rolled to, either
/// line centred on the same middle. A piece in only the other line stays where that line has it: one
/// rolling out leaves from where it stood, and one rolling in arrives where it will stand.
private struct RollingRow: Layout {
    var landed: Bool

    /// A piece's place in each line, nil in a line it isn't part of.
    struct Place: LayoutValueKey {
        var old: Int?
        var new: Int?
        static let defaultValue = Place()
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let sizes = subviews.map { $0.sizeThatFits(.unspecified) }
        let width = subviews.indices.reduce(CGFloat(0)) { sum, i in
            let place = subviews[i][Place.self]
            return (landed ? place.new : place.old) == nil ? sum : sum + sizes[i].width
        }
        return CGSize(width: width, height: sizes.map(\.height).max() ?? 0)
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
            let x = (landed ? new[i] ?? old[i] : old[i] ?? new[i]) ?? bounds.minX
            subviews[i].place(at: CGPoint(x: x, y: bounds.midY), anchor: .leading, proposal: ProposedViewSize(sizes[i]))
        }
    }
}

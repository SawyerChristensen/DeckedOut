//
//  ScopaViewComponents.swift
//  DeckedOut
//
//  Created by Sawyer Christensen on 9/28/26.
//

import SwiftUI

/// Where the game view looks up a card's or marker's position (SPEC §5). Anchors are `CribbageCardAnchor`s in the
/// `CribbageSpace` coordinate space, reported through `reportsCribbageAnchor`.
enum ScopaFrameSlot: Hashable {
    case handCard(Int)                          // keyed by card.id, so sorting never retargets a flight
    case tableCard(Int)                         // keyed by card.id
    case opponentSlot(seat: Int, index: Int)    // a face-down fan's slot
    case capturePile(seat: Int)                 // the stack a seat's captures fly to
    case stock
}

/// A card travelling between two anchors in the game view's top overlay layer.
struct ScopaFlyingCard: Identifiable {
    let id: Int
    let card: Card
    let backName: String? // nil = the local player's own deck
    var center: CGPoint
    var angle: Angle
    var height: CGFloat
    var flip: Double      // 0 face up, 180 face down
    var opacity: Double = 1
    var isDown = false    // another seat's card, turned into the viewer's deck
}

/// Table cards grow into place one after another while a round is being dealt; cards that arrive any other time
/// (a trail landing, the first look at the game) are simply there.
struct ScopaTableDealEntrance: ViewModifier {
    let index: Int
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private var motionSpeed: Double { reduceMotion ? 0.66 : 1.0 } //animations should run at 2/3 speed when "Reduce Motion" is enabled
    @State private var hasEntered: Bool

    init(index: Int, isDealing: Bool) {
        self.index = index
        _hasEntered = State(initialValue: !isDealing)
    }

    func body(content: Content) -> some View {
        content
            .scaleEffect(hasEntered ? 1 : 0.6)
            .opacity(hasEntered ? 1 : 0)
            .onAppear {
                guard !hasEntered else { return }
                withAnimation(.spring(response: 0.45, dampingFraction: 0.75).delay(Double(index) * 0.06).speed(motionSpeed)) {
                    hasEntered = true
                }
            }
    }
}

/// Lays subviews out left to right in rows of equal-sized cells, wrapping when a row is full and centering each row.
/// The view keeps its card identity as the count changes, so cards glide to their new cells.
struct ScopaFlowLayout: Layout {
    var spacing: CGFloat = 6

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let rows = arrangedRows(width: proposal.width ?? .infinity, subviews: subviews)
        let width = rows.map(\.width).max() ?? 0
        let height = rows.reduce(0) { $0 + $1.height } + spacing * CGFloat(max(rows.count - 1, 0))
        return CGSize(width: width, height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let rows = arrangedRows(width: bounds.width, subviews: subviews)
        var y = bounds.minY
        for row in rows {
            var x = bounds.minX + (bounds.width - row.width) / 2
            for index in row.indices {
                let size = subviews[index].sizeThatFits(.unspecified)
                subviews[index].place(at: CGPoint(x: x, y: y), anchor: .topLeading, proposal: ProposedViewSize(size))
                x += size.width + spacing
            }
            y += row.height + spacing
        }
    }

    private struct Row {
        var indices: [Int] = []
        var width: CGFloat = 0
        var height: CGFloat = 0
    }

    private func arrangedRows(width: CGFloat, subviews: Subviews) -> [Row] {
        var rows: [Row] = []
        var current = Row()
        for index in subviews.indices {
            let size = subviews[index].sizeThatFits(.unspecified)
            let needed = current.indices.isEmpty ? size.width : current.width + spacing + size.width
            if needed > width, !current.indices.isEmpty {
                rows.append(current)
                current = Row()
            }
            current.width = current.indices.isEmpty ? size.width : current.width + spacing + size.width
            current.height = max(current.height, size.height)
            current.indices.append(index)
        }
        if !current.indices.isEmpty { rows.append(current) }
        return rows
    }
}

/// A name in the room it is given: on one line where it fits there at (nearly) full size, otherwise on two, broken
/// at the space or hyphen that leaves them most even, and only then smaller. `minimumScaleFactor` can't be trusted with that:
/// where a word is wider than its line it may split the word over the two, or cut the name, and keep the letters large.
struct ScopaFittedName: View {
    let text: String
    let alignment: TextAlignment

    private struct Attempt: Identifiable {
        let id: Int
        let text: String
        let scale: CGFloat
    }

    /// Every way to write the name, the best first: the first that fits is the one shown.
    private var attempts: [Attempt] {
        let lines = Self.inTwoLines(text)
        let shrinking = stride(from: 100, through: 40, by: -5).map { CGFloat($0) / 100 }
        let onOneLine = lines == text ? [] : shrinking.filter { $0 >= 0.85 }.map { (text, $0) }
        return (onOneLine + shrinking.map { (lines, $0) }).enumerated().map { Attempt(id: $0, text: $1.0, scale: $1.1) }
    }

    var body: some View {
        ViewThatFits {
            ForEach(attempts) { attempt in
                ScopaShrunken(scale: attempt.scale) {
                    Text(verbatim: attempt.text)
                        .multilineTextAlignment(alignment)
                        .scaleEffect(attempt.scale)
                }
            }
        }
    }

    /// The name broken where that leaves the lines most even: a space makes way for the break, a hyphen stays at the
    /// end of its line. As it is if it has neither.
    static func inTwoLines(_ name: String) -> String {
        let breaks = name.indices.compactMap { index -> (end: String.Index, start: String.Index)? in
            let next = name.index(after: index)
            guard index > name.startIndex, next < name.endIndex else { return nil }
            switch name[index] {
            case " ": return (index, next)
            case "-": return (next, next)
            default: return nil
            }
        }
        let longerLine = { (at: (end: String.Index, start: String.Index)) in max(name[..<at.end].count, name[at.start...].count) }
        guard let middle = breaks.min(by: { longerLine($0) < longerLine($1) }) else { return name }
        return name[..<middle.end] + "\n" + name[middle.start...]
    }
}

/// Takes up the room of a view that is drawn at `scale` of its ideal size.
private struct ScopaShrunken: Layout {
    let scale: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let ideal = subviews.first?.sizeThatFits(.unspecified) ?? .zero
        return CGSize(width: ideal.width * scale, height: ideal.height * scale)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        subviews.first?.place(at: CGPoint(x: bounds.midX, y: bounds.midY), anchor: .center, proposal: .unspecified)
    }
}

/// What a face card counts for in Scopa (8, 9 and 10), which its face doesn't say: a small number on the corner
/// the hand's overlap and the card's own index leave free.
struct ScopaValueBadge: ViewModifier {
    let card: Card
    let cardHeight: CGFloat

    private var showsValue: Bool { card.rank == .jack || card.rank == .queen || card.rank == .king }

    func body(content: Content) -> some View {
        content.overlay(alignment: .bottomLeading) {
            if showsValue {
                Text(verbatim: "\(scopaValue(card))")
                    .font(.system(size: max(10, cardHeight * 0.16), weight: .heavy, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(.white)
                    .padding(.horizontal, max(4, cardHeight * 0.05))
                    .padding(.vertical, 1)
                    .background(Capsule().fill(Color.black.opacity(0.75)))
                    .overlay(Capsule().stroke(Color.white.opacity(0.45), lineWidth: 0.5))
                    .padding(max(2, cardHeight * 0.035))
                    .accessibilityHidden(true) //the card's spoken name carries the value
            }
        }
    }
}

/// What a side has taken this round, on one line: the size of its pile, how many of those are coins (diamonds),
/// the seven of coins once it is in there, and its scopas. Partners share a pile, so both their plates show it.
struct ScopaSeatTally: View {
    @EnvironmentObject var game: ScopaManager

    /// The coins and the seven of coins are a count anyone at a real table would have to keep in their head.
    /// False leaves the pile's size and the scopas, which lie face up at a real table too.
    static let showsCoins = true

    let seat: Int
    var isCompact = false //three seats share the top row: a third of the width each
    let onAnchor: (ScopaFrameSlot, CribbageCardAnchor) -> Void

    var body: some View {
        let pile = game.pile(forSeat: seat)
        let scopas = game.scopas(forSeat: seat)

        HStack(spacing: isCompact ? 5 : 7) {
            HStack(spacing: 2) {
                Image(systemName: "rectangle.stack.fill")
                    .reportsCribbageAnchor(height: 20) { onAnchor(.capturePile(seat: seat), $0) }
                Text(verbatim: "\(pile.count)").monospacedDigit()
            }
            if Self.showsCoins {
                HStack(spacing: 2) {
                    Image(systemName: "suit.diamond.fill")
                    Text(verbatim: "\(pile.filter { $0.suit == .diamonds }.count)").monospacedDigit()
                }
                if pile.contains(ScopaManager.sevenOfCoins) {
                    HStack(spacing: 0) {
                        Text(verbatim: "7")
                        Image(systemName: "suit.diamond.fill")
                    }
                    .foregroundStyle(Color.winYellow)
                    .transition(.scale(scale: 0.4).combined(with: .opacity))
                }
            }
            if scopas > 0 {
                HStack(spacing: 2) {
                    Image(systemName: "star.fill")
                    Text(verbatim: "\(scopas)").monospacedDigit()
                }
                .foregroundStyle(Color.winYellow)
                .transition(.scale(scale: 0.4).combined(with: .opacity))
            }
        }
        .font(.caption2.weight(.bold))
        .foregroundStyle(.white.opacity(0.75))
        .lineLimit(1)
        .fixedSize()
        .dynamicTypeSize(...(isCompact ? DynamicTypeSize.large : DynamicTypeSize.xxxLarge)) //a row of small counters with a seat's width and no more
    }
}

extension ScopaManager {
    static let sevenOfCoins = Card(suit: .diamonds, rank: .seven)

    /// A seat's plate for VoiceOver: whether it deals, and what its side has taken this round.
    func tallyDescription(forSeat seat: Int) -> String {
        let pile = pile(forSeat: seat)
        let scopas = scopas(forSeat: seat)
        var parts: [String] = []
        if seat == displayTable.dealer {
            parts.append(String(localized: "Dealer", comment: "VoiceOver: this seat dealt the hand"))
        }
        parts.append(String(localized: "Captured: \(pile.count)", comment: "Scopa VoiceOver: how many cards a seat has captured this round"))
        if ScopaSeatTally.showsCoins {
            parts.append(Self.labeled(String(localized: "Coins", comment: "Scopa round results row: how many diamonds (coins) each team captured; the team with the most scores a point"), "\(pile.filter { $0.suit == .diamonds }.count)"))
            if pile.contains(Self.sevenOfCoins) {
                parts.append(String(localized: "Seven of coins", comment: "Scopa round results row: which team captured the seven of diamonds, worth a point"))
            }
        }
        if scopas > 0 {
            parts.append(String(localized: "Scopas: \(scopas)", comment: "Scopa VoiceOver: how many scopas (table sweeps) a seat has made this round"))
        }
        return parts.joined(separator: ", ")
    }
}

/// The end of the game for someone in the chat who had no seat in it: who won and every side's total, with no
/// trophy and no loss mark, since a watcher neither won nor lost.
struct ScopaFinalScoresView: View {
    let headline: String?
    let lines: [String]

    var body: some View {
        VStack(spacing: 6) {
            Text("Game over!", comment: "Banner over a finished game for someone watching without a seat")
                .font(.title2.weight(.heavy))
            if let headline {
                Text(verbatim: headline)
                    .font(.headline)
                    .multilineTextAlignment(.center)
            }
            VStack(spacing: 2) {
                ForEach(Array(lines.enumerated()), id: \.offset) { _, line in
                    Text(verbatim: line)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.white.opacity(0.9))
                        .multilineTextAlignment(.center)
                        .lineLimit(2) //a long seat name wraps before it shrinks: the number is at its end
                        .minimumScaleFactor(0.6)
                }
            }
            .padding(.top, 4)
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 28)
        .padding(.vertical, 20)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .stroke(Color.white.opacity(0.18), lineWidth: 1)
        )
        .shadow(color: .black.opacity(0.35), radius: 20, y: 8)
        .environment(\.colorScheme, .dark)
        .padding(.horizontal, 24)
        .accessibilityElement(children: .combine)
    }
}

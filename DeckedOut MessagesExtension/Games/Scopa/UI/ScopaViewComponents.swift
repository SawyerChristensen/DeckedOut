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

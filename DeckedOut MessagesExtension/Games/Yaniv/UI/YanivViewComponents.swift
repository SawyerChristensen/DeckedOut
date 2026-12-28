//
//  YanivViewComponents.swift
//  DeckedOut
//
//  Created by Sawyer Christensen on 9/29/26.
//

import SwiftUI

/// Where the game view looks up a card's or marker's position (SPEC §5.3). Anchors are `CribbageCardAnchor`s in the
/// `CribbageSpace` coordinate space, reported through `reportsCribbageAnchor`.
enum YanivFrameSlot: Hashable {
    case handCard(Int)                          // viewer's hand card, keyed by card.id
    case discardCard(Int)                       // a card in the current `lastPlay` fan, keyed by card.id
    case opponentSlot(seat: Int, index: Int)    // a face-down hand fan's slot
    case stock
}

/// The other seats, the pile and the button row, as the table lays them out: the waiting pill goes in the open felt
/// between the pile and the row (Scopa's and Cribbage's too), and a panel of results under the seats.
struct YanivOpenFeltKey: PreferenceKey {
    struct Edges {
        var seats: Anchor<CGRect>? = nil
        var pile: Anchor<CGRect>? = nil
        var row: Anchor<CGRect>? = nil

        func felt(in proxy: GeometryProxy) -> ClosedRange<CGFloat>? { range(from: pile, in: proxy) }
        func underSeats(in proxy: GeometryProxy) -> ClosedRange<CGFloat>? { range(from: seats, in: proxy) }

        private func range(from upper: Anchor<CGRect>?, in proxy: GeometryProxy) -> ClosedRange<CGFloat>? {
            guard let upper, let row else { return nil }
            let top = proxy[upper].maxY
            return top...max(top, proxy[row].minY)
        }
    }

    static let defaultValue = Edges()
    static func reduce(value: inout Edges, nextValue: () -> Edges) {
        let next = nextValue()
        value = Edges(seats: value.seats ?? next.seats, pile: value.pile ?? next.pile, row: value.row ?? next.row)
    }
}

/// Stands the waiting pill in the open felt between the pile and the button row, off the pile and off the player's
/// cards. Where its text is taller than that it grows down over the row, whose buttons it lets every tap through to.
/// What is placed is the pill in the middle of a dimmed table, so it is as tall as it takes for the dimming to reach
/// both ends.
struct YanivWaitingPlacement: Layout {
    let felt: ClosedRange<CGFloat>

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        proposal.replacingUnspecifiedDimensions()
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        guard let overlay = subviews.first else { return }
        let pillHeight = overlay.sizeThatFits(ProposedViewSize(width: bounds.width, height: nil)).height //the dimming takes any height: the pill alone has one
        let center = max((felt.lowerBound + felt.upperBound) / 2, felt.lowerBound + pillHeight / 2)
        let height = 2 * max(center, bounds.height - center)
        overlay.place(at: CGPoint(x: bounds.midX, y: bounds.minY + center), anchor: .center, proposal: ProposedViewSize(width: bounds.width, height: height))
    }
}

/// Stands a panel of results under the other seats, so that it cuts through none of their names and scores: in the
/// middle of the felt over the button row where it fits there, otherwise down from the seats, over the row and the
/// hand. All the height down to the table's foot is what the panel is offered; one that needs more covers the seats too.
struct YanivPanelPlacement: Layout {
    let felt: ClosedRange<CGFloat>
    private static let gap: CGFloat = 4

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        proposal.replacingUnspecifiedDimensions()
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        guard let panel = subviews.first else { return }
        let top = felt.lowerBound + Self.gap
        let room = ProposedViewSize(width: bounds.width, height: max(0, bounds.height - top - 2 * Self.gap))
        let halfHeight = panel.sizeThatFits(room).height / 2
        let center = min(max((felt.lowerBound + felt.upperBound) / 2, top + halfHeight), bounds.height - Self.gap - halfHeight)
        panel.place(at: CGPoint(x: bounds.midX, y: bounds.minY + center), anchor: .center, proposal: room)
    }
}

/// A card travelling between two anchors in the game view's top overlay layer (SPEC §5.3).
struct YanivFlyingCard: Identifiable {
    /// The deck the card leaves in, when that isn't the one it lands in: a card lying on the pile is in the viewer's,
    /// and one another seat takes goes off in theirs. It dissolves into the landing deck on the way.
    struct Departure {
        let backName: String? // nil = the local player's own deck
        var opacity: Double = 1
    }

    let id: Int
    let card: YanivCard
    let backName: String? // nil = the local player's own deck
    var center: CGPoint
    var angle: Angle
    var height: CGFloat
    var flip: Double      // 0 face up, 180 face down
    var opacity: Double = 1
    var departure: Departure? = nil
}

/// One deal's cards in one place: a hand, a fan of backs, the play on the pile. The cards that are there when a deal
/// appears grow in one after another (`CribbageDealEntrance`). A card that arrives later was brought by its flight,
/// which covers its place until it lands, so it is simply there: growing it in under the flight would leave it
/// half-grown, and blinking, when the flight is taken away.
///
/// `deal` names the deal (the round's number). Every round deals from the same 54 cards, so a card of the last round
/// can turn up in the same hand again; a new deal builds every card afresh, and each is dealt in.
struct YanivDealt<Content: View>: View {
    let deal: Int
    @ViewBuilder let content: (_ isDealing: Bool) -> Content

    var body: some View {
        Cards(content: content)
            .id(deal)
    }

    private struct Cards: View {
        let content: (Bool) -> Content
        @State private var hasDealt = false

        var body: some View {
            content(!hasDealt)
                .onAppear {
                    // After this pass, so the cards already here get their entrance and nothing that comes later does.
                    DispatchQueue.main.async { hasDealt = true }
                }
        }
    }
}

/// The stock badge's shimmer while `.stockReshuffled` moves the buried discard history back into it.
struct YanivStockEffect: Equatable {
    var glow: Double = 0
}

/// The dimmed tag a seat's plate shows once its score has crossed the limit (SPEC §0); the plate stays visible in the
/// fixed opponent layout rather than being removed.
struct YanivEliminatedBadge: View {
    var body: some View {
        Text(verbatim: YanivManager.eliminatedText)
            .font(.caption2.weight(.bold))
            .foregroundStyle(.white.opacity(0.6))
            .lineLimit(1)
            .minimumScaleFactor(0.6)
            .padding(.horizontal, 5)
            .padding(.vertical, 1)
            .background(Capsule().fill(Color.white.opacity(0.12)))
    }
}

/// Where a raised card will lie in the discard, on the card itself: for a set of three or more the order is the
/// player's, and only its first and last card can be taken by the next player.
struct YanivLayOrderBadge: View {
    let position: Int
    let size: CGFloat

    var body: some View {
        Text(verbatim: position.formatted())
            .font(.system(size: size * 0.62, weight: .heavy, design: .rounded))
            .monospacedDigit()
            .foregroundStyle(.black)
            .frame(width: size, height: size)
            .background(Circle().fill(Color.winYellow))
            .overlay(Circle().stroke(Color.black.opacity(0.35), lineWidth: 1))
            .shadow(color: .black.opacity(0.3), radius: 2, y: 1)
    }
}

/// The notice that stays on the table for the player who called Yaniv and won the round, until the first discard of
/// the new round sends it: nobody else has been told yet.
struct YanivUnsentCallBanner: View {
    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "paperplane.fill")
                .accessibilityHidden(true)
            Text(verbatim: YanivManager.unsentCallNote)
                .multilineTextAlignment(.leading)
                .minimumScaleFactor(0.5) // the table gives it two or three lines' height (`YanivGameView.layout`)
        }
        .font(.footnote.weight(.bold))
        .foregroundStyle(.black)
        .padding(.horizontal, 14)
        .padding(.vertical, 6)
        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color.winYellow))
        .shadow(color: .black.opacity(0.3), radius: 6, y: 2)
        .environment(\.layoutDirection, .ofAppLanguage) // it is read, where the table under it is laid out left to right in every language
        .accessibilityElement(children: .combine)
    }
}

/// The end of the game for someone in the chat who had no seat in it: who won and every seat's total, with no trophy
/// and no loss mark, since a watcher neither won nor lost.
struct YanivFinalStandingsView: View {
    let headline: String
    let lines: [String]

    var body: some View {
        VStack(spacing: 6) {
            Text(verbatim: YanivManager.gameOverText)
                .font(.title2.weight(.heavy))
            Text(verbatim: headline)
                .font(.headline)
                .multilineTextAlignment(.center)
            VStack(spacing: 2) {
                ForEach(Array(lines.enumerated()), id: \.offset) { _, line in
                    Text(verbatim: line)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.white.opacity(0.9))
                        .multilineTextAlignment(.center)
                        .lineLimit(2)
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

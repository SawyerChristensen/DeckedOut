//
//  CribbageViewComponents.swift
//  DeckedOut
//
//  Created by Sawyer Christensen on 9/11/26.
//

import SwiftUI
import Combine

/// The coordinate space every table's anchors and flying cards are measured in (SPEC A16). Never `.global`,
/// which would put every flight off by the extension's safe-area and header insets, and is in the screen's
/// points rather than the table's: on a table scaled down to fit (`MessagesViewController.layoutFittedView`)
/// a flight measured there falls short.
enum CribbageSpace {
    static let name = "cribTable"
}

/// Where a card is drawn: its visual centre, rotation and height, in the `cribTable` space.
struct CribbageCardAnchor: Equatable {
    var center: CGPoint
    var angle: Angle = .zero
    var height: CGFloat
}

enum CribbageAnchorSlot: Hashable {
    case playerCard(Int)                 // keyed by card.id, so sorting never retargets a flight
    case seatSlot(seat: Int, index: Int) // a face-down fan's slot
    case seatHand(Int)                   // the middle of a seat's hand, for what it says
    case actionRow                       // where Crib and Play are, and what the viewer says
    case deck, starter, pileNext, pileCenter, crib
}

extension View {
    /// Reports this view's centre in the `cribTable` space. `offset` is for a shift the reading can't see: one made by an
    /// `.offset` inside this view. One put on after this modifier moves the reading too, and must not be passed again.
    func reportsCribbageAnchor(offset: CGSize = .zero, angle: Angle = .zero, height: CGFloat, _ report: @escaping (CribbageCardAnchor) -> Void) -> some View {
        background(
            GeometryReader { geo in
                let frame = geo.frame(in: .named(CribbageSpace.name))
                let anchor = CribbageCardAnchor(center: CGPoint(x: frame.midX + offset.width, y: frame.midY + offset.height), angle: angle, height: height)
                Color.clear
                    .onAppear { report(anchor) }
                    .onChange(of: anchor) { _, newAnchor in report(newAnchor) }
            }
        )
    }
}

/// How a hand at the table is spread. Head to head the other player's hand is drawn at the size of the viewer's own and
/// spread the same way, a mirror of it across the table, as in Gin and Crazy 8s.
enum CribbageFan {
    static let degreesPerCard: Double = 4

    /// The overlap between neighbours in a hand of `count`: half of each covered card shows and a little more, plenty to aim a
    /// tap at, or as much as leaves the whole fan on the table. Its end cards are turned about their middles, so each
    /// reaches further out than an upright card would.
    static func spacing(count: Int, cardHeight: CGFloat, availableWidth: CGFloat) -> CGFloat {
        guard count > 1 else { return 0 }
        let cardWidth = cardHeight * 0.7
        let edge = degreesPerCard * Double(count - 1) / 2 * .pi / 180
        let endCards = cardWidth * CGFloat(cos(edge)) + cardHeight * CGFloat(sin(edge)) // half of each of the two
        return min(-cardWidth * 0.46, (availableWidth - endCards) / CGFloat(count - 1) - cardWidth)
    }
}

/// A card travelling between two anchors in the top overlay layer.
struct CribbageFlyingCard: Identifiable {
    let id: Int
    let card: Card
    let backName: String? // nil = the local player's own deck
    var center: CGPoint
    var angle: Angle
    var height: CGFloat
    var flip: Double      // 0 face up, 180 face down
    var shadow: CGFloat = 8 // in the air; it comes down with the card to what the card has where it lies
}

/// What a card on the count scored, floating over it, or what a seat says ("Go", "Last card for 1") in a bubble that
/// points at its hand.
struct CribbageCallout: Identifiable {
    enum Kind: Equatable {
        case score               // centred on its anchor, and rises from it
        case speech(seat: Int)   // hangs from the hand of a seat across the table, or stands on the viewer's
    }

    let id: Int
    let lines: [String]
    let anchor: CGPoint          // for speech, the tip of the bubble
    var kind: Kind = .score
    var pointsUp = false         // at a hand over the bubble
    var scores = true            // points have a gold rim, a mere "Go" has none
    var hasRisen: Bool = false
}

/// The dark pill of a callout. In speech it has a tail toward the hand it comes from, wherever the table's edge has
/// pushed the pill itself.
struct CribbageCalloutLine: View {
    let text: String
    let callout: CribbageCallout

    private var isSpeech: Bool { callout.kind != .score }
    private var fill: Color { isSpeech ? Color(white: 0.12) : .black.opacity(0.85) } //dark enough to be read over a court card

    var body: some View {
        Text(verbatim: text)
            .font(isSpeech ? .system(.title3, design: .rounded, weight: .heavy) : .headline.weight(.heavy))
            .foregroundStyle(.white)
            .lineLimit(1)
            .minimumScaleFactor(0.7) //only a line wider than the whole table shrinks
            .padding(.horizontal, isSpeech ? 14 : 12)
            .padding(.vertical, 5)
            .background(
                GeometryReader { geo in
                    let shape = CribbageBubble(tailX: isSpeech ? geo.size.width / 2 + callout.anchor.x - geo.frame(in: .named(CribbageSpace.name)).midX : nil, pointsUp: callout.pointsUp)
                    shape.fill(fill)
                        .overlay(shape.stroke(Color.winYellow.opacity(callout.scores ? 0.7 : 0), lineWidth: 1))
                        .shadow(color: .black.opacity(isSpeech ? 0.35 : 0), radius: 4, y: 1)
                }
            )
            .padding(callout.pointsUp ? .top : .bottom, isSpeech ? CribbageBubble.tailHeight : 0)
    }
}

/// A capsule with, optionally, a tail outside its frame.
struct CribbageBubble: Shape {
    static let tailHeight: CGFloat = 7
    let tailX: CGFloat?
    let pointsUp: Bool

    func path(in rect: CGRect) -> Path {
        let capsule = Path(roundedRect: rect, cornerRadius: rect.height / 2)
        guard let tailX else { return capsule }
        let reach = rect.height / 2 + 2 //the tail stays off the round ends
        let x = min(max(rect.minX + tailX, rect.minX + reach), max(rect.maxX - reach, rect.minX + reach))
        let base = pointsUp ? rect.minY + 2 : rect.maxY - 2
        var tail = Path()
        tail.move(to: CGPoint(x: x - 8, y: base))
        tail.addLine(to: CGPoint(x: x, y: pointsUp ? rect.minY - Self.tailHeight : rect.maxY + Self.tailHeight))
        tail.addLine(to: CGPoint(x: x + 8, y: base))
        tail.closeSubpath()
        return capsule.union(tail)
    }
}

/// Puts a callout with its `edge` on its anchor, moved in from the table's sides as far as it takes for all of it to
/// stay on screen: the longest translations are wider than the space beside the starter or an outer seat.
struct CribbageCalloutPlacement: Layout {
    let anchor: CGPoint
    var edge: UnitPoint = .center
    var margin: CGFloat = 8

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        proposal.replacingUnspecifiedDimensions()
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        guard let callout = subviews.first else { return }
        let room = ProposedViewSize(width: max(bounds.width - margin * 2, 0), height: nil)
        let halfWidth = callout.sizeThatFits(room).width / 2
        let x = min(max(anchor.x, margin + halfWidth), max(bounds.width - margin - halfWidth, margin + halfWidth))
        callout.place(at: CGPoint(x: bounds.minX + x, y: bounds.minY + anchor.y), anchor: edge, proposal: room)
    }
}

/// Who the table is waiting for, where the Crib and Play buttons are on the viewer's own turn, and in their shape. The
/// dots come one by one and the pill breathes, as `WaitingOverlayView` does in the other games.
struct CribbageWaitingPill: View {
    let words: String
    var joined: Text? = nil // in the lobby, how many have

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private var motionSpeed: Double { reduceMotion ? 0.66 : 1.0 } //animations should run at 2/3 speed when "Reduce Motion" is enabled
    @State private var isBright = false
    @State private var dotCount = 0
    private let timer = Timer.publish(every: 0.5, on: .main, in: .common).autoconnect()

    /// All three dots are always there, some of them unseen, so the words never move.
    private var line: AttributedString {
        var hidden = AttributedString(String(repeating: ".", count: 3 - dotCount))
        hidden.foregroundColor = .clear
        return AttributedString(words + String(repeating: ".", count: dotCount)) + hidden
    }

    var body: some View {
        VStack(spacing: 2) {
            Text(line)
                .font(.title3.weight(.semibold))
                .lineLimit(2) //the second is only for larger text
            joined?
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.white.opacity(0.85))
                .lineLimit(1)
        }
        .minimumScaleFactor(0.5)
        .foregroundStyle(.white)
        .multilineTextAlignment(.center)
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
        .environment(\.layoutDirection, .ofAppLanguage) //the dots grow at the end of the words
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .frame(minHeight: 44)
        .fixedSize(horizontal: false, vertical: true) //it may be taller than its place, and grows up into the gap
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(Color(white: 0.15))
                .shadow(radius: 6)
                .opacity(isBright ? 0.8 : 0.6)
        )
        .accessibilityElement(children: .combine)
        .onAppear {
            withAnimation(.easeInOut(duration: 1).repeatForever(autoreverses: true).speed(motionSpeed)) { isBright = true }
        }
        .onReceive(timer) { _ in dotCount = (dotCount + 1) % 4 }
    }
}

/// Where the table leaves room for the Crib and Play buttons and the waiting pill (`CribbageGameView.actionRow`).
struct CribbageActionSlotKey: PreferenceKey {
    static let defaultValue: Anchor<CGRect>? = nil
    static func reduce(value: inout Anchor<CGRect>?, nextValue: () -> Anchor<CGRect>?) { value = value ?? nextValue() }
}

/// Newly dealt cards grow into place one after another instead of popping in.
/// `isDealing: false` is for a card that reaches a hand some other way (drawn, picked up, passed): its flight has
/// already brought it there, and growing it in afterwards would make it blink.
struct CribbageDealEntrance: ViewModifier {
    let index: Int
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private var motionSpeed: Double { reduceMotion ? 0.66 : 1.0 } //animations should run at 2/3 speed when "Reduce Motion" is enabled
    @State private var hasEntered: Bool

    init(index: Int, isDealing: Bool = true) {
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

/// Each team's colour and peg glyph, counted clockwise from the viewer's team. The glyphs keep seats apart without
/// colour, and the colours stay distinct in grayscale against the felt (SPEC A19).
enum CribbageSeatStyle {
    static func color(forRelativeTeam team: Int) -> Color {
        switch team {
        case 0:  return Color(red: 0.45, green: 0.72, blue: 1.0) // light blue
        case 1:  return Color(red: 0.9, green: 0.24, blue: 0.2)  // dark-ish red
        default: return Color(red: 0.98, green: 0.82, blue: 0.32) // gold
        }
    }

    static func glyph(forRelativeTeam team: Int) -> String {
        switch team {
        case 0:  return "circle.fill"
        case 1:  return "square.fill"
        default: return "triangle.fill"
        }
    }
}

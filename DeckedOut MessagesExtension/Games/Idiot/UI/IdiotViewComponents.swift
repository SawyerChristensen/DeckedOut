//
//  IdiotViewComponents.swift
//  DeckedOut
//
//  Created by Sawyer Christensen on 9/25/26.
//

import SwiftUI

/// The coordinate space the Idiot table measures its card positions in, shared by every view that reports an anchor
/// and by the layer the flying cards are drawn in.
enum IdiotSpace {
    static let name = "idiotTable"
}

/// Where a card is drawn: its visual centre, rotation and height, in the `idiotTable` space.
struct IdiotCardAnchor: Equatable {
    var center: CGPoint
    var angle: Angle = .zero
    var height: CGFloat
}

/// Where the game view looks up a card's or marker's position (SPEC §5.3).
enum IdiotFrameSlot: Hashable {
    case playerCard(Int)                          // hand card, keyed by card.id, so sorting never retargets a flight
    case playerUp(Int)                             // the viewer's own face-up cards, keyed by card.id
    case playerBlind(Int)                          // the viewer's own face-down slots, 0...2
    case opponentSlot(seat: Int, index: Int)       // a face-down hand fan's slot
    case opponentUp(seat: Int, index: Int)         // an opponent's face-up cards
    case opponentBlind(seat: Int, index: Int)      // an opponent's face-down slots, 0...2
    case pile, stock
    case centre, openFelt                          // the stock and pile together, and the felt under them: where the waiting pill goes
}

extension View {
    /// Reports this view's centre, shifted by a visual offset its layout frame doesn't include, in the `idiotTable` space.
    func reportsIdiotAnchor(offset: CGSize = .zero, angle: Angle = .zero, height: CGFloat, _ report: @escaping (IdiotCardAnchor) -> Void) -> some View {
        background(
            GeometryReader { geo in
                let frame = geo.frame(in: .named(IdiotSpace.name))
                let anchor = IdiotCardAnchor(center: CGPoint(x: frame.midX + offset.width, y: frame.midY + offset.height), angle: angle, height: height)
                Color.clear
                    .onAppear { report(anchor) }
                    .onChange(of: anchor) { _, newAnchor in report(newAnchor) }
            }
        )
    }
}

extension View {
    /// The ring round the seat the table waits on: round all of its cards, a little below the lowest of them.
    func idiotTurnRing(isOn: Bool) -> some View {
        overlay {
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .stroke(Color.white.opacity(isOn ? 0.55 : 0), lineWidth: 1.5)
                .padding(.bottom, -IdiotTableLayout.ringDrop)
        }
    }
}

/// What answers a tap on a card: the card, and as much of the empty room round it as nothing else needs.
struct IdiotCardTapShape: Shape {
    var aside: CGFloat = 0 // on either side
    var above: CGFloat = 0

    func path(in rect: CGRect) -> Path {
        Path(CGRect(x: rect.minX - aside, y: rect.minY - above, width: rect.width + 2 * aside, height: rect.height + above))
    }
}

/// The deal: a card grows into place, one after another. Only the cards a hand holds when it first appears are
/// dealt in; a card that arrives later lands as a flight, and fading it in afterwards would make it blink.
struct IdiotDealEntrance: ViewModifier {
    let order: Int
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private var motionSpeed: Double { reduceMotion ? 0.66 : 1.0 } //animations should run at 2/3 speed when "Reduce Motion" is enabled
    @State private var hasEntered: Bool

    init(order: Int, isDealing: Bool) {
        self.order = order
        _hasEntered = State(initialValue: !isDealing)
    }

    func body(content: Content) -> some View {
        content
            .scaleEffect(hasEntered ? 1 : 0.6)
            .opacity(hasEntered ? 1 : 0)
            .onAppear {
                guard !hasEntered else { return }
                // A big hand comes in as quickly as a small one: the wait per card is capped.
                withAnimation(.spring(response: 0.45, dampingFraction: 0.75).delay(Double(min(order, 8)) * 0.06).speed(motionSpeed)) {
                    hasEntered = true
                }
            }
    }
}

/// Up to 5 seats' colours and glyphs, counted clockwise from the viewer (0 = the viewer). Nobody is partnered, so
/// every seat gets its own. The glyphs keep seats apart without colour, and the colours stay distinct in grayscale
/// against the felt.
enum IdiotSeatStyle {
    static func color(forRelativeSeat relative: Int) -> Color {
        switch relative {
        case 0:  return Color(red: 0.9, green: 0.24, blue: 0.2)   // dark-ish red
        case 1:  return Color(red: 0.45, green: 0.72, blue: 1.0)  // light blue
        case 2:  return Color(red: 0.98, green: 0.82, blue: 0.32) // gold
        case 3:  return Color(red: 0.42, green: 0.82, blue: 0.5)  // green
        default: return Color(red: 0.72, green: 0.5, blue: 0.95)  // purple
        }
    }

    static func glyph(forRelativeSeat relative: Int) -> String {
        switch relative {
        case 0:  return "circle.fill"
        case 1:  return "square.fill"
        case 2:  return "triangle.fill"
        case 3:  return "diamond.fill"
        default: return "pentagon.fill"
        }
    }
}

/// A card travelling between two anchors in the top overlay layer.
struct IdiotFlyingCard: Identifiable {
    let id: Int
    let card: Card
    var backName: String? // nil = the local player's own deck
    var center: CGPoint
    var angle: Angle
    var height: CGFloat
    var flip: Double      // 0 face up, 180 face down
    var opacity: Double = 1
    var redFlash: Double = 0 // an illegal blind card flashes red
    var isDown = true    // false: another seat's card for the pile, in its owner's deck until it's there
}

/// Transient look of the pile while `.reset`/`.burned` play (SPEC §5.3): a pulse, then a glow and a poof.
struct IdiotPileEffect: Equatable {
    var scale: CGFloat = 1
    var glow: Double = 0
    var opacity: Double = 1
}

/// The "Place 1" capsule a seat gets once it's out (SPEC §5.3's `.finished`), where its hand was. It pops in with
/// whatever animation the step commit carries.
struct IdiotPlaceBadge: View {
    let place: String
    var size: Font.TextStyle = .caption2

    var body: some View {
        Text(verbatim: place)
            .font(.system(size, weight: .bold))
            .foregroundStyle(.black)
            .lineLimit(1)
            .minimumScaleFactor(0.6)
            .padding(.horizontal, size == .caption2 ? 5 : 10)
            .padding(.vertical, size == .caption2 ? 1 : 3)
            .background(Capsule().fill(Color.winYellow))
            .transition(.scale(scale: 0.3).combined(with: .opacity))
    }
}

/// A small dark capsule holding a count, over the stock, the pile or a fan that holds more than it shows.
struct IdiotCountBadge: View {
    let text: String

    var body: some View {
        Text(verbatim: text)
            .font(.caption2.weight(.bold))
            .monospacedDigit()
            .foregroundStyle(.white.opacity(0.95))
            .lineLimit(1)
            .padding(.horizontal, 5)
            .padding(.vertical, 1)
            .background(Capsule().fill(.black.opacity(0.55)))
    }
}

/// A seat's name with its colour glyph, heavier while the table waits on that seat.
struct IdiotSeatNameRow: View {
    let name: String
    let relativeSeat: Int
    var isToAct: Bool = false
    var lines: Int = 1

    var body: some View {
        HStack(spacing: 4) {
            Image(systemName: IdiotSeatStyle.glyph(forRelativeSeat: relativeSeat))
                .foregroundStyle(IdiotSeatStyle.color(forRelativeSeat: relativeSeat))
            Text(verbatim: name)
                .lineLimit(lines)
                .multilineTextAlignment(.center)
                .minimumScaleFactor(0.4) // it stays whole: cut short, "Right Opponent" could be either neighbour
                .fixedSize(horizontal: false, vertical: true) // only a want of width makes it smaller, so the names on both sides match
        }
        .font(.caption2.weight(isToAct ? .heavy : .semibold))
        .foregroundStyle(.white.opacity(isToAct ? 1 : 0.9))
    }
}

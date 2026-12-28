//
//  WhotViewComponents.swift
//  DeckedOut
//
//  Created by Sawyer Christensen on 9/29/26.
//

import SwiftUI

/// Where the game view looks up a card's position for a flight. Anchors are `CribbageCardAnchor`s in the
/// `CribbageSpace` coordinate space, reported through `reportsCribbageAnchor`.
enum WhotFrameSlot: Hashable {
    case handCard(Int)                       // viewer's hand card, keyed by card.id, so sorting never retargets a flight
    case discardTop                          // the pile's single face-up top card
    case stock
    case opponentSlot(seat: Int, index: Int) // a face-down hand fan's slot
}

/// The empty felt under the pile: the gap itself and, while the lobby fills, the two rows under it. The waiting pill
/// is centred in all of it together.
struct WhotOpenFeltKey: PreferenceKey {
    static var defaultValue: [Anchor<CGRect>] { [] }
    static func reduce(value: inout [Anchor<CGRect>], nextValue: () -> [Anchor<CGRect>]) { value += nextValue() }
}

/// One card mid-flight in the game view's overlay layer. It flips between a themed back and `WhotCardFaceView`'s
/// drawn front the same way `CardView`'s `rotation` does (see `FlipOpacity`), since there's no shared `CardView`
/// for a `WhotCard`.
struct WhotFlyingCard: Identifiable {
    let id: Int
    let card: WhotCard
    let backName: String?     // nil for the viewer's own card (uses the equipped theme directly)
    var center: CGPoint
    var angle: Angle
    var height: CGFloat
    var flip: Double          // 0 = face up, 180 = face down
    var opacity: Double = 1
}

/// The brief brightening of the market as the played cards are turned over into it. The pile only ever draws its
/// top card, so there are no cards to fly back.
struct WhotStockEffect: Equatable {
    var glow: Double = 0
}

/// The deal: a card grows into place, one after another. Only the cards a hand holds when it first appears are
/// dealt in. A card that arrives later lands as a flight, and fading it in after the flight has gone would make
/// it blink.
struct WhotDealEntrance: ViewModifier {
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

extension WhotManager {
    /// A seat's card back, as a name this build has art for: a player on a newer version can have one it lacks,
    /// which would otherwise draw as nothing.
    func backName(forSeat seat: Int) -> String {
        CurrentTheme.existingBackName(cardBack(forSeat: seat))
    }
}

/// A small dark pill for a number or a word laid over cards: how many a hand holds, how many the market does.
struct WhotBadge: View {
    let text: String
    var fill: Color = .black.opacity(0.5)
    var foreground: Color = .white

    var body: some View {
        Text(verbatim: text)
            .font(.caption2.weight(.bold))
            .monospacedDigit()
            .lineLimit(1)
            .minimumScaleFactor(0.6)
            .foregroundStyle(foreground)
            .padding(.horizontal, 6)
            .padding(.vertical, 1.5)
            .background(Capsule().fill(fill))
    }
}

/// The finished game for someone who watched it without a seat: who won, and the hands' totals when it was
/// settled on the count. They neither won nor lost, so there is no trophy. It closes the way the players' result
/// card does (the X, a tap off the card, VoiceOver's scrub), to leave the finished table to look at.
struct WhotResultView: View {
    let headline: String?
    let lines: [String]

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private var motionSpeed: Double { reduceMotion ? 0.66 : 1.0 } //animations should run at 2/3 speed when "Reduce Motion" is enabled
    @State private var isDismissed = false

    var body: some View {
        if !isDismissed {
            ZStack {
                Color.clear
                    .contentShape(Rectangle())
                    .ignoresSafeArea()
                    .onTapGesture { dismiss() }
                    .accessibilityHidden(true) // VoiceOver has the close button and the scrub instead

                card
                    .clearOfCrease(in: .top, besidePanel: true)
            }
            .environment(\.layoutDirection, .ofAppLanguage) // the table under it is laid out left to right in every language; the result is read
            .accessibilityElement(children: .contain)
            .accessibilityAddTraits(.isModal)
            .transition(.opacity)
        }
    }

    private var card: some View {
        VStack(spacing: 6) {
            Text(verbatim: WhotManager.gameOverText)
                .font(.title2.weight(.heavy))
            if let headline {
                Text(verbatim: headline)
                    .font(.headline)
            }
            if !lines.isEmpty {
                VStack(spacing: 2) {
                    ForEach(Array(lines.enumerated()), id: \.offset) { _, line in
                        Text(verbatim: line)
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.white.opacity(0.9))
                            .minimumScaleFactor(0.6)
                    }
                }
                .padding(.top, 4)
            }
        }
        .foregroundStyle(.white)
        .multilineTextAlignment(.center)
        .accessibilityElement(children: .combine)
        .accessibilityAction(.escape) { dismiss() }
        .padding(.horizontal, 40) // the close button's corner stays clear of the words
        .padding(.vertical, 24)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .stroke(Color.white.opacity(0.18), lineWidth: 1)
        )
        .overlay(alignment: .topTrailing) { closeButton }
        .shadow(color: .black.opacity(0.35), radius: 20, y: 8)
        .environment(\.colorScheme, .dark)
        .padding(.horizontal, 16)
    }

    private var closeButton: some View {
        Button(action: dismiss) {
            Image(systemName: "xmark.circle.fill")
                .font(.system(size: 26))
                .symbolRenderingMode(.hierarchical)
                .foregroundStyle(.white.opacity(0.7))
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text("Close", comment: "VoiceOver accessibility label for the rules window close button"))
    }

    private func dismiss() {
        withAnimation(.easeOut(duration: 0.3).speed(motionSpeed)) { isDismissed = true }
    }
}

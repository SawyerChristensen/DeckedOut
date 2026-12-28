//
//  TranscriptDeal.swift
//  DeckedOut
//
//  A bubble's hand is dealt into it a moment after the bubble appears: a card at a time, from below the middle of the
//  bubble to where it lies, with no overshoot. What the hand does by itself (turning over, spelling a name) waits until
//  the last card is down. With Reduce Motion on, and in a `BubblePicture`, the cards are simply there.
//

import SwiftUI

enum TranscriptDeal {
    /// Once the bubble can be seen. A bubble that has just been sent is up and running for as much as a second before
    /// that: until its flight into the conversation is over, Messages shows a picture of it instead, and nothing tells
    /// the bubble when the picture goes.
    static let delay = 1.0
    /// One card's flight.
    static let flight = 0.45
    /// How far under its place a card sets out: below the foot of the tallest bubble.
    static let drop: CGFloat = 320

    /// Between one card and the next. A long hand is dealt quicker, to take no longer than a short one of seven.
    static func stagger(_ count: Int) -> Double { min(0.12, 0.72 / Double(max(count - 1, 1))) }

    /// From the first card setting out to the last one landing.
    static func duration(_ count: Int) -> Double { flight + stagger(count) * Double(max(count - 1, 0)) }

    /// Returns once the last card is down.
    @MainActor static func deal(_ isDealt: Binding<Bool>, count: Int) async throws {
        guard !isDealt.wrappedValue else { return }
        if UIAccessibility.isReduceMotionEnabled { //the cards are there already, and so is what goes with them
            isDealt.wrappedValue = true
            return
        }
        try await Task.sleep(for: .seconds(delay))
        isDealt.wrappedValue = true
        try await Task.sleep(for: .seconds(duration(count)))
    }
}

private struct DealtIn: ViewModifier {
    let isDealt: Bool
    let index: Int
    let count: Int
    let fromMiddle: CGFloat
    let lean: Double

    @Environment(\.isBubblePicture) private var isBubblePicture
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var isDown: Bool { isDealt || isBubblePicture || reduceMotion }

    func body(content: Content) -> some View {
        content
            .rotationEffect(.degrees(isDown ? 0 : -lean)) //it leaves the deck upright, and turns into its place in the fan
            .offset(x: isDown ? 0 : -fromMiddle, y: isDown ? 0 : TranscriptDeal.drop)
            .animation(
                .timingCurve(0.2, 0.7, 0.3, 1, duration: TranscriptDeal.flight) //comes to rest without passing its place
                .delay(Double(index) * TranscriptDeal.stagger(count)),
                value: isDealt
            )
    }
}

extension View {
    /// Goes on each card of a transcript hand, after its own turn and offset. `fromMiddle` is how far to the trailing
    /// side of the hand's middle the card lies, and `lean` how far it's turned in the fan.
    func dealtIn(_ isDealt: Bool, index: Int, count: Int, fromMiddle: CGFloat, lean: Double = 0) -> some View {
        modifier(DealtIn(isDealt: isDealt, index: index, count: count, fromMiddle: fromMiddle, lean: lean))
    }

    /// Goes on the hand. Deals its `count` cards, and then, for a hand that goes on moving, calls `perform` after
    /// `pause` seconds and every `period` seconds from then on, for as long as the bubble is up.
    func dealsIn(_ isDealt: Binding<Bool>, count: Int, pause: Double = 0, every period: Double? = nil,
                 perform: @escaping @MainActor () -> Void = {}) -> some View {
        task {
            do {
                try await TranscriptDeal.deal(isDealt, count: count)
                guard let period else { return }
                try await Task.sleep(for: .seconds(pause))
                while true {
                    perform()
                    try await Task.sleep(for: .seconds(period))
                }
            } catch {} //the bubble is gone
        }
    }
}

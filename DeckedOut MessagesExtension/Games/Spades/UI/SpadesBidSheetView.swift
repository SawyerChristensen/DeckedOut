//
//  SpadesBidSheetView.swift
//  DeckedOut
//
//  Created by Sawyer Christensen on 9/20/26.
//

import SwiftUI

/// The bid picker that takes the utility row's place during `.biddingPhase`: a strip of Nil and 1-13, then a confirm button that stays dim until one is picked.
struct SpadesBidSheetView: View {
    @EnvironmentObject var game: SpadesManager
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private var motionSpeed: Double { reduceMotion ? 0.66 : 1.0 } //animations should run at 2/3 speed when "Reduce Motion" is enabled
    @ScaledMetric(relativeTo: .headline) private var chipHeight: CGFloat = 36

    private let options: [SpadesBid] = [.nilBid] + (1...13).map { SpadesBid.tricks($0) }

    var body: some View {
        HStack(spacing: 8) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(options.indices, id: \.self) { chip(options[$0]) }
                }
                .padding(.horizontal, 2)
            }
            confirmButton
        }
    }

    private func chip(_ bid: SpadesBid) -> some View {
        let isSelected = game.pendingBid == bid
        return Button(action: { game.selectPendingBid(bid) }) {
            chipLabel(bid)
                .font(.headline)
                .fontWeight(.semibold)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .foregroundStyle(.white.opacity(isSelected ? 1.0 : 0.75))
                .padding(.horizontal, 10)
                .frame(minWidth: chipHeight, minHeight: chipHeight)
                .background(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(.ultraThinMaterial)
                        .overlay {
                            if isSelected {
                                RoundedRectangle(cornerRadius: 12, style: .continuous)
                                    .fill(Color.green.opacity(0.35))
                            }
                        }
                )
        }
        .buttonStyle(.plain)
        .animation(.easeInOut(duration: 0.15).speed(motionSpeed), value: isSelected)
        .accessibilityLabel(bidAccessibilityLabel(bid))
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    @ViewBuilder
    private func chipLabel(_ bid: SpadesBid) -> some View {
        switch bid {
        case .nilBid:        Text("Nil", comment: "Spades: a bid to take no tricks at all")
        case .tricks(let n): Text(verbatim: "\(n)")
        }
    }

    private func bidAccessibilityLabel(_ bid: SpadesBid) -> Text {
        switch bid {
        case .nilBid:        return Text("Nil", comment: "Spades: a bid to take no tricks at all")
        case .tricks(let n): return Text("Bid \(n)", comment: "Spades label for what a seat bid this hand. %lld is the number of tricks, 1 to 13")
        }
    }

    private var confirmButton: some View {
        let canConfirm = game.pendingBid != nil
        return Button(action: game.confirmBid) {
            HStack(spacing: 6) {
                Image(systemName: "checkmark")
                    .font(.headline)
                Text("Bid", comment: "Spades button that confirms the selected bid")
                    .font(.headline)
                    .fontWeight(.semibold)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            .foregroundStyle(.white.opacity(canConfirm ? 1.0 : 0.5))
            .padding(.horizontal, 12)
            .frame(minHeight: chipHeight)
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(.ultraThinMaterial)
                    .opacity(canConfirm ? 1 : 0.6)
                    .overlay {
                        if canConfirm {
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .fill(Color.green.opacity(0.35))
                        }
                    }
            )
        }
        .buttonStyle(.plain)
        .animation(.easeInOut(duration: 0.2).speed(motionSpeed), value: canConfirm)
        .accessibilityLabel(Text("Bid", comment: "Spades button that confirms the selected bid"))
        .accessibilityHint(Text("Confirms your bid.", comment: "Spades VoiceOver hint for the confirm bid button"))
        .accessibilityInputLabels([
            Text("Bid", comment: "Spades Voice Control input label"),
            Text("Confirm", comment: "Spades Voice Control input label"),
            Text("Confirm bid", comment: "Spades Voice Control input label")
        ])
    }
}

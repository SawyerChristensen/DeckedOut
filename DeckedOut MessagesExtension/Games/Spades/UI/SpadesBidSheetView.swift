//
//  SpadesBidSheetView.swift
//  DeckedOut
//
//  Created by Sawyer Christensen on 9/20/26.
//

import SwiftUI

/// The bid picker, shown over the empty trick while it is the player's bid: every bid at once in two rows
/// (Nil and 1-6, then 7-13), and a confirm button that names the bid picked. The hand stays in view under it.
struct SpadesBidSheetView: View {
    @EnvironmentObject var game: SpadesManager
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private var motionSpeed: Double { reduceMotion ? 0.66 : 1.0 } //animations should run at 2/3 speed when "Reduce Motion" is enabled

    let chipHeight: CGFloat

    private static let columns = 7
    private static let spacing: CGFloat = 6
    private static let tapMargin = spacing / 2 //neighbours split the gap between them: seven chips to a row are a little under 44 pt wide on a small phone
    private var rows: [[SpadesBid]] {
        let options = SpadesManager.bidOptions
        return stride(from: 0, to: options.count, by: Self.columns).map { Array(options[$0..<min($0 + Self.columns, options.count)]) }
    }

    var body: some View {
        VStack(spacing: Self.spacing) {
            ForEach(Array(rows.enumerated()), id: \.offset) { _, row in
                HStack(spacing: Self.spacing) {
                    ForEach(Array(row.enumerated()), id: \.offset) { _, bid in chip(bid) }
                }
            }
            confirmButton
        }
        .padding(10)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .stroke(Color.white.opacity(0.18), lineWidth: 1)
        )
        .shadow(color: .black.opacity(0.3), radius: 14, y: 6)
        .environment(\.colorScheme, .dark)
        .dynamicTypeSize(...DynamicTypeSize.accessibility1) //the chips share one row's width: past this the numbers no longer fit them
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text("Bid", comment: "Spades button that confirms the selected bid"))
    }

    private func chip(_ bid: SpadesBid) -> some View {
        let isSelected = game.pendingBid == bid
        return Button(action: { game.selectPendingBid(bid) }) {
            chipLabel(bid)
                .font(.headline)
                .fontWeight(.semibold)
                .lineLimit(1)
                .minimumScaleFactor(0.5)
                .foregroundStyle(.white.opacity(isSelected ? 1.0 : 0.8))
                .padding(.horizontal, 2)
                .frame(maxWidth: .infinity, minHeight: chipHeight, maxHeight: chipHeight)
                .background(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(isSelected ? Color.green.opacity(0.55) : Color.white.opacity(0.14))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .stroke(Color.white.opacity(isSelected ? 0.9 : 0), lineWidth: 1.5) //the choice reads without colour too
                )
                .padding(Self.tapMargin)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .padding(-Self.tapMargin)
        .animation(.easeInOut(duration: 0.15).speed(motionSpeed), value: isSelected)
        // Read as it is drawn, "4" or "Nil": the button under the chips is the one that says "Bid 4", and sends it.
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    @ViewBuilder
    private func chipLabel(_ bid: SpadesBid) -> some View {
        switch bid {
        case .nilBid:        Text("Nil", comment: "Spades: a bid to take no tricks at all")
        case .tricks(let n): Text(verbatim: n.formatted())
        }
    }

    private var confirmButton: some View {
        let canConfirm = game.pendingBid != nil
        return Button(action: game.confirmBid) {
            HStack(spacing: 6) {
                Image(systemName: "checkmark")
                    .font(.headline)
                Text(verbatim: confirmTitle)
                    .font(.headline)
                    .fontWeight(.semibold)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
            }
            .foregroundStyle(.white.opacity(canConfirm ? 1.0 : 0.5))
            .padding(.horizontal, 12)
            .frame(maxWidth: .infinity, minHeight: chipHeight, maxHeight: chipHeight)
            .background(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(canConfirm ? Color.green.opacity(0.55) : Color.white.opacity(0.1))
            )
            .padding(Self.tapMargin)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .padding(-Self.tapMargin)
        .disabled(!canConfirm)
        .animation(.easeInOut(duration: 0.2).speed(motionSpeed), value: canConfirm)
        .accessibilityLabel(Text(verbatim: confirmTitle))
        .accessibilityHint(Text("Confirms your bid.", comment: "Spades VoiceOver hint for the confirm bid button"))
        .accessibilityInputLabels([
            Text("Bid", comment: "Spades Voice Control input label"),
            Text("Confirm", comment: "Spades Voice Control input label"),
            Text("Confirm bid", comment: "Spades Voice Control input label")
        ])
    }

    /// "Bid", then the bid it will send once one is picked: "Bid 4", "Bid Nil".
    private var confirmTitle: String {
        game.pendingBid.flatMap { game.moveSummary(for: [.bid($0)]) }
            ?? String(localized: "Bid", comment: "Spades button that confirms the selected bid")
    }
}

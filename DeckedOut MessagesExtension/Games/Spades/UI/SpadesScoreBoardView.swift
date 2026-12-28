//
//  SpadesScoreBoardView.swift
//  DeckedOut
//
//  Created by Sawyer Christensen on 9/20/26.
//

import SwiftUI

/// Two lanes to 500, the viewer's team first: a numeric score, a tricks-vs-bid readout and a bag badge (SPEC §5.1).
struct SpadesScoreBoardView: View {
    struct Lane: Identifiable, Equatable {
        let id: Int            // team index relative to the viewer: drives colour and glyph
        let label: String
        let score: Int
        let bags: Int
        let tricksLine: String?   // nil outside the play
        let tricksSpoken: String? // the same for VoiceOver
        let hasWon: Bool          // the finished game's winners
    }

    let lanes: [Lane]
    var result: String? = nil // who won, once the game is over: the crown on a lane, in words for VoiceOver
    let onAnchor: (SpadesFrameSlot, CribbageCardAnchor) -> Void

    @ScaledMetric(relativeTo: .caption) private var laneHeight: CGFloat = 20
    static let laneHeightLimit: CGFloat = 30 // the game view's layout sums count on it

    var body: some View {
        VStack(spacing: 5) {
            ForEach(lanes) { lane in
                SpadesScoreLane(lane: lane, height: min(laneHeight, Self.laneHeightLimit), onAnchor: onAnchor)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 7)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(Color.black.opacity(0.28))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .stroke(Color.white.opacity(0.12), lineWidth: 1)
        )
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("Score", comment: "Spades VoiceOver label for the score board"))
        .accessibilityValue(Text(verbatim: (lanes.map { lane in
            let bags = String(localized: "Bags: \(lane.bags)", comment: "Spades VoiceOver: how many sandbags a team is carrying")
            let parts = [lane.score.formatted(), lane.tricksSpoken, bags].compactMap { $0 }
            return SpadesManager.labeled(lane.label, parts.formatted(.list(type: .and, width: .narrow)))
        } + (result.map { [$0] } ?? [])).joined(separator: ". ")))
        .accessibilityAddTraits(.updatesFrequently)
    }
}

private struct SpadesScoreLane: View {
    let lane: SpadesScoreBoardView.Lane
    let height: CGFloat
    let onAnchor: (SpadesFrameSlot, CribbageCardAnchor) -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private var motionSpeed: Double { reduceMotion ? 0.66 : 1.0 } //animations should run at 2/3 speed when "Reduce Motion" is enabled
    @State private var gain: Int? = nil
    @State private var gainToken = 0

    private var color: Color { CribbageSeatStyle.color(forRelativeTeam: lane.id) }
    private var glyph: String { CribbageSeatStyle.glyph(forRelativeTeam: lane.id) }

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: glyph)
                .font(.system(size: height * 0.5, weight: .bold))
                .foregroundStyle(color)
                .reportsCribbageAnchor(height: height * 0.7) { onAnchor(.teamLane(relativeTeam: lane.id), $0) }
            Text(verbatim: lane.label)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
            if lane.hasWon {
                Image(systemName: "crown.fill") //the result, for everyone at the table and anyone watching
                    .font(.system(size: height * 0.55))
                    .foregroundStyle(Color.winYellow)
                    .transition(.scale(scale: 0.4).combined(with: .opacity))
            }
            Spacer(minLength: 2)
            if let tricksLine = lane.tricksLine {
                Text(verbatim: tricksLine)
                    .monospacedDigit()
                    .foregroundStyle(.white.opacity(0.75))
                    .lineLimit(1)
                    .minimumScaleFactor(0.5) //"11/10 + Nil" beside a long team name at the largest size: small, but whole
                    .transition(.opacity)
            }
            ZStack(alignment: .trailing) { //what the hand did to the score stands in for the bags a moment, in the lane it belongs to
                bagBadge
                    .opacity(gain == nil ? 1 : 0)
                if let gain {
                    Text(verbatim: SpadesManager.signed(gain))
                        .font(.caption.weight(.heavy))
                        .monospacedDigit()
                        .fixedSize()
                        .padding(.horizontal, 7)
                        .padding(.vertical, 1)
                        .background(Capsule().fill(gain > 0 ? .white.opacity(0.14) : SpadesStyle.lossCapsule))
                        .transition(.opacity)
                }
            }
            Text(verbatim: lane.score.formatted())
                .font(.callout.weight(.heavy))
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .frame(minWidth: 44, alignment: .trailing)
        }
        .font(.caption.weight(.semibold))
        .foregroundStyle(.white)
        .frame(height: height)
        .animation(.easeInOut(duration: 0.25).speed(motionSpeed), value: lane.tricksLine)
        .animation(.spring(response: 0.4, dampingFraction: 0.7).speed(motionSpeed), value: lane.hasWon)
        .onChange(of: lane.score) { oldScore, newScore in
            guard newScore != oldScore else { return }
            gainToken += 1
            let token = gainToken
            withAnimation(.easeOut(duration: 0.2).speed(motionSpeed)) {
                gain = newScore - oldScore
            }
            Task { @MainActor in
                try? await Task.sleep(nanoseconds: UInt64(1_600_000_000.0 / motionSpeed))
                if token == gainToken {
                    withAnimation(.easeIn(duration: 0.3).speed(motionSpeed)) { gain = nil }
                }
            }
        }
    }

    /// Sandbags carried toward the 10-bag penalty; it warms up as the penalty nears.
    private var bagBadge: some View {
        HStack(spacing: 2) {
            Image(systemName: "bag.fill")
            Text(verbatim: lane.bags.formatted())
                .monospacedDigit()
        }
        .font(.caption2.weight(.bold))
        .foregroundStyle(lane.bags >= 7 ? Color.winYellow : .white.opacity(0.6))
        .padding(.horizontal, 6)
        .padding(.vertical, 2)
        .background(Capsule().fill(Color.white.opacity(0.1)))
    }
}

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
        let tricksLine: String? // nil outside the play
    }

    let lanes: [Lane]
    let onAnchor: (SpadesFrameSlot, CribbageCardAnchor) -> Void

    @ScaledMetric(relativeTo: .caption) private var laneHeight: CGFloat = 20

    var body: some View {
        VStack(spacing: 5) {
            ForEach(lanes) { lane in
                SpadesScoreLane(lane: lane, height: min(laneHeight, 30), onAnchor: onAnchor)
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
        .accessibilityValue(Text(verbatim: lanes.map { lane in
            let bags = String(localized: "Bags: \(lane.bags)", comment: "Spades VoiceOver: how many sandbags a team is carrying")
            return SpadesManager.labeled(lane.label, "\(lane.score), \(bags)")
        }.joined(separator: ". ")))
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
            Spacer(minLength: 2)
            if let tricksLine = lane.tricksLine {
                Text(verbatim: tricksLine)
                    .monospacedDigit()
                    .foregroundStyle(.white.opacity(0.75))
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .transition(.opacity)
            }
            bagBadge
            ZStack(alignment: .trailing) {
                Text(verbatim: "\(lane.score)")
                    .font(.callout.weight(.heavy))
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                if let gain {
                    Text(verbatim: gain > 0 ? "+\(gain)" : "\(gain)")
                        .font(.system(size: height * 0.6, weight: .heavy, design: .rounded))
                        .foregroundStyle(gain > 0 ? color : Color.lossRed)
                        .shadow(color: .black.opacity(0.6), radius: 1)
                        .fixedSize()
                        .offset(y: -height * 0.85)
                        .transition(.opacity)
                }
            }
            .frame(minWidth: 44, alignment: .trailing)
        }
        .font(.caption.weight(.semibold))
        .foregroundStyle(.white)
        .frame(height: height)
        .animation(.easeInOut(duration: 0.25).speed(motionSpeed), value: lane.tricksLine)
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
            Text(verbatim: "\(lane.bags)")
                .monospacedDigit()
        }
        .font(.caption2.weight(.bold))
        .foregroundStyle(lane.bags >= 7 ? Color.winYellow : .white.opacity(0.6))
        .padding(.horizontal, 6)
        .padding(.vertical, 2)
        .background(Capsule().fill(Color.white.opacity(0.1)))
    }
}

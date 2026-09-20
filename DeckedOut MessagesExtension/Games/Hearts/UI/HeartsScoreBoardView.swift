//
//  HeartsScoreBoardView.swift
//  DeckedOut
//
//  Created by Sawyer Christensen on 9/20/26.
//

import SwiftUI

/// Four lanes toward 100, the viewer first: a numeric score over a progress fill, and the points captured this hand (SPEC §5.1).
/// The lowest score is the one winning, so it gets the highlight.
struct HeartsScoreBoardView: View {
    struct Lane: Identifiable, Equatable {
        let id: Int          // seat relative to the viewer: drives colour and glyph
        let seat: Int
        let label: String
        let score: Int
        let handPoints: Int
        let isLowest: Bool
    }

    let lanes: [Lane]
    let onAnchor: (HeartsFrameSlot, CribbageCardAnchor) -> Void

    @ScaledMetric(relativeTo: .caption) private var laneHeight: CGFloat = 20

    var body: some View {
        VStack(spacing: 4) {
            ForEach(lanes) { lane in
                HeartsScoreLane(lane: lane, height: min(laneHeight, 30), onAnchor: onAnchor)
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
        .accessibilityLabel(Text("Score", comment: "Hearts VoiceOver label for the score board"))
        .accessibilityValue(Text(verbatim: lanes.map { lane in
            HeartsManager.labeled(lane.label, "\(lane.score), \(HeartsManager.pointsThisHand(lane.handPoints))")
        }.joined(separator: ". ")))
        .accessibilityAddTraits(.updatesFrequently)
    }
}

private struct HeartsScoreLane: View {
    let lane: HeartsScoreBoardView.Lane
    let height: CGFloat
    let onAnchor: (HeartsFrameSlot, CribbageCardAnchor) -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private var motionSpeed: Double { reduceMotion ? 0.66 : 1.0 } //animations should run at 2/3 speed when "Reduce Motion" is enabled
    @State private var gain: Int? = nil
    @State private var gainToken = 0

    private var color: Color { HeartsSeatStyle.color(forRelativeSeat: lane.id) }
    private var glyph: String { HeartsSeatStyle.glyph(forRelativeSeat: lane.id) }
    private var progress: CGFloat { min(1, max(0, CGFloat(lane.score) / CGFloat(HeartsTable.winningScore))) }

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: glyph)
                .font(.system(size: height * 0.5, weight: .bold))
                .foregroundStyle(color)
                .reportsCribbageAnchor(height: height * 0.7) { onAnchor(.scoreLane(seat: lane.seat), $0) }
            Text(verbatim: lane.label)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
            Spacer(minLength: 2)
            HeartsPointsBadge(points: lane.handPoints)
            ZStack(alignment: .trailing) {
                Text(verbatim: "\(lane.score)")
                    .font(.callout.weight(.heavy))
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                if let gain {
                    Text(verbatim: "+\(gain)")
                        .font(.system(size: height * 0.6, weight: .heavy, design: .rounded))
                        .foregroundStyle(gain > 0 ? Color.lossRed : color) //points are bad in Hearts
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
        .padding(.horizontal, 4)
        .background(alignment: .leading) { progressFill }
        .overlay(
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .stroke(Color.winYellow.opacity(lane.isLowest ? 0.7 : 0), lineWidth: 1.5) //the seat in the lead
        )
        .animation(.easeInOut(duration: 0.3).speed(motionSpeed), value: lane.isLowest)
        .onChange(of: lane.score) { oldScore, newScore in
            guard newScore > oldScore else { return } //scores only ever go up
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

    /// How far the seat is toward the 100-point target, behind the row.
    private var progressFill: some View {
        GeometryReader { proxy in
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .fill(color.opacity(0.22))
                .frame(width: proxy.size.width * progress)
                .animation(.easeInOut(duration: 0.4).speed(motionSpeed), value: progress)
        }
    }
}

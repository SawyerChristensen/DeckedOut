//
//  HeartsScoreBoardView.swift
//  DeckedOut
//
//  Created by Sawyer Christensen on 9/20/26.
//

import SwiftUI

/// Four lanes toward the game's target score, the viewer first: a numeric score over a progress fill, and the points
/// captured this hand (SPEC §5.1). The lowest score is the one winning, so it gets the highlight once the four differ.
struct HeartsScoreBoardView: View {
    struct Lane: Identifiable, Equatable {
        let id: Int          // seat relative to the viewer: drives colour and glyph
        let seat: Int
        let label: String
        let score: Int
        let handPoints: Int
        let isLeading: Bool
        let showsDealerMark: Bool // the viewer's own lane, when that seat dealt: the other three wear the mark under their fans
    }

    let lanes: [Lane]
    let targetScore: Int // the total that ends the game: the table's own
    let onAnchor: (HeartsFrameSlot, CribbageCardAnchor) -> Void

    /// A lane grows with the text size as far as the table has room for (the game view caps the text itself at the same point).
    static let laneHeightLimit: CGFloat = 30
    @ScaledMetric(relativeTo: .caption) private var laneHeight: CGFloat = 20

    var body: some View {
        VStack(spacing: 4) {
            ForEach(lanes) { lane in
                HeartsScoreLane(lane: lane, targetScore: targetScore, height: min(laneHeight, Self.laneHeightLimit), onAnchor: onAnchor)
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
        .accessibilityValue(Text(verbatim: HeartsManager.listed(lanes.map { lane in
            HeartsManager.labeled(lane.label, HeartsManager.listed(
                [lane.score.formatted(), HeartsManager.pointsThisHand(lane.handPoints)] + (lane.showsDealerMark ? [HeartsManager.dealerText] : [])))
        })))
        .accessibilityAddTraits(.updatesFrequently)
    }
}

private struct HeartsScoreLane: View {
    let lane: HeartsScoreBoardView.Lane
    let targetScore: Int
    let height: CGFloat
    let onAnchor: (HeartsFrameSlot, CribbageCardAnchor) -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private var motionSpeed: Double { reduceMotion ? 0.66 : 1.0 } //animations should run at 2/3 speed when "Reduce Motion" is enabled
    @State private var gain: Int? = nil
    @State private var gainToken = 0

    private var color: Color { HeartsSeatStyle.color(forRelativeSeat: lane.id) }
    private var glyph: String { HeartsSeatStyle.glyph(forRelativeSeat: lane.id) }
    private var progress: CGFloat { min(1, max(0, CGFloat(lane.score) / CGFloat(max(targetScore, 1)))) }

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: glyph)
                .font(.system(size: height * 0.5, weight: .bold))
                .foregroundStyle(color)
                .reportsCribbageAnchor(height: height * 0.7) { onAnchor(.scoreLane(seat: lane.seat), $0) }
            HStack(spacing: 4) {
                Text(verbatim: lane.label)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                if lane.showsDealerMark {
                    Image(systemName: "d.circle.fill") //this seat dealt the hand
                        .foregroundStyle(.white.opacity(0.7))
                }
            }
            Spacer(minLength: 2)
            ZStack(alignment: .trailing) { //what the hand added stands in for the points it was counting, in the lane it belongs to
                HeartsPointsBadge(points: lane.handPoints)
                    .opacity(gain == nil ? 1 : 0)
                if let gain {
                    Text(verbatim: gain.formatted(.number.sign(strategy: .always())))
                        .font(.caption.weight(.heavy))
                        .monospacedDigit()
                        .fixedSize()
                        .padding(.horizontal, 7)
                        .padding(.vertical, 1)
                        .background(Capsule().fill(HeartsSeatStyle.pointsRed))
                        .transition(.opacity)
                }
            }
            Text(verbatim: lane.score.formatted())
                .font(.callout.weight(.heavy))
                .monospacedDigit()
                .fixedSize() //the name gives way, never the score
                .frame(minWidth: 44, alignment: .trailing)
        }
        .font(.caption.weight(.semibold))
        .foregroundStyle(.white)
        .frame(height: height)
        .padding(.horizontal, 4)
        .background(alignment: .leading) { progressFill }
        .overlay(
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .stroke(Color.winYellow.opacity(lane.isLeading ? 0.7 : 0), lineWidth: 1.5) //the seat in the lead
        )
        .animation(.easeInOut(duration: 0.3).speed(motionSpeed), value: lane.isLeading)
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

    /// How far the seat is toward the target that ends the game, behind the row.
    private var progressFill: some View {
        GeometryReader { proxy in
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .fill(color.opacity(0.22))
                .frame(width: proxy.size.width * progress)
                .animation(.easeInOut(duration: 0.4).speed(motionSpeed), value: progress)
        }
    }
}

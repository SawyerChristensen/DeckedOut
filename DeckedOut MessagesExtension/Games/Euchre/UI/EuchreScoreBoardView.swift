//
//  EuchreScoreBoardView.swift
//  DeckedOut
//
//  Created by Sawyer Christensen on 9/20/26.
//

import SwiftUI

/// Two lanes to 10, the viewer's team first: the score with a fill toward the target and the tricks taken this hand (SPEC §5).
struct EuchreScoreBoardView: View {
    struct Lane: Identifiable, Equatable {
        let id: Int          // team index relative to the viewer: drives colour and glyph
        let label: String
        let score: Int
        let tricks: Int?     // tricks won this hand; nil outside the play
    }

    let lanes: [Lane]
    let onAnchor: (EuchreFrameSlot, CribbageCardAnchor) -> Void

    @ScaledMetric(relativeTo: .caption) private var laneHeight: CGFloat = 20

    var body: some View {
        VStack(spacing: 5) {
            ForEach(lanes) { lane in
                EuchreScoreLane(lane: lane, height: min(laneHeight, 30), onAnchor: onAnchor)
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
        .accessibilityLabel(Text("Score", comment: "Euchre VoiceOver label for the score board"))
        .accessibilityValue(Text(verbatim: lanes.map { lane in
            let target = String(localized: "\(lane.score) of \(EuchreTable.winningScore)", comment: "Euchre VoiceOver: a team's score out of the points needed to win. First %lld is the score, second the target")
            guard let tricks = lane.tricks else { return EuchreManager.labeled(lane.label, target) }
            let taken = String(localized: "Tricks: \(tricks)", comment: "Euchre VoiceOver: how many tricks a team has won this hand")
            return EuchreManager.labeled(lane.label, "\(target), \(taken)")
        }.joined(separator: ". ")))
        .accessibilityAddTraits(.updatesFrequently)
    }
}

private struct EuchreScoreLane: View {
    let lane: EuchreScoreBoardView.Lane
    let height: CGFloat
    let onAnchor: (EuchreFrameSlot, CribbageCardAnchor) -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private var motionSpeed: Double { reduceMotion ? 0.66 : 1.0 } //animations should run at 2/3 speed when "Reduce Motion" is enabled
    @State private var gain: Int? = nil
    @State private var gainToken = 0

    private var color: Color { CribbageSeatStyle.color(forRelativeTeam: lane.id) }
    private var glyph: String { CribbageSeatStyle.glyph(forRelativeTeam: lane.id) }
    private var progress: CGFloat { min(1, CGFloat(lane.score) / CGFloat(EuchreTable.winningScore)) }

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
            if let tricks = lane.tricks {
                Text(verbatim: "\(tricks)")
                    .monospacedDigit()
                    .padding(.horizontal, 6)
                    .background(Capsule().fill(Color.white.opacity(0.1)))
                    .foregroundStyle(.white.opacity(0.75))
                    .transition(.opacity)
            }
            ZStack(alignment: .trailing) {
                Text(verbatim: "\(lane.score)")
                    .font(.callout.weight(.heavy))
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                if let gain {
                    Text(verbatim: "+\(gain)")
                        .font(.system(size: height * 0.6, weight: .heavy, design: .rounded))
                        .foregroundStyle(color)
                        .shadow(color: .black.opacity(0.6), radius: 1)
                        .fixedSize()
                        .offset(y: -height * 0.85)
                        .transition(.opacity)
                }
            }
            .frame(minWidth: 28, alignment: .trailing)
        }
        .font(.caption.weight(.semibold))
        .foregroundStyle(.white)
        .frame(height: height)
        .background(alignment: .leading) { progressFill }
        .animation(.easeInOut(duration: 0.25).speed(motionSpeed), value: lane.tricks)
        .animation(.easeInOut(duration: 0.4).speed(motionSpeed), value: lane.score)
        .onChange(of: lane.score) { oldScore, newScore in
            guard newScore > oldScore else { return }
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

    /// A tinted bar behind the lane that fills as the team nears the target.
    private var progressFill: some View {
        GeometryReader { proxy in
            Capsule()
                .fill(color.opacity(0.22))
                .frame(width: max(proxy.size.width * progress, lane.score > 0 ? height : 0))
        }
    }
}

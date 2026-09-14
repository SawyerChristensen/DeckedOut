//
//  CribbageScoreBoardView.swift
//  DeckedOut
//
//  Created by Sawyer Christensen on 9/11/26.
//

import SwiftUI

/// The 121 board: one lane per team, the viewer's first (SPEC §5.4 + A20).
struct CribbageScoreBoardView: View {
    struct Lane: Identifiable, Equatable {
        let id: Int            // team index relative to the viewer: drives colour and glyph
        let label: String
        let score: Int
        let previousScore: Int // the back peg
    }

    let lanes: [Lane]

    @ScaledMetric(relativeTo: .caption) private var laneHeight: CGFloat = 18
    @ScaledMetric(relativeTo: .caption) private var labelWidth: CGFloat = 108

    var body: some View {
        VStack(spacing: 5) {
            ForEach(lanes) { lane in
                CribbageScoreLane(lane: lane, height: min(laneHeight, 28), labelWidth: min(labelWidth, 160))
            }
        }
        .padding(.horizontal, 10)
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
        .accessibilityLabel(Text("Score", comment: "Cribbage VoiceOver label for the 121-point score board"))
        .accessibilityValue(Text(verbatim: lanes.map { CribbageManager.labeled($0.label, "\($0.score)") }.joined(separator: ", ")))
        .accessibilityAddTraits(.updatesFrequently)
    }
}

private struct CribbageScoreLane: View {
    let lane: CribbageScoreBoardView.Lane
    let height: CGFloat
    let labelWidth: CGFloat

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private var motionSpeed: Double { reduceMotion ? 0.66 : 1.0 } //animations should run at 2/3 speed when "Reduce Motion" is enabled
    @State private var gain: Int? = nil
    @State private var gainToken = 0

    private var color: Color { CribbageSeatStyle.color(forRelativeTeam: lane.id) }
    private var glyph: String { CribbageSeatStyle.glyph(forRelativeTeam: lane.id) }

    var body: some View {
        HStack(spacing: 8) {
            HStack(spacing: 4) {
                Image(systemName: glyph)
                    .font(.system(size: height * 0.5, weight: .bold))
                    .foregroundStyle(color)
                Text(verbatim: lane.label)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                Spacer(minLength: 2)
                Text(verbatim: "\(lane.score)")
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
            .font(.caption.weight(.semibold))
            .foregroundStyle(.white)
            .frame(width: labelWidth, height: height)

            track
        }
        .onChange(of: lane.score) { oldScore, newScore in
            guard newScore > oldScore else { gain = nil; return }
            gainToken += 1
            let token = gainToken
            withAnimation(.easeOut(duration: 0.2).speed(motionSpeed)) {
                gain = newScore - oldScore
            }
            Task { @MainActor in
                try? await Task.sleep(nanoseconds: UInt64(1_300_000_000.0 / motionSpeed))
                if token == gainToken {
                    withAnimation(.easeIn(duration: 0.3).speed(motionSpeed)) { gain = nil }
                }
            }
        }
    }

    /// Ticks every 5 points, stronger every 30, faint skunk lines at 61 and 91, the finish at 121. The front peg is the
    /// seat's glyph; the back peg is a translucent bar so even a 1-point gain stays visible.
    private var track: some View {
        GeometryReader { geo in
            let inset = height * 0.35
            let usable = max(geo.size.width - inset * 2, 1)
            let midY = geo.size.height / 2
            let x: (Int) -> CGFloat = { inset + usable * CGFloat($0) / CGFloat(CribbageTable.winningScore) }

            ZStack(alignment: .topLeading) {
                Capsule()
                    .fill(Color.white.opacity(0.1))
                    .frame(width: geo.size.width, height: 4)
                    .position(x: geo.size.width / 2, y: midY)

                ForEach(0..<25, id: \.self) { tick in
                    let isStrong = tick % 6 == 0
                    Rectangle()
                        .fill(Color.white.opacity(isStrong ? 0.55 : 0.25))
                        .frame(width: 1, height: height * (isStrong ? 0.6 : 0.35))
                        .position(x: x(tick * 5), y: midY)
                }

                ForEach([61, 91], id: \.self) { skunkLine in
                    Rectangle()
                        .fill(Color.lossRed.opacity(0.55))
                        .frame(width: 1, height: height * 0.5)
                        .position(x: x(skunkLine), y: midY)
                }

                Rectangle()
                    .fill(Color.white.opacity(0.9))
                    .frame(width: 2, height: height * 0.8)
                    .position(x: x(CribbageTable.winningScore), y: midY)

                Capsule()
                    .fill(color.opacity(0.5))
                    .frame(width: max(x(lane.score) - x(lane.previousScore), 0), height: 4)
                    .position(x: (x(lane.previousScore) + x(lane.score)) / 2, y: midY)

                Image(systemName: glyph)
                    .font(.system(size: height * 0.6, weight: .bold))
                    .foregroundStyle(color)
                    .shadow(color: .black.opacity(0.6), radius: 1)
                    .position(x: x(lane.score), y: midY)

                if let gain {
                    Text(verbatim: "+\(gain)")
                        .font(.system(size: height * 0.6, weight: .heavy, design: .rounded))
                        .foregroundStyle(color)
                        .shadow(color: .black.opacity(0.6), radius: 1)
                        .fixedSize()
                        .position(x: min(x(lane.score), geo.size.width - 10), y: midY - height * 0.8)
                        .transition(.opacity)
                }
            }
            .animation(.spring(response: 0.6, dampingFraction: 0.8).speed(motionSpeed), value: lane.score)
        }
        .frame(height: height)
    }
}

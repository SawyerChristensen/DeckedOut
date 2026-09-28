//
//  ScopaScoreBoardView.swift
//  DeckedOut
//
//  Created by Sawyer Christensen on 9/28/26.
//

import SwiftUI

/// One chip per team, the viewer's first: the running total across rounds, with the round number and the target under it.
struct ScopaScoreBoardView: View {
    struct Chip: Identifiable, Equatable {
        let id: Int            // team index relative to the viewer: drives colour and glyph
        let label: String
        let score: Int
    }

    let chips: [Chip]
    let roundNumber: Int
    let target: Int

    var body: some View {
        VStack(spacing: 4) {
            HStack(alignment: .top, spacing: 8) {
                ForEach(chips) { chip in
                    ScopaScoreChip(chip: chip)
                        .frame(maxWidth: .infinity)
                }
            }
            Text("Round \(roundNumber) · First to \(target)", comment: "Scopa scoreboard caption. First %lld is the round number, second the score that wins the game")
                .font(.caption2.weight(.semibold))
                .foregroundStyle(.white.opacity(0.6))
                .lineLimit(1)
                .minimumScaleFactor(0.7)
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
        .accessibilityLabel(Text("Score", comment: "Scopa VoiceOver label for the score board"))
        .accessibilityValue(Text(verbatim: chips.map { ScopaManager.labeled($0.label, "\($0.score)") }.joined(separator: ". ")))
        .accessibilityAddTraits(.updatesFrequently)
    }
}

private struct ScopaScoreChip: View {
    let chip: ScopaScoreBoardView.Chip

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private var motionSpeed: Double { reduceMotion ? 0.66 : 1.0 } //animations should run at 2/3 speed when "Reduce Motion" is enabled
    @State private var gain: Int? = nil
    @State private var gainToken = 0

    private var color: Color { CribbageSeatStyle.color(forRelativeTeam: chip.id) }

    var body: some View {
        VStack(spacing: 1) {
            HStack(spacing: 4) {
                Image(systemName: CribbageSeatStyle.glyph(forRelativeTeam: chip.id))
                    .foregroundStyle(color)
                Text(verbatim: chip.label)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
            }
            .font(.caption.weight(.semibold))
            .foregroundStyle(.white.opacity(0.9))

            ZStack {
                Text(verbatim: "\(chip.score)")
                    .font(.title3.weight(.heavy))
                    .monospacedDigit()
                    .foregroundStyle(.white)
                if let gain {
                    Text(verbatim: "+\(gain)")
                        .font(.system(size: 15, weight: .heavy, design: .rounded))
                        .foregroundStyle(color)
                        .shadow(color: .black.opacity(0.6), radius: 1)
                        .fixedSize()
                        .offset(x: 28, y: -8)
                        .transition(.opacity)
                }
            }
        }
        .onChange(of: chip.score) { oldScore, newScore in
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
}

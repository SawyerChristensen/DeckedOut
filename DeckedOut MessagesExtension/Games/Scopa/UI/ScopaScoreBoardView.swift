//
//  ScopaScoreBoardView.swift
//  DeckedOut
//
//  Created by Sawyer Christensen on 9/28/26.
//

import SwiftUI

/// One chip per team, the viewer's first: the running total across rounds, with the round number and the target
/// under it. Once a round has been scored, tapping it brings that round's points back up.
struct ScopaScoreBoardView: View {
    struct Chip: Identifiable, Equatable {
        let id: Int            // team index relative to the viewer: drives colour and glyph
        let label: String
        let score: Int
        var isWinner = false   // the game is over and this side won it
    }

    let chips: [Chip]
    let roundNumber: Int
    let target: Int
    var onShowLastRound: (() -> Void)? = nil // nil while there is no scored round to show, or the table is busy

    var body: some View {
        VStack(spacing: 4) {
            HStack(alignment: .bottom, spacing: 8) { //the scores stand in one line, however many lines a name takes
                ForEach(chips) { chip in
                    ScopaScoreChip(chip: chip)
                        .frame(maxWidth: .infinity)
                }
            }
            HStack(spacing: 5) {
                Text("Round \(roundNumber) · First to \(target)", comment: "Scopa scoreboard caption. First %lld is the round number, second the score that wins the game")
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                if onShowLastRound != nil {
                    Image(systemName: "list.bullet.rectangle") //the last round's points are a tap away
                        .transition(.opacity)
                }
            }
            .font(.caption2.weight(.semibold))
            .foregroundStyle(.white.opacity(0.6))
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
        .contentShape(Rectangle())
        .onTapGesture { onShowLastRound?() }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("Score", comment: "Scopa VoiceOver label for the score board"))
        .accessibilityValue(Text(verbatim: spokenValue))
        .accessibilityHint(onShowLastRound == nil ? Text(verbatim: "") : Text("Shows the last round's points.", comment: "Scopa VoiceOver hint for the score board, which brings back the panel with the points each side scored in the round that just ended"))
        .accessibilityAddTraits(onShowLastRound == nil ? .updatesFrequently : [.updatesFrequently, .isButton])
        .accessibilityAction { onShowLastRound?() }
    }

    /// "Round 2 · First to 11. You: 7. Opponent: 4."
    private var spokenValue: String {
        ([String(localized: "Round \(roundNumber) · First to \(target)", comment: "Scopa scoreboard caption. First %lld is the round number, second the score that wins the game")]
            + chips.map { ScopaManager.labeled($0.label, "\($0.score)") }).joined(separator: ". ")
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
                Image(systemName: chip.isWinner ? "crown.fill" : CribbageSeatStyle.glyph(forRelativeTeam: chip.id))
                    .foregroundStyle(chip.isWinner ? Color.winYellow : color)
                ScopaFittedName(text: chip.label, alignment: .leading)
                    .fixedSize(horizontal: false, vertical: true) //its second line is never given up for height
            }
            .font(.caption.weight(.semibold))
            .foregroundStyle(.white.opacity(0.9))

            Text(verbatim: "\(chip.score)")
                .font(.title3.weight(.heavy))
                .monospacedDigit()
                .foregroundStyle(chip.isWinner ? Color.winYellow : .white)
                .overlay(alignment: .leading) {
                    Color.clear
                        .frame(width: 0)
                        .overlay(alignment: .trailing) { //in the score's own line, ending just left of it
                            if let gain {
                                Text(verbatim: "+\(gain)")
                                    .font(.system(size: 15, weight: .heavy, design: .rounded))
                                    .foregroundStyle(color)
                                    .shadow(color: .black.opacity(0.6), radius: 1)
                                    .fixedSize()
                                    .padding(.trailing, 6)
                                    .transition(.opacity)
                            }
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

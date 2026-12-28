//
//  EuchreHandResultsOverlay.swift
//  DeckedOut
//
//  Created by Sawyer Christensen on 9/20/26.
//

import SwiftUI

/// What the hand-results panel shows (SPEC §5.4): how the hand ended, who named trump, and each team's tricks, points and new total, the viewer's team first.
struct EuchreHandResultsContent: Identifiable, Equatable {
    struct Team: Identifiable, Equatable {
        let id: Int             // team index relative to the viewer: drives colour and glyph
        let label: String
        let tricksText: String  // "Tricks: 3"
        let points: Int
        let totalText: String   // "Total: 7"
    }

    let result: EuchreHandResult
    let headline: String        // "Made it", "March!", "Alone march!" or "Euchred!"
    let detail: String          // "Left Opponent: Trump Spades"
    let teams: [Team]

    var id: Int { result.scoresAfter.reduce(0, +) } // every scored hand adds to it, so no two hands of a game share one
}

extension EuchreManager {
    /// The hand-results panel's content. The scoring team gets the points; the other team's row reads +0.
    func handResultsContent(for result: EuchreHandResult) -> EuchreHandResultsContent {
        let headline: String
        if result.euchred {
            headline = String(localized: "Euchred!", comment: "Euchre hand results headline: the team that named trump took fewer than three tricks, so the defenders score")
        } else if result.makerTricks == 5 {
            headline = result.alone
                ? String(localized: "Alone march!", comment: "Euchre hand results headline: a player who went alone took all five tricks, worth four points")
                : String(localized: "March!", comment: "Euchre hand results headline: the team that named trump took all five tricks, worth two points")
        } else {
            headline = String(localized: "Made it", comment: "Euchre hand results headline: the team that named trump took at least three tricks")
        }

        let makerTeam = result.maker % 2
        let teams = (0..<2).map { relative -> EuchreHandResultsContent.Team in
            let team = (myTeam + relative) % 2
            let tricks = team == makerTeam ? result.makerTricks : result.defenderTricks
            return EuchreHandResultsContent.Team(
                id: relative,
                label: laneLabel(forRelativeTeam: relative),
                tricksText: String(localized: "Tricks: \(tricks)", comment: "Euchre: how many tricks a team has won this hand. %lld is the number"),
                points: team == result.scoringTeam ? result.points : 0,
                totalText: String(localized: "Total: \(result.scoresAfter.indices.contains(team) ? result.scoresAfter[team] : 0)", comment: "Euchre hand results: a team's running score after this hand. %lld is the score"))
        }
        let detail = Self.labeled(seatName(result.maker), Self.trumpText(result.trump, alone: result.alone))
        return EuchreHandResultsContent(result: result, headline: headline, detail: detail, teams: teams)
    }
}

/// The panel that follows a scored hand. It takes the tap and only ever advances. With `waitsForNext` (VoiceOver, or
/// the viewer is the one who bids next) it stays until its "Next" button or a tap sends it away.
struct EuchreHandResultsOverlay: View {
    let content: EuchreHandResultsContent
    let waitsForNext: Bool
    let onAdvance: () -> Void

    @AccessibilityFocusState private var focused: Bool

    var body: some View {
        VStack(spacing: 12) {
            VStack(spacing: 2) {
                Text(verbatim: content.headline)
                    .font(.title2.weight(.heavy))
                Text(verbatim: content.detail)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.white.opacity(0.85))
            }
            .multilineTextAlignment(.center) //either line may wrap at the table's largest text
            .accessibilityElement(children: .combine)
            .accessibilityFocused($focused)

            ForEach(content.teams) { team in
                Divider().overlay(Color.white.opacity(0.2))
                teamBlock(team)
            }

            if waitsForNext {
                EuchreButton(room: EdgeInsets(top: 4, leading: 0, bottom: 4, trailing: 0), action: onAdvance) {
                    Text("Next", comment: "Euchre hand-results panel button (shown with VoiceOver) that moves on to the next hand")
                        .font(.headline)
                        .padding(.horizontal, 24)
                        .padding(.vertical, 8)
                        .background(Capsule().fill(Color.white.opacity(0.2)))
                }
            }
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 20)
        .padding(.vertical, 16)
        .frame(maxWidth: 340)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .stroke(Color.white.opacity(0.18), lineWidth: 1)
        )
        .shadow(color: .black.opacity(0.35), radius: 20, y: 8)
        .environment(\.colorScheme, .dark)
        .contentShape(Rectangle())
        .onTapGesture { onAdvance() }
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(.isModal) //the table under it waits until it is put away
        .onAppear { if waitsForNext { focused = true } }
        .onChange(of: content.id) { _, _ in if waitsForNext { focused = true } }
    }

    private func teamBlock(_ team: EuchreHandResultsContent.Team) -> some View {
        VStack(spacing: 4) {
            HStack(spacing: 6) {
                Image(systemName: CribbageSeatStyle.glyph(forRelativeTeam: team.id))
                    .foregroundStyle(CribbageSeatStyle.color(forRelativeTeam: team.id))
                    .accessibilityHidden(true)
                Text(verbatim: team.label)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                Spacer(minLength: 4)
                Text(verbatim: team.points > 0 ? "+\(team.points)" : "\(team.points)")
                    .font(.title3.weight(.heavy))
                    .monospacedDigit()
            }
            .font(.headline.weight(.bold))

            HStack {
                Text(verbatim: team.tricksText)
                Spacer(minLength: 4)
                Text(verbatim: team.totalText)
            }
            .font(.subheadline.weight(.medium))
            .foregroundStyle(.white.opacity(0.75))
            .lineLimit(1)
            .minimumScaleFactor(0.7) //two short counts share the row: at the table's largest text they give a little before they'd wrap
        }
        .accessibilityElement(children: .combine)
    }
}

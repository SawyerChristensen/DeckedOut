//
//  SpadesHandResultsOverlay.swift
//  DeckedOut
//
//  Created by Sawyer Christensen on 9/20/26.
//

import SwiftUI

/// What the hand-results panel shows (SPEC §5.4): each team's bid, tricks and how those turned into points, the viewer's team first.
struct SpadesHandResultsContent: Identifiable, Equatable {
    struct Team: Identifiable, Equatable {
        let id: Int             // team index relative to the viewer: drives colour and glyph
        let label: String
        let headline: String    // "Bid 5 · Took 6"
        let lines: [String]     // contract, bags, nil and sandbag-penalty lines
        let handTotal: String   // what the hand did to the team's score, signed
        let isLoss: Bool
        let bagsText: String
    }

    let hand: SpadesScoredHand  // the hand it tells: what the table reports as shown once the panel has had its time
    let teams: [Team]

    var id: Int { hand.handNumber } //one panel a hand, whether its step puts it up or it comes after the fact
}

/// The panel that follows a scored hand. It takes the tap and only ever advances; under VoiceOver, or where it has to be scrolled, it waits for "Next".
struct SpadesHandResultsOverlay: View {
    let content: SpadesHandResultsContent
    let waitsForNext: Bool
    var onNeedsScrolling: () -> Void = {} // the teams don't fit the screen at once: nobody can read them in the panel's usual time
    var isModal: Bool = true // VoiceOver stays in the panel while it is up; not under a notice, which is modal itself
    let onAdvance: () -> Void

    /// Where VoiceOver is in the panel: on a team's block (its id), or on the button.
    @AccessibilityFocusState private var focusedTeam: Int?
    private static let nextButtonFocus = -1

    var body: some View {
        VStack(spacing: 12) {
            // At the largest text sizes two teams' blocks can be taller than the screen: then they scroll.
            ViewThatFits(in: .vertical) {
                teamBlocks
                ScrollView { teamBlocks }
                    .onAppear(perform: onNeedsScrolling)
            }

            if waitsForNext {
                Button(action: onAdvance) {
                    Text("Next", comment: "Spades hand-results panel button (shown with VoiceOver) that moves on to the next hand")
                        .font(.headline)
                        .padding(.horizontal, 24)
                        .padding(.vertical, 8)
                        .background(Capsule().fill(Color.white.opacity(0.2)))
                        .padding(.vertical, 4) //a 44 pt target
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .padding(.vertical, -4)
                .accessibilityFocused($focusedTeam, equals: Self.nextButtonFocus)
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
        .accessibilityAddTraits(isModal ? .isModal : [])
        .accessibilityAction(.escape) { onAdvance() } //the two-finger scrub, as on the win screen
        .environment(\.layoutDirection, .ofAppLanguage) //opened over a table, which is laid out left to right in every language; the result is read
        .onAppear { if waitsForNext { focusedTeam = 0 } }
        .onChange(of: content.id) { _, _ in if waitsForNext { focusedTeam = 0 } }
        .task(id: content.id) {
            // A panel that goes up as the game opens (the player's own last card, played back) can ask for VoiceOver
            // before it has settled on the new screen, and not get it. Ask once more, unless it is already in the panel.
            guard waitsForNext else { return }
            try? await Task.sleep(nanoseconds: 900_000_000)
            if !Task.isCancelled, focusedTeam == nil { focusedTeam = 0 }
        }
    }

    private var teamBlocks: some View {
        VStack(spacing: 12) {
            ForEach(content.teams) { team in
                teamBlock(team)
                    .accessibilityFocused($focusedTeam, equals: team.id)
                if team.id != content.teams.last?.id {
                    Divider().overlay(Color.white.opacity(0.2))
                }
            }
        }
    }

    private func teamBlock(_ team: SpadesHandResultsContent.Team) -> some View {
        let name = HStack(spacing: 6) {
            Image(systemName: CribbageSeatStyle.glyph(forRelativeTeam: team.id))
                .foregroundStyle(CribbageSeatStyle.color(forRelativeTeam: team.id))
                .accessibilityHidden(true)
            Text(verbatim: team.label) //no scale factor here: the first team's row is offered less height than it needs, and its name would shrink
        }
        let total = Text(verbatim: team.handTotal)
            .font(.title3.weight(.heavy))
            .monospacedDigit()
            .padding(.horizontal, team.isLoss ? 9 : 0)
            .background(Capsule().fill(team.isLoss ? SpadesStyle.lossCapsule : .clear))

        return VStack(spacing: 4) {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 6) {
                    name
                    Spacer(minLength: 4)
                    total
                }
                .lineLimit(1)
                VStack(spacing: 2) { //at the largest text sizes the points go under the team rather than cut its name
                    name
                        .lineLimit(1)
                        .minimumScaleFactor(0.5)
                        .fixedSize(horizontal: false, vertical: true)
                    total
                }
            }
            .font(.headline.weight(.bold))

            Text(verbatim: team.headline)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.white.opacity(0.85))

            VStack(spacing: 2) {
                ForEach(Array(team.lines.enumerated()), id: \.offset) { _, line in //two partners' Nils can read the same
                    Text(verbatim: line)
                }
            }
            .font(.subheadline.weight(.medium))

            Text(verbatim: team.bagsText)
                .font(.caption.weight(.semibold))
                .foregroundStyle(.white.opacity(0.65))
        }
        .multilineTextAlignment(.center)
        .accessibilityElement(children: .combine)
    }
}

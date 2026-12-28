//
//  ScopaResultsOverlay.swift
//  DeckedOut
//
//  Created by Sawyer Christensen on 9/28/26.
//

import SwiftUI

/// What the round-results panel shows (SPEC §5.4): one column per team, the viewer's first, one row per way to score.
struct ScopaResultsContent: Identifiable, Equatable {
    struct Cell: Equatable {
        let text: String
        let earnedPoint: Bool
    }

    struct Team: Identifiable, Equatable {
        let id: Int             // team index relative to the viewer: drives colour and glyph
        let label: String
        let cells: [Cell]       // in `ScopaResultsContent.rowLabels` order
        let total: Int
        let spoken: String      // the whole column as one VoiceOver sentence
    }

    var id: Int { roundNumber }
    let roundNumber: Int        // 1-based
    let teams: [Team]
    /// True for a round brought up with nothing after it (from the score board, or still to be read once the table
    /// is at rest): closing it leads nowhere, where the panel that follows a round as it is scored leads on to the
    /// next deal.
    let isReview: Bool

    static var rowLabels: [String] {
        [String(localized: "Cards", comment: "Scopa round results row: how many cards each team captured; the team with the most scores a point"),
         String(localized: "Coins", comment: "Scopa round results row: how many diamonds (coins) each team captured; the team with the most scores a point"),
         String(localized: "Seven of coins", comment: "Scopa round results row: which team captured the seven of diamonds, worth a point"),
         String(localized: "Primiera", comment: "Scopa round results row: each team's primiera sum (best card of every suit); the highest scores a point"),
         String(localized: "Scopas", comment: "Scopa round results row: how many times each team cleared the table, a point each")]
    }
}

extension ScopaManager {
    /// A scored round as the panel shows it: a column per side, the viewer's first.
    func roundResultsContent(roundNumber: Int, result: ScopaRoundResult, isReview: Bool) -> ScopaResultsContent {
        let labels = ScopaResultsContent.rowLabels
        let teams = teamsFromViewer.filter { result.teams.indices.contains($0) }.map { team -> ScopaResultsContent.Team in
            let round = result.teams[team]
            let cells = [
                ScopaResultsContent.Cell(text: "\(round.cards)", earnedPoint: round.carte > 0),
                ScopaResultsContent.Cell(text: "\(round.coins)", earnedPoint: round.denari > 0),
                ScopaResultsContent.Cell(text: round.hasSettebello ? "✓" : "–", earnedPoint: round.settebello > 0),
                ScopaResultsContent.Cell(text: round.primiera.map { "\($0)" } ?? "–", earnedPoint: round.primieraPoint > 0),
                ScopaResultsContent.Cell(text: "\(round.scope)", earnedPoint: round.scope > 0)
            ]
            let label = teamLabel(team)
            // What VoiceOver reads for the column: each row's count, with its points where the row scored (the panel
            // shows those in colour), and the round's total last. The seven of coins is a yes or a no, which can't be
            // read off a tick: it is named only for the side that took it. A side short of a suit has no primiera.
            var spoken = [label]
            spoken.append(Self.scored(Self.labeled(labels[0], cells[0].text), points: round.carte))
            spoken.append(Self.scored(Self.labeled(labels[1], cells[1].text), points: round.denari))
            if round.hasSettebello { spoken.append(Self.scored(labels[2], points: round.settebello)) }
            let primiera = round.primiera.map { "\($0)" } ?? String(localized: "No points", comment: "Scopa round results, VoiceOver: said after 'Primiera:' for a side that took no card of one of the suits, so has no primiera to count")
            spoken.append(Self.scored(Self.labeled(labels[3], primiera), points: round.primieraPoint))
            spoken.append(Self.scored(Self.labeled(labels[4], cells[4].text), points: round.scope))
            spoken.append(String(localized: "Total: \(round.total)", comment: "Scopa round results, VoiceOver: the points a side scored in the round, said last. %lld is how many"))
            return ScopaResultsContent.Team(id: relativeTeam(ofTeam: team), label: label, cells: cells, total: round.total, spoken: spoken.joined(separator: ". "))
        }
        return ScopaResultsContent(roundNumber: roundNumber, teams: teams, isReview: isReview)
    }

    /// A row of the results as VoiceOver reads it, with the points it earned its side when it earned any ("Cards: 22, 1 point").
    private static func scored(_ row: String, points: Int) -> String {
        guard points > 0 else { return row }
        return row + ", " + String(localized: "\(points) points", comment: "Scopa round results, VoiceOver: the points one row of the results earned a side. %lld is how many")
    }
}

/// The panel with a round's points. It stays until it is tapped (anywhere) or its button is pressed: five rows of
/// numbers for up to three sides aren't read in a couple of seconds.
struct ScopaResultsOverlay: View {
    let content: ScopaResultsContent
    let onAdvance: () -> Void

    /// Grows with the text size this view is given, which is why the game view limits that size from outside:
    /// a limit set in here would stop the text and leave the rows growing.
    @ScaledMetric(relativeTo: .subheadline) private var rowHeight: CGFloat = 26
    @AccessibilityFocusState private var focusedTeam: Int?

    /// Three columns, or two at the largest text sizes, are too narrow for a side's shape and name beside each
    /// other: the name goes under the shape, on two lines if it has to.
    private var stacksHeadings: Bool { content.teams.count > 2 || rowHeight > 34 }
    private var headingHeight: CGFloat {
        guard stacksHeadings else { return rowHeight }
        return content.teams.count > 2 ? min(rowHeight * 2, 64) : rowHeight * 2
    }
    private var teamMinWidth: CGFloat { content.teams.count > 2 ? 68 : 100 }

    var body: some View {
        VStack(spacing: 12) {
            Text("Round \(content.roundNumber)", comment: "Scopa round results panel title. %lld is the round number, 1-based")
                .font(.headline)
                .accessibilityAddTraits(.isHeader)

            HStack(alignment: .top, spacing: 4) {
                labelColumn
                    .layoutPriority(1) //the width its words need and no more: the sides share the rest
                ForEach(content.teams) { team in
                    teamColumn(team)
                        .accessibilityFocused($focusedTeam, equals: team.id)
                }
            }

            Button(action: onAdvance) {
                Group {
                    if content.isReview {
                        Text("Close", comment: "Scopa round-results panel button that puts the panel away")
                    } else {
                        Text("Next", comment: "Scopa round-results panel button that moves on to the next round")
                    }
                }
                .font(.headline)
                .padding(.horizontal, 24)
                .padding(.vertical, 8)
                .background(Capsule().fill(Color.white.opacity(0.2)))
                .padding(.vertical, 4) //taps are taken for 44 pt, more than is drawn, and given back outside
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .padding(.vertical, -4)
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 14)
        .padding(.vertical, 16)
        .frame(maxWidth: 360)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .stroke(Color.white.opacity(0.18), lineWidth: 1)
        )
        .shadow(color: .black.opacity(0.35), radius: 20, y: 8)
        .environment(\.colorScheme, .dark)
        .environment(\.layoutDirection, .ofAppLanguage) //opened over a table, which is laid out left to right in every language; the result is read
        .contentShape(Rectangle())
        .onTapGesture { onAdvance() }
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(.isModal)
        .accessibilityAction(.escape) { onAdvance() }
        .onAppear { focusedTeam = content.teams.first?.id }
        .onChange(of: content.id) { _, _ in focusedTeam = content.teams.first?.id }
    }

    private var labelColumn: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(ScopaResultsContent.rowLabels, id: \.self) { label in
                ScopaFittedName(text: label, alignment: .leading)
                    .font(.footnote.weight(.medium))
                    .foregroundStyle(.white.opacity(0.75))
                    .frame(height: rowHeight * 1.2, alignment: .leading) //the longest is on two lines, which may use a little of the air round their row before they get smaller
                    .padding(.vertical, -rowHeight * 0.1)
            }
        }
        .padding(.top, headingHeight)
        .accessibilityHidden(true) //each team column reads its own rows
    }

    private func teamColumn(_ team: ScopaResultsContent.Team) -> some View {
        VStack(spacing: 0) {
            let heading = stacksHeadings ? AnyLayout(VStackLayout(spacing: 2)) : AnyLayout(HStackLayout(spacing: 4))
            heading {
                Image(systemName: CribbageSeatStyle.glyph(forRelativeTeam: team.id))
                    .foregroundStyle(CribbageSeatStyle.color(forRelativeTeam: team.id))
                ScopaFittedName(text: team.label, alignment: .center)
            }
            .font(.footnote.weight(.bold))
            .dynamicTypeSize(...(content.teams.count > 2 ? DynamicTypeSize.xxLarge : .accessibility1)) //in a third of the panel the long names stop growing about here: the short one keeps their size
            .frame(height: headingHeight, alignment: .top)

            ForEach(Array(team.cells.enumerated()), id: \.offset) { _, cell in
                Text(verbatim: cell.text)
                    .font(.subheadline.weight(cell.earnedPoint ? .heavy : .regular))
                    .monospacedDigit()
                    .foregroundStyle(cell.earnedPoint ? Color.winYellow : .white.opacity(0.7))
                    .frame(height: rowHeight)
            }

            Text(verbatim: team.total > 0 ? "+\(team.total)" : "\(team.total)")
                .font(.title3.weight(.heavy))
                .monospacedDigit()
                .frame(height: rowHeight)
        }
        .frame(minWidth: teamMinWidth, maxWidth: .infinity)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: team.spoken))
    }
}

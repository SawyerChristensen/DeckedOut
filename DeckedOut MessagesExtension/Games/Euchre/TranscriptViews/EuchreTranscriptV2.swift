//
//  EuchreTranscriptV2.swift
//  DeckedOut
//
//  Created by Sawyer Christensen on 9/20/26.
//

import SwiftUI

struct EuchreTranscriptV2: View {
    let gameState: EuchreV2GameState
    let localParticipantID: UUID
    var onHeightChange: ((CGFloat) -> Void)? = nil

    /// What is over the score while the game is on (`Felt`), worked out once: finding the last trick plays the message's turns again.
    private let felt: Felt

    init(gameState: EuchreV2GameState, localParticipantID: UUID, onHeightChange: ((CGFloat) -> Void)? = nil) {
        self.gameState = gameState
        self.localParticipantID = localParticipantID
        self.onHeightChange = onHeightChange
        self.felt = Self.felt(for: gameState, viewerSeat: gameState.seats.firstIndex(of: localParticipantID))
    }

    private var table: EuchreTable { gameState.table }
    private var viewerSeat: Int? { gameState.seats.firstIndex(of: localParticipantID) } //nil for a group member watching without a seat
    private var gameOver: Bool { table.phase == .gameOver }
    private var playerWon: Bool {
        guard gameOver, let seat = viewerSeat else { return false }
        return table.team(of: seat) == table.winningTeam
    }

    /// What the bubble says under the table. Four players and any number of watchers read the same message, so it
    /// is worded for whoever is looking: a winner, the player whose turn it is, a player waiting on a named seat,
    /// or someone with no seat at all. Whoever lost a four-player game, or only watched it, reads a line that
    /// takes no side.
    private var caption: String {
        if gameOver {
            if playerWon { return String(localized: "I won in Euchre!", comment: "Euchre template win caption/summary") }
            return viewerSeat != nil && gameState.isHeadToHead
                ? String(localized: "You won in Euchre!", comment: "Euchre template win caption/summary")
                : String(localized: "Game over!", comment: "Caption under a finished game's bubble for everyone who didn't win it")
        }
        guard let seat = viewerSeat else {
            return String(localized: "Watching", comment: "Label over the table for someone in the conversation who has no seat in this game and is following it")
        }
        if table.actor == seat {
            return String(localized: "Your turn in Euchre!", comment: "Euchre template message caption")
        }
        return EuchreManager.waitingStatus(for: table, seenFrom: seat) ?? ""
    }

    /// "Your Team 7 · Opponents 4", or "Team 1: 7 · Team 2: 4" for a watcher: the colon keeps a team's number apart
    /// from its score.
    private var scoreLine: String {
        guard let viewerSeat else {
            return (0..<2).map { team in
                EuchreManager.labeled(String(localized: "Team \(team + 1)", comment: "Euchre score board lane for a partnership, shown to a watcher. %lld is 1 or 2"), "\(table.scores[team])")
            }.joined(separator: " · ")
        }
        let mine = table.scores[viewerSeat % 2], theirs = table.scores[1 - viewerSeat % 2]
        return String(localized: "Your Team \(mine) · Opponents \(theirs)", comment: "Euchre transcript score line. The first %lld is the viewer's team score, the second is the opponents' score")
    }

    /// What lies on the bubble's felt.
    private enum Felt {
        case cards([Card])
        case darkenedCards([Card]) // out of play: the up-card every seat passed on, the hand of a player sitting out
        case trump(Suit)
    }

    /// The viewer's own hand. Someone with no cards to play (watching, sitting the hand out while their partner goes
    /// alone, or done with their last card) gets what everyone at the table can see instead, and there is always
    /// something: the up-card while trump is being decided, the trick in the order it was played, the trick just
    /// taken until the next one is led, and before the first lead the card the dealer took or the trump just named.
    private static func felt(for gameState: EuchreV2GameState, viewerSeat: Int?) -> Felt {
        let table = gameState.table
        var ownHand: [Card] = []
        if let viewerSeat {
            ownHand = EuchreTranscriptPlayerHand.contents(of: table, seat: viewerSeat)
            if table.sitOut != viewerSeat, !ownHand.isEmpty { return .cards(ownHand) }
        }
        if table.phase == .biddingRound1, let upCard = table.upCard { return .cards([upCard]) }
        if table.phase == .biddingRound2, let upCard = table.upCard { return .darkenedCards([upCard]) }

        func played(_ trick: [Card?], from leader: Int) -> [Card] { (0..<4).compactMap { trick[(leader + $0) % 4] } }
        if table.phase == .playing {
            let trick = played(table.currentTrick, from: table.trickLeader)
            if !trick.isEmpty { return .cards(trick) }
            if table.trickNumber > 0, let taken = lastTrick(of: gameState) { return .cards(played(taken.cards, from: taken.leader)) }
        }
        if !ownHand.isEmpty { return .darkenedCards(ownHand) }
        if let pickedUp = table.pickedUp { return .cards([pickedUp]) }
        return table.trump.map { .trump($0) } ?? .cards([])
    }

    /// The trick the message's last turn completed, and who led it.
    private static func lastTrick(of gameState: EuchreV2GameState) -> (cards: [Card?], leader: Int)? {
        guard let turn = gameState.replayedTurns().last else { return nil }
        for step in turn.steps.reversed() {
            if case .trickWon(_, let cards) = step.event, cards.count == 4 { return (cards, turn.start.trickLeader) }
        }
        return nil
    }

    /// The bubble for VoiceOver: whose move it is (which the caption leaves out for someone watching), the score, and
    /// trump once it is named.
    private var spokenSummary: String {
        let turn = viewerSeat == nil ? EuchreManager.waitingStatus(for: table, seenFrom: nil) ?? "" : ""
        var parts = [caption, turn, scoreLine]
        if !gameOver, let trump = table.trump {
            parts.append(EuchreManager.trumpText(trump, alone: table.alone))
        }
        return parts.filter { !$0.isEmpty }.joined(separator: ", ")
    }

    @ViewBuilder
    private var feltView: some View {
        switch felt {
        case .cards(let cards):
            EuchreTranscriptPlayerHand(cards: cards)
        case .darkenedCards(let cards):
            EuchreTranscriptPlayerHand(cards: cards)
                .brightness(-0.35)
        case .trump(let suit):
            Image(systemName: suit.sfSymbolName)
                .font(.system(size: 56))
                .foregroundStyle(suit == .hearts || suit == .diamonds ? Color.lossRed : Color.black)
                .frame(width: 100, height: 100)
                .background(Circle().fill(.white))
                .shadow(color: .black.opacity(0.15), radius: 10)
        }
    }

    /// The score on one line, or on two with a team on each where the bubble is too narrow: a team's points are
    /// never what gets cut off. Every translation separates the two teams with the same dot.
    private var scoreText: some View {
        ViewThatFits(in: .horizontal) {
            Text(verbatim: scoreLine)
                .lineLimit(1)
            VStack(spacing: 0) {
                ForEach(scoreLine.components(separatedBy: " · "), id: \.self) { team in
                    Text(verbatim: team)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                }
            }
        }
        .font(.system(.subheadline, design: .serif, weight: .semibold))
        .foregroundStyle(.white)
    }

    private static let scoreLimit = DynamicTypeSize.accessibility1 //one bubble's width: past this a team's name and score no longer fit it

    // MARK: - The Transcript View
    var body: some View {
        VStack {
            if gameOver {
                // The trophy or the loss mark for a player; someone who only watched neither won nor lost, and gets
                // the flag, as in every table game. The final score is under it for all of them.
                SeatedGameOverMark(playerWon: viewerSeat == nil ? nil : playerWon)
                scoreText
                    .dynamicTypeSize(...Self.scoreLimit)
                    .padding(.horizontal, 8)

            } else {
                Color.clear
                    .frame(height: 150)
                    .overlay { //keeps a wide fan from widening the bubble
                        feltView.offset(y: 6)
                    }

                HStack(spacing: 6) {
                    scoreText
                    if let trump = table.trump { //named trump rides next to the score
                        Image(systemName: trump.sfSymbolName)
                            .foregroundStyle(trump == .hearts || trump == .diamonds ? Color.lossRed : Color.black)
                            .padding(4)
                            .background(Circle().fill(.white))
                    }
                }
                .font(.system(.subheadline, design: .serif, weight: .semibold))
                .dynamicTypeSize(...Self.scoreLimit)
                .padding(.horizontal, 10)
                .padding(.vertical, 2)
                .background(Capsule().fill(Color.black.opacity(0.45))) //the ends of the fan reach down here: the line stays readable over them
                .padding(.horizontal, 8)
            }

            CaptionTextView(isWaiting: false, altText: caption, altTextIsLocalized: true, isFinalOverride: gameOver)
        }
        .onAppear {
            if playerWon {
                WinTracker.shared.recordWinOnce(for: "Euchre", sessionID: gameState.sessionID)
            }
        }
        .background( //for measuring & reporting the view height
            GeometryReader { geometry in
                Color.clear
                    .onAppear {
                        onHeightChange?(geometry.size.height)
                    }
                    .onChange(of: geometry.size.height) { _, newHeight in
                        onHeightChange?(newHeight)
                    }
            }
        )
        .background(FeltBackgroundView())
        .accessibilityElement(children: .ignore)
        .accessibilityAddTraits(.isButton)
        .accessibilityLabel(Text("Euchre game", comment: "Voice Control input label – Euchre game transcript bubble"))
        .accessibilityValue(Text(verbatim: spokenSummary))
        .accessibilityInputLabels([
            Text("Euchre", comment: "Voice Control input label – Euchre game transcript bubble"),
            Text("Card Game", comment: "Voice Control input label – generic phrase for a card game"),
            Text("Euchre game", comment: "Voice Control input label – Euchre game transcript bubble"),
            Text("Euchre card game", comment: "Voice Control input label – Euchre game transcript bubble"),
            Text("Open card game", comment: "Voice Control input label – open the card game from the transcript bubble"),
        ])
    }
}

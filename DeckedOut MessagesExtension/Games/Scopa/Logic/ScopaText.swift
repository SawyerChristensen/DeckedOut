//
//  ScopaText.swift
//  DeckedOut
//
//  What Scopa says in words: the seat and team names its views share, the hint for a raised card, the summary
//  that goes out with each message (the whole group's notification), and what VoiceOver hears as each step
//  lands. Foundation and UIKit only, like the manager, so the table harness builds it.
//

import Foundation
import UIKit

extension ScopaManager {

    // MARK: - Names

    /// A team's index counted from the viewer's own team (0), which drives its colour and glyph.
    func relativeTeam(ofTeam team: Int) -> Int {
        let count = displayTable.teamCount
        return (team - viewerTeam + count) % count
    }

    func relativeTeam(ofSeat seat: Int) -> Int {
        relativeTeam(ofTeam: displayTable.team(of: seat))
    }

    /// Seat names are relative to the viewer; someone watching without a seat sees the seats by number.
    func seatName(_ seat: Int) -> String {
        Self.seatName(seat, playerCount: playerCount, viewerSeat: mySeat)
    }

    /// `viewerSeat` is nil for a group member watching without a seat.
    static func seatName(_ seat: Int, playerCount: Int, viewerSeat: Int?) -> String {
        guard let viewerSeat else { return String(localized: "Player \(seat + 1)", comment: "Seat name shown to a group member watching a game they have no seat in. %lld is the seat number") }
        let offset = (seat - viewerSeat + playerCount) % playerCount
        switch (offset, playerCount) {
        case (0, _):     return String(localized: "You", comment: "Seat name for the local player")
        case (1, 2):     return String(localized: "Opponent", comment: "Seat name for the only other player in a two-player game")
        case (1, _):     return String(localized: "Left Opponent", comment: "Seat name for the opponent on the player's left (next to play after them)")
        case (2, 4):     return String(localized: "Partner", comment: "Seat name for the teammate sitting across the table")
        default:         return String(localized: "Right Opponent", comment: "Seat name for the opponent on the player's right (plays just before them)")
        }
    }

    /// Scoreboard label for a team. Two and three players play for themselves, so a team is a seat; four pair up.
    func teamLabel(_ team: Int) -> String {
        Self.teamLabel(team, playerCount: playerCount, viewerSeat: mySeat)
    }

    static func teamLabel(_ team: Int, playerCount: Int, viewerSeat: Int?) -> String {
        guard playerCount == 4 else { return seatName(team, playerCount: playerCount, viewerSeat: viewerSeat) }
        guard let viewerSeat else {
            return String(localized: "Team \(team + 1)", comment: "Scoreboard label for a partnership, shown to a watcher. %lld is 1 or 2")
        }
        return team == viewerSeat % 2
            ? String(localized: "Your Team", comment: "Scoreboard label for the player's partnership")
            : String(localized: "Opponents", comment: "Scoreboard label for the other partnership")
    }

    /// Said under the Join button and on the invite of a four-seat table: seats go out in the order people join and
    /// partners sit across, so the order is what decides the teams.
    static var teamsNote: String {
        String(localized: "Teams: 1st and 3rd to join against 2nd and 4th", comment: "Note under the Join button and on the invite bubble of a four-player game played in two teams. Players are numbered in the order they joined, the one who started the game being 1st; partners are 1st with 3rd and 2nd with 4th")
    }

    /// The teams in scoreboard order: the viewer's own first, then clockwise.
    var teamsFromViewer: [Int] {
        (0..<displayTable.teamCount).map { (viewerTeam + $0) % displayTable.teamCount }
    }

    static func cardName(_ card: Card) -> String {
        String(format: String(localized: "%@ of %@", comment: "Voice Control card name, e.g. Queen of Hearts"), card.rank.localizedName, card.suit.localizedName)
    }

    /// A card's name with what it counts for where its face doesn't say ("Jack of Clubs: 8"), for VoiceOver.
    static func spokenCardName(_ card: Card) -> String {
        switch card.rank {
        case .ace, .jack, .queen, .king: return labeled(cardName(card), "\(scopaValue(card))")
        default: return cardName(card)
        }
    }

    static func labeled(_ label: String, _ value: String) -> String {
        String(format: String(localized: "%@: %@", comment: "VoiceOver announcement joining a name and what it has, e.g. 'Your Team: 7'"), label, value) //put in by format: a line that interpolates both has no letter of its own, and Arabic and Hebrew would read it left to right
    }

    /// VoiceOver label for a face-down hand.
    static func cardsLabel(_ owner: String, _ count: Int) -> String {
        String(localized: "\(owner). Cards: \(count)", comment: "VoiceOver label for a face-down hand. %@ is whose it is (e.g. Opponent), %lld how many cards it holds")
    }

    /// Several things in one breath ("3 of Clubs and 4 of Hearts"), joined the way the language does.
    static func listed(_ items: [String]) -> String {
        ListFormatter.localizedString(byJoining: items)
    }

    // MARK: - What the table is waiting for

    /// The Play button's word. A key of its own: the catalog's "Play" is the menu's, which starts a game, and some
    /// languages use another verb for playing a card.
    static let playLabel = LocalizedStringResource("scopa.play", defaultValue: "Play", comment: "Scopa button that plays the raised card with the table cards picked for it. English is \"Play\"; kept apart from the menu's \"Play\", which starts a game: use the verb for playing a card")

    static var yourTurnText: String {
        String(localized: "Your turn!", comment: "Scopa VoiceOver announcement when the game is waiting on the local player")
    }

    /// What the player can do now, for the hint line: pick a card, or what the raised card will take.
    /// Nil when it isn't the viewer's turn.
    var selectionHint: String? {
        guard phase == .playPhase else { return nil }
        guard let card = selectedHandCard else {
            return String(localized: "Pick a card", comment: "Scopa prompt shown on the player's turn before a hand card is raised")
        }
        let options = legalOptionsForSelection
        if selectionMustTrail {
            return String(localized: "No capture — it stays on the table", comment: "Scopa hint shown when the raised card matches nothing on the table and will be left there")
        }
        if options.count == 1, options[0].count == 1 {
            return String(localized: "Take \(Self.cardName(options[0][0]))", comment: "Scopa hint shown when the raised card must capture the one table card of the same value. %@ is that card's name, e.g. Jack of Clubs")
        }
        if options.allSatisfy({ $0.count == 1 }) {
            return String(localized: "Choose which card to take", comment: "Scopa hint shown when the raised card matches more than one table card of the same value and the player picks which one it captures")
        }
        return String(localized: "Take cards that add up to \(scopaValue(card))", comment: "Scopa hint shown when the raised card captures table cards that add up to its value. %lld is that value")
    }

    /// "Waiting for Left Opponent…": who the table is waiting on while it isn't the viewer. Nil in the lobby, at the
    /// viewer's own turn and once the game is over.
    var waitingStatus: String? {
        guard lobbyIsFull, !displayTable.isOver else { return nil }
        return Self.waitingStatus(for: displayTable, viewerSeat: mySeat)
    }

    /// Who won, worded for whoever is looking: "You won!", "Left Opponent won!", "Your opponents won!", and for
    /// someone watching, "Player 2 won!". Nil until the end of the game has been shown.
    var winnerText: String? {
        guard displayIsGameOver, let winner = displayTable.winningTeam else { return nil }
        return Self.winnerText(winner, playerCount: playerCount, viewerSeat: mySeat)
    }

    /// `viewerSeat` is nil for a group member watching without a seat.
    static func winnerText(_ team: Int, playerCount: Int, viewerSeat: Int?) -> String {
        if playerCount == 4 {
            guard let viewerSeat else {
                return String(localized: "Team \(team + 1) won!", comment: "Win headline shown to a watcher of a partnership game. %lld is the team number, 1 or 2")
            }
            return team == viewerSeat % 2
                ? String(localized: "Your team won!", comment: "Win headline when the player's partnership won the game")
                : String(localized: "Your opponents won!", comment: "Win headline when the other partnership won the game")
        }
        if team == viewerSeat {
            return String(localized: "You won!", comment: "Win headline when the local player won the game")
        }
        if playerCount == 2, viewerSeat != nil {
            return String(localized: "Your opponent won!", comment: "Win headline when the only other player won the game")
        }
        return String(localized: "\(seatName(team, playerCount: playerCount, viewerSeat: viewerSeat)) won!", comment: "Win headline when another seat won the game. %@ is the seat name, e.g. Left Opponent or Player 2 (never the word You)")
    }

    /// Every side's score with its name, the viewer's first: the rows of the win screen.
    var finalScoreLines: [String] {
        Self.scoreLines(for: displayTable, viewerSeat: mySeat)
    }

    static func scoreLines(for table: ScopaTable, viewerSeat: Int?) -> [String] {
        let first = table.team(of: viewerSeat ?? 0)
        return (0..<table.teamCount).map { offset in
            let team = (first + offset) % table.teamCount
            return labeled(teamLabel(team, playerCount: table.playerCount, viewerSeat: viewerSeat), "\(table.scores[team])")
        }
    }

    /// "Waiting for Left Opponent…", seen from a seat (nil for a watcher); nil when nobody is being waited on.
    static func waitingStatus(for table: ScopaTable, viewerSeat: Int?) -> String? {
        guard let actor = table.actor, actor != viewerSeat else { return nil }
        return String(localized: "Waiting for \(seatName(actor, playerCount: table.playerCount, viewerSeat: viewerSeat))…", comment: "Scopa note in the utility row while another seat is playing. %@ is that seat's name, e.g. Left Opponent")
    }

    // MARK: - The message summary

    /// A short, neutral account of a play for the notification everyone in the chat gets.
    static func moveSummary(for decision: ScopaDecision, steps: [ScopaStep]) -> String {
        let card = decision.card
        let madeScopa = steps.contains { step in
            if case .captured(_, _, _, let scopa) = step.event { return scopa }
            return false
        }
        if madeScopa {
            return String(localized: "Scopa!", comment: "Scopa banner shown when a capture sweeps every card off the table")
        }
        switch decision.captures.count {
        case 0:
            return String(localized: "Played \(card.rank.localizedName) of \(card.suit.localizedName)", comment: "Scopa message summary after leaving a card on the table. The first %@ is the rank, the second the suit, e.g. Played Queen of Hearts")
        case 1:
            return tookText(cardName(decision.captures[0]), with: card)
        default:
            return String(localized: "Took \(decision.captures.count) cards with \(cardName(card))", comment: "Scopa message summary after capturing several table cards. %lld is how many were taken (2 or more), %@ the card played to take them, e.g. Took 3 cards with King of Clubs")
        }
    }

    private static func tookText(_ taken: String, with card: Card) -> String {
        String(localized: "Took \(taken) with \(cardName(card))", comment: "Scopa message summary and VoiceOver announcement after a capture. The first %@ is the card or list of cards taken from the table, the second the card played to take them, e.g. Took 7 of Diamonds with 7 of Clubs")
    }

    // MARK: - VoiceOver

    /// What a step that has just landed sounds like: who played or took what, a scopa, the cards a deal brought,
    /// and that it is the player's turn once nothing is left to show. A scored round is read from its results
    /// panel and the end of the game from the win screen. Each entry is spoken on its own.
    ///
    /// `isLive` is true for a step the player's own tap has just queued: a card of theirs then needs no telling.
    /// The same play shown on a later open (they closed before it was shown, as the extension does on every send
    /// with VoiceOver on) is told, and in their own person: "Left Opponent: Took ..." is a name and what that
    /// seat did, which after "You" would be the wrong verb in most languages. The cards left on the table go to
    /// the last seat to capture without anyone tapping, so that is told either way.
    func announcements(for step: ScopaStep, isLive: Bool = false) -> [String] {
        var parts: [String] = []
        switch step.event {
        case .roundBegan(_, let roundNumber):
            parts.append(String(localized: "Round \(roundNumber + 1)", comment: "Scopa VoiceOver announcement when a new round is dealt. %lld is the round number, 1-based"))
            parts += handAnnouncement
        case .trailed(let seat, let card):
            if seat != mySeat {
                // Not the message summary's "Played %@ of %@": that one is the sender speaking and some languages put
                // it in the first person, which after another seat's name says the listener's opponent is "I".
                parts.append(Self.labeled(seatName(seat), String(localized: "Played \(Self.cardName(card))", comment: "Scopa VoiceOver announcement after another player leaves a card on the table. It follows that player's name and a colon, e.g. 'Left Opponent: Played Queen of Hearts', so it must not be in the first person. %@ is the card's name")))
            } else if !isLive {
                parts.append(String(localized: "You played \(Self.cardName(card))", comment: "Scopa VoiceOver announcement when the game shows the listener a card they themselves left on the table earlier (they closed the game before it was shown). %@ is the card's name, e.g. You played Queen of Hearts"))
            }
        case .captured(let seat, let card, let taken, let scopa):
            let cards = Self.listed(taken.map(Self.cardName))
            if seat != mySeat {
                parts.append(Self.labeled(seatName(seat), Self.tookText(cards, with: card)))
            } else if !isLive {
                parts.append(String(localized: "You took \(cards) with \(Self.cardName(card))", comment: "Scopa VoiceOver announcement when the game shows the listener a capture they themselves made earlier (they closed the game before it was shown). The first %@ is the card or list of cards they took from the table, the second the card they played to take them, e.g. You took 7 of Diamonds with 7 of Clubs"))
            }
            if scopa {
                parts.append(String(localized: "Scopa!", comment: "Scopa banner shown when a capture sweeps every card off the table"))
            }
        case .dealt:
            parts += handAnnouncement
        case .sweptRemaining(let seat, _):
            if seat == mySeat {
                parts.append(String(localized: "You took the cards left on the table", comment: "Scopa VoiceOver announcement at the end of a round, when the listener was the last player to capture and so takes whatever is still on the table"))
            } else {
                parts.append(Self.labeled(seatName(seat), String(localized: "Took the cards left on the table", comment: "Scopa VoiceOver announcement at the end of a round: the last player to capture takes whatever is still on the table. Follows the player's name and a colon, e.g. 'Left Opponent: Took the cards left on the table'")))
            }
        case .roundScored, .gameOver:
            break
        }
        parts += turnAnnouncements
        return parts
    }

    /// The viewer's cards after a deal, which arrive without anyone doing anything.
    private var handAnnouncement: [String] {
        let hand = displayedHand
        guard !hand.isEmpty else { return [] }
        return [Self.labeled(String(localized: "Your Hand", comment: "Scopa VoiceOver announcement after a deal, in front of the list of the player's new cards"), Self.listed(hand.map(Self.spokenCardName)))]
    }

    var turnAnnouncements: [String] {
        phase == .playPhase ? [Self.yourTurnText] : []
    }

    /// Queues a VoiceOver announcement at low priority so rapid events line up instead of cutting each other off.
    static func postAnnouncement(_ text: String?) {
        guard let text, !text.isEmpty, UIAccessibility.isVoiceOverRunning else { return }
        UIAccessibility.post(notification: .announcement, argument: NSAttributedString(
            string: text,
            attributes: [.accessibilitySpeechAnnouncementPriority: UIAccessibilityPriority.low]))
    }
}

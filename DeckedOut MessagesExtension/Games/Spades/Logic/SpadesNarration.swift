//
//  SpadesNarration.swift
//  DeckedOut
//
//  What Spades says about a move in words: the seat names, the summary that goes out with each message
//  (the whole group's notification) and what VoiceOver hears as each step lands. Foundation and UIKit
//  only, like the manager, so the table harness builds it.
//

import Foundation
import UIKit

extension SpadesManager {

    // MARK: - Names

    /// Seat names are relative to the viewer. Someone watching without a seat sees the players numbered in the order
    /// they joined, which is how the invite and the rules name the teams ("1st and 3rd to join against 2nd and 4th").
    func seatName(_ seat: Int) -> String { Self.seatName(seat, viewerSeat: mySeat) }

    /// The seats in the order they are taken: whoever started the game first, the seat that bids first last.
    static let joinOrder = SeatedLobby.claimOrder(seatCount: 4, firstActor: SpadesTable.newGame(seed: 0).actor ?? 1)

    static func seatName(_ seat: Int, viewerSeat: Int?) -> String {
        guard let viewerSeat else {
            let number = (joinOrder.firstIndex(of: seat) ?? seat) + 1
            return String(localized: "Player \(number)", comment: "Spades seat name shown to a group member watching a game they have no seat in. %lld is the player's number in the order they joined, 1 to 4")
        }
        switch (seat - viewerSeat + 4) % 4 {
        case 0:  return String(localized: "You", comment: "Spades seat name for the local player")
        case 1:  return String(localized: "Left Opponent", comment: "Spades seat name for the opponent on the player's left (next to play after them)")
        case 2:  return String(localized: "Partner", comment: "Spades seat name for the teammate sitting across the table")
        default: return String(localized: "Right Opponent", comment: "Spades seat name for the opponent on the player's right (plays just before them)")
        }
    }

    /// A partnership as someone without a seat knows it, by number: the 1st and 3rd to join are "Team 1".
    static func teamName(_ team: Int) -> String {
        String(localized: "Team \(team + 1)", comment: "Spades score board lane for a partnership, shown to a watcher. %lld is 1 or 2")
    }

    static func cardName(_ card: Card) -> String {
        String(format: String(localized: "%@ of %@", comment: "Voice Control card name, e.g. Queen of Hearts"), card.rank.localizedName, card.suit.localizedName)
    }

    static func bidName(_ bid: SpadesBid) -> String {
        switch bid {
        case .nilBid:        return String(localized: "Nil", comment: "Spades: a bid to take no tricks at all")
        case .tricks(let n): return String(localized: "Bid \(n)", comment: "Spades label for what a seat bid this hand. %lld is the number of tricks, 1 to 13")
        }
    }

    static func labeled(_ label: String, _ value: String) -> String {
        String(format: String(localized: "%@: %@", comment: "Spades VoiceOver announcement joining a name and what it has, e.g. 'Your Team: 210'"), label, value) //put in by format: a line that interpolates both has no letter of its own, and Arabic and Hebrew would read it left to right
    }

    /// Said under the Join button and on the invite: seats go out in the order people join and partners sit across,
    /// so the order is what decides the teams.
    static var teamsNote: String {
        String(localized: "Teams: 1st and 3rd to join against 2nd and 4th", comment: "Note under the Join button and on the invite bubble of a four-player game played in two teams. Players are numbered in the order they joined, the one who started the game being 1st; partners are 1st with 3rd and 2nd with 4th")
    }

    /// Whose bid or card `table` is waiting for, named by its place at the viewer's table; nil when it is the
    /// viewer's own or nobody's, and for someone with no seat (nobody is waiting on a watcher). With three other
    /// seats and a partner among them, "waiting for opponents" would be wrong half the time. One whole sentence a
    /// seat: a name dropped into "Waiting for %@…" comes out as "En attente de Adversaire de gauche…".
    static func waitingStatus(for table: SpadesTable, viewerSeat: Int?) -> String? {
        guard let viewerSeat, let actor = table.actor, actor != viewerSeat else { return nil }
        switch (actor - viewerSeat + 4) % 4 {
        case 1:  return String(localized: "Waiting for Left Opponent…", comment: "Spades: shown in the game's button row and as the bubble's caption while the opponent on the player's left (next to play after them) is to bid or play. A whole sentence: word it as your language would")
        case 2:  return String(localized: "Waiting for Partner…", comment: "Spades: shown in the game's button row and as the bubble's caption while the player's partner (the teammate across the table) is to bid or play. A whole sentence: word it as your language would")
        default: return String(localized: "Waiting for Right Opponent…", comment: "Spades: shown in the game's button row and as the bubble's caption while the opponent on the player's right (plays just before them) is to bid or play. A whole sentence: word it as your language would")
        }
    }

    // MARK: - The message summary

    /// A short, neutral account of a turn for the notification everyone in the chat gets: its last decision, which
    /// is the card or bid the table is now looking at (a trick's winner leads in the same turn).
    func moveSummary(for decisions: [SpadesDecision]) -> String? {
        switch decisions.last {
        case .bid(.nilBid)?:
            return String(localized: "Bid Nil", comment: "Spades message summary after a player bids Nil (to take no tricks at all)")
        case .bid(.tricks(let count))?:
            return String(localized: "Bid \(count)", comment: "Spades label for what a seat bid this hand. %lld is the number of tricks, 1 to 13")
        case .play(let card)?:
            return String(localized: "Played \(card.rank.localizedName) of \(card.suit.localizedName)", comment: "Spades message summary after playing a card to the trick. The first %@ is the rank, the second the suit, e.g. Played Queen of Hearts")
        case nil:
            return nil
        }
    }

    // MARK: - The result

    /// Who won, said to a team rather than to one player. Someone watching hears the teams by number, as the score
    /// board names them. The win screen's line, the score board's spoken result and the VoiceOver announcement.
    func winnerText(forTeam team: Int) -> String { Self.winnerText(forTeam: team, viewerSeat: mySeat) }

    static func winnerText(forTeam team: Int, viewerSeat: Int?) -> String {
        guard let viewerSeat else {
            return String(localized: "Team \(team + 1) won!", comment: "Spades result for someone watching a finished game they had no seat in: what VoiceOver hears as the game ends and reads on the score board. %lld is the winning team's number, 1 or 2 (a name, not a count)")
        }
        return team == viewerSeat % 2
            ? String(localized: "Your team won!", comment: "Spades win screen line under the final score when the player's partnership won")
            : String(localized: "Your opponents won!", comment: "Spades win screen line under the final score when the other partnership won")
    }

    // MARK: - VoiceOver

    /// What a step that has just landed sounds like: who bid or played what, who took the trick, who won the game,
    /// and that it is the player's turn once nothing is left to show. A scored hand is read from its results panel.
    func announcement(for step: SpadesStep) -> String? {
        var parts: [String] = []
        switch step.event {
        case .bid(let seat, let bid):
            parts.append(Self.labeled(seatName(seat), Self.bidName(bid)))
        case .played(let seat, let card):
            parts.append(Self.labeled(seatName(seat), Self.cardName(card)))
        case .trickWon(let seat, _):
            parts.append(seat == mySeat
                ? String(localized: "You won the trick", comment: "Spades VoiceOver announcement: the player took the trick that was just completed")
                : String(localized: "\(seatName(seat)) won the trick", comment: "Spades VoiceOver announcement: another seat took the trick that was just completed. %@ is the seat name, e.g. Partner or Left Opponent"))
        case .gameWon(let team):
            parts.append(winnerText(forTeam: team)) //nothing else says it aloud: the win screen waits to be found, and a watcher has none
        case .handScored, .newDeal:
            break
        }
        if phase == .biddingPhase || phase == .playPhase {
            parts.append(Self.yourTurnText)
        }
        return parts.isEmpty ? nil : parts.joined(separator: ". ")
    }

    /// What is left to say when the steps were skipped instead of heard: who won, or that the table is waiting on
    /// the player.
    var announcementAfterSkip: String? {
        if displayIsGameOver, let winner = displayTable.winningTeam { return winnerText(forTeam: winner) }
        return phase == .biddingPhase || phase == .playPhase ? Self.yourTurnText : nil
    }

    static var yourTurnText: String {
        String(localized: "Your turn!", comment: "Spades prompt and VoiceOver announcement when the game is waiting on the local player")
    }

    /// Queues a VoiceOver announcement at low priority so rapid events line up instead of cutting each other off.
    static func postAnnouncement(_ text: String?) {
        guard let text, !text.isEmpty, UIAccessibility.isVoiceOverRunning else { return }
        UIAccessibility.post(notification: .announcement, argument: NSAttributedString(
            string: text,
            attributes: [.accessibilitySpeechAnnouncementPriority: UIAccessibilityPriority.low]))
    }
}

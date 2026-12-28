//
//  EuchreText.swift
//  DeckedOut
//
//  Created by Sawyer Christensen on 9/20/26.
//

import Foundation
import UIKit

/// Player-facing Euchre strings and the seat/team helpers views share. Seat names are relative to the viewer.
/// Foundation and UIKit only: the manager words its own message summaries and VoiceOver announcements with these.
extension EuchreManager {

    /// A team's index counted from the viewer's own team (0), which drives its colour and glyph.
    func relativeTeam(ofSeat seat: Int) -> Int {
        (seat - viewerSeat + 4) % 2
    }

    func seatName(_ seat: Int) -> String { Self.seatName(seat, seenFrom: mySeat) }

    /// A seat's name for whoever is looking: relative to their own seat, or by number for someone with none.
    static func seatName(_ seat: Int, seenFrom viewer: Int?) -> String {
        guard let viewer else { return String(localized: "Player \(seat + 1)", comment: "Euchre seat name shown to a group member watching a game they have no seat in. %lld is the seat number") }
        switch ((seat - viewer) % 4 + 4) % 4 {
        case 0:  return String(localized: "You", comment: "Euchre seat name for the local player")
        case 1:  return String(localized: "Left Opponent", comment: "Euchre seat name for the opponent on the player's left (next to play after them)")
        case 2:  return String(localized: "Partner", comment: "Euchre seat name for the teammate sitting across the table")
        default: return String(localized: "Right Opponent", comment: "Euchre seat name for the opponent on the player's right (plays just before them)")
        }
    }

    /// Score board lane label for a team, counted from the viewer's team.
    func laneLabel(forRelativeTeam relative: Int) -> String {
        if mySeat == nil {
            return String(localized: "Team \((viewerSeat + relative) % 2 + 1)", comment: "Euchre score board lane for a partnership, shown to a watcher. %lld is 1 or 2")
        }
        return relative == 0
            ? String(localized: "Your Team", comment: "Euchre score board lane for the player's partnership")
            : String(localized: "Opponents", comment: "Euchre score board lane for the other partnership")
    }

    /// Tricks a team has won so far this hand, or nil outside the play.
    func tricksTaken(forTeam team: Int) -> Int? {
        let table = displayTable
        guard table.phase == .playing, (0...1).contains(team) else { return nil }
        return table.tricksWon[team] + table.tricksWon[team + 2]
    }

    /// The word on a maker's plate beside the trump glyph when they go alone.
    var aloneText: String {
        String(localized: "Alone", comment: "Euchre badge on the player who named trump and is playing without their partner")
    }

    /// The transient pill on a seat that declined the up-card or the chance to name trump.
    var passText: String { String(localized: Self.passLabel) }

    /// "Pass" as declining, under its own key so it isn't translated as Hearts' "Pass" (handing cards over).
    static let passLabel = LocalizedStringResource("euchre.pass", defaultValue: "Pass", comment: "Euchre: decline the up-card or the chance to name trump (button, pill, Voice Control label). English is \"Pass\"; kept apart from Hearts' \"Pass\", which hands cards over")

    /// The banner shown when all four seats passed twice and the hand is thrown in.
    var thrownInText: String { Self.thrownInText }

    static var thrownInText: String {
        String(localized: "Everyone passed", comment: "Euchre banner shown when every seat passed in both bidding rounds and the hand is redealt")
    }

    /// "Trump Spades", or "Trump Spades, alone".
    static func trumpText(_ trump: Suit, alone: Bool) -> String {
        alone
            ? String(localized: "Trump \(trump.localizedName), alone", comment: "Euchre VoiceOver: the suit a seat named as trump while going alone. %@ is the suit")
            : String(localized: "Trump \(trump.localizedName)", comment: "Euchre VoiceOver: the suit a seat named as trump. %@ is the suit")
    }

    /// VoiceOver text for what a seat has committed to: the trump they named, or nothing before that.
    func callText(forSeat seat: Int) -> String? {
        let table = displayTable
        guard table.maker == seat, let trump = table.trump else { return nil }
        return Self.trumpText(trump, alone: table.alone)
    }

    // MARK: - The result

    /// Who won, said to a team and not to one player: the win screen's headline, the banner someone watching reads,
    /// and what VoiceOver hears as the game ends. A watcher has no side, so the teams go by number, as on the score board.
    func winnerText(forTeam team: Int) -> String {
        if mySeat == nil {
            return String(localized: "Team \(team + 1) won!", comment: "Euchre banner shown to someone watching a finished game they had no seat in. %lld is the winning team's number, 1 or 2")
        }
        return team == myTeam
            ? String(localized: "Your team won!", comment: "Euchre win screen headline when the player's partnership reached the winning score")
            : String(localized: "Your opponents won!", comment: "Euchre win screen headline when the other partnership reached the winning score")
    }

    // MARK: - What the table is waiting for

    static var yourTurnText: String {
        String(localized: "Your turn!", comment: "Euchre prompt and VoiceOver announcement when the game is waiting on the local player")
    }

    /// One line for the utility row while the viewer has nothing to tap: who the table is waiting on, or why
    /// their own hand is dimmed. Nil in the lobby, while steps animate, at a bid or a discard (which have
    /// their own bars) and once the game is over. Someone watching reads whose move it is too, by seat number.
    var statusNote: String? {
        guard mySeat != nil || isWatching, lobbyIsFull, !isJoiningPhase, !requiresUpdate, !loadFailed else { return nil }
        switch phase {
        case .playPhase:
            return showsFollowSuitHint ? Self.followSuitHint : Self.yourTurnText
        case .idlePhase:
            if viewerIsSittingOut {
                return String(localized: "Your partner is going alone. You sit this hand out.", comment: "Euchre note shown for a whole hand to the player whose partner named trump and chose to play without them")
            }
            return Self.waitingStatus(for: displayTable, seenFrom: mySeat)
        default:
            return nil
        }
    }

    /// Why the card the player tapped wasn't played.
    static var followSuitHint: String {
        String(localized: "You must follow suit", comment: "Hint in the trick-taking games when the player taps a card of another suit while holding a card of the suit that was led")
    }

    /// Who the table is waiting on, worded for someone who isn't that seat: in the utility row, and under the
    /// message bubble. Nil when the move is the viewer's own or the game is over.
    static func waitingStatus(for table: EuchreTable, seenFrom viewer: Int?) -> String? {
        guard !table.isOver, let actor = table.actor, actor != viewer else { return nil }
        if table.phase == .dealerDiscard {
            return String(localized: "Dealer is discarding…", comment: "Euchre note shown to everyone but the dealer while the dealer picks a card to discard")
        }
        return String(localized: "Waiting for \(seatName(actor, seenFrom: viewer))…", comment: "Euchre note in the utility row and under the bubble while another seat is bidding or playing. %@ is that seat's name, e.g. Left Opponent")
    }

    /// What the bid bar is asking, said above it: round 1 offers the up-card's suit, round 2 any other.
    /// With "Go alone" switched on it says what that costs instead, since the toggle has no room to.
    var bidPrompt: String? {
        guard phase == .biddingPhase else { return nil }
        if pendingAlone {
            return String(localized: "Alone: your partner sits this hand out", comment: "Euchre note above the bidding buttons while the Go alone toggle is on")
        }
        if displayTable.phase == .biddingRound1, let suit = displayTable.upCard?.suit {
            return String(localized: "Make \(suit.localizedName) trump?", comment: "Euchre prompt above the bidding buttons in the first round: the player may make the face-up card's suit trump or pass. %@ is the suit")
        }
        return String(localized: "Name trump or pass", comment: "Euchre prompt above the bidding buttons in the second round: the player may name any other suit as trump or pass")
    }

    /// Round 1's one call button. The dealer takes the card into their own hand, so for them it isn't an order.
    var roundOneCallText: String {
        isDealer
            ? String(localized: "Pick it up", comment: "Euchre round 1 button shown to the dealer: makes the up-card's suit trump and takes the card into their own hand")
            : String(localized: "Order up", comment: "Euchre round 1 button that makes the up-card's suit trump and gives the dealer the card")
    }

    /// Said under the Join button and on the invite: seats go out in the order people join and partners sit across,
    /// so the order is what decides the teams.
    static var teamsNote: String {
        String(localized: "Teams: 1st and 3rd to join against 2nd and 4th", comment: "Euchre note under the Join button and on the invite bubble. Players are numbered in the order they joined, the one who started the game being 1st; partners are 1st with 3rd and 2nd with 4th")
    }

    static var dealerText: String {
        String(localized: "Dealer", comment: "Euchre: the player who dealt this hand (chip beside the hand, VoiceOver)")
    }

    /// VoiceOver value for another seat's plate: the trump it named, that it dealt, that it sits out, that the table waits on it.
    func plateValue(forSeat seat: Int) -> String {
        let table = displayTable
        var parts: [String] = []
        if let call = callText(forSeat: seat) { parts.append(call) }
        if seat == table.dealer { parts.append(Self.dealerText) }
        if seat == table.sitOut {
            parts.append(String(localized: "Sitting out", comment: "Euchre VoiceOver value for a seat whose partner is playing this hand alone"))
        } else if lobbyIsFull, pendingSteps.isEmpty, table.actor == seat {
            parts.append(String(localized: "Their turn", comment: "Euchre VoiceOver value for the seat the game is waiting on"))
        }
        return parts.joined(separator: ", ")
    }

    /// "Picked up Jack of Spades": the up-card the dealer took, which everyone saw.
    static func pickedUpText(_ card: Card) -> String {
        String(localized: "Picked up \(cardName(card))", comment: "Euchre: the dealer took the face-up card into their hand (message summary, VoiceOver). %@ is the card, e.g. Jack of Spades")
    }

    static func cardName(_ card: Card) -> String {
        String(format: String(localized: "%@ of %@", comment: "Voice Control card name, e.g. Queen of Hearts"), card.rank.localizedName, card.suit.localizedName)
    }

    static func labeled(_ label: String, _ value: String) -> String {
        String(format: String(localized: "%@: %@", comment: "Euchre VoiceOver announcement joining a name and what it has, e.g. 'Your Team: 7'"), label, value) //put in by format: a line that interpolates both has no letter of its own, and Arabic and Hebrew would read it left to right
    }

    /// VoiceOver label for a face-down hand.
    static func cardsLabel(_ owner: String, _ count: Int) -> String {
        String(localized: "\(owner). Cards: \(count)", comment: "Euchre VoiceOver label for a face-down hand. %@ is whose it is (e.g. Partner), %lld how many cards it holds")
    }

    // MARK: - The message summary

    /// What a turn did, in the sender's words and short enough for a notification: everyone in the conversation
    /// reads it for every move, whoever's turn comes next. `lastSteps` is what the turn's final decision did.
    static func moveSummary(of decisions: [EuchreDecision], lastSteps: [EuchreStep]) -> String? {
        // Naming trump is the news of a hand, even when the same turn went on (a dealer who calls also discards).
        for decision in decisions.reversed() {
            if case .call(let suit, let alone) = decision { return trumpText(suit, alone: alone) }
        }
        // Whoever plays the last card of a hand may be the first to bid on the next one, and a pass goes out in the
        // same message: the card is its news.
        let lastPlay = decisions.last { if case .play = $0 { return true } else { return false } }
        switch lastPlay ?? decisions.last {
        case .play(let card):
            return String(localized: "Played \(card.rank.localizedName) of \(card.suit.localizedName)", comment: "Euchre message summary after playing a card to the trick. The first %@ is the rank, the second the suit, e.g. Played Queen of Hearts")
        case .pass:
            let thrownIn = lastSteps.contains { if case .thrownIn = $0.event { return true } else { return false } }
            return thrownIn ? thrownInText : String(localized: passLabel)
        case .discard:
            // What the dealer threw away stays hidden; the card they picked up to get there is public.
            guard let card = lastSteps.last?.after.pickedUp else { return nil }
            return pickedUpText(card)
        case .call, nil:
            return nil
        }
    }

    // MARK: - VoiceOver

    /// What a step that has just landed sounds like, so what happened at the table is heard and not just seen: who
    /// passed, named trump, picked up or played what, who took the trick, who deals next, and that it is the
    /// player's turn once nothing is left to show, or who won. A scored hand is read from its results panel, which
    /// takes the focus.
    ///
    /// `justTapped` is true for a step the viewer's own tap has only now put on the table: their pass, call or
    /// card isn't read back to them. A step of the viewer's own seat that is being shown again (they closed the
    /// game before it had played out, as it always does on a send with VoiceOver on) is read as "You: …", like
    /// any seat's by its name.
    func announcements(for step: EuchreStep, justTapped: Bool = false) -> [String] {
        func isReadBack(_ seat: Int) -> Bool { justTapped && seat == mySeat }
        var parts: [String] = []
        switch step.event {
        case .passed(let seat):
            if !isReadBack(seat) { parts.append(Self.labeled(seatName(seat), passText)) }
        case .called(let seat, let suit, let alone, _):
            if !isReadBack(seat) { parts.append(Self.labeled(seatName(seat), Self.trumpText(suit, alone: alone))) }
        case .upCardTurnedDown:
            parts.append(Self.labeled(Self.upCardText, Self.turnedDownText))
        case .pickedUp(let seat, let card):
            parts.append(Self.labeled(seatName(seat), Self.pickedUpText(card)))
        case .thrownIn:
            parts.append(thrownInText)
        case .played(let seat, let card):
            if !isReadBack(seat) { parts.append(Self.labeled(seatName(seat), Self.cardName(card))) }
        case .trickWon(let seat, _):
            parts.append(seat == mySeat
                ? String(localized: "You took the trick", comment: "Euchre VoiceOver announcement: the player took the trick that was just completed")
                : String(localized: "\(seatName(seat)) took the trick", comment: "Euchre VoiceOver announcement: another seat took the trick that was just completed. %@ is the seat name, e.g. Left Opponent"))
        case .newDeal(let dealer):
            parts.append(Self.labeled(Self.dealerText, seatName(dealer)))
            if let upCard = step.after.upCard { parts.append(Self.labeled(Self.upCardText, Self.cardName(upCard))) }
        case .gameWon(let team):
            parts.append(winnerText(forTeam: team)) //nothing else says it aloud: the win screen waits to be found, and a watcher has none
        case .discarded, .handScored:
            break
        }
        return parts + turnAnnouncements
    }

    /// "Your turn!" and what the turn is, once the queue has emptied onto the player's decision.
    var turnAnnouncements: [String] {
        switch phase {
        case .biddingPhase: return [Self.yourTurnText] + (bidPrompt.map { [$0] } ?? [])
        case .discardPhase: return [Self.yourTurnText, Self.discardPrompt]
        case .playPhase:    return [Self.yourTurnText]
        default:            return []
        }
    }

    /// Says that it is the player's turn, or who won, when no step landed to say it: the table opened with nothing
    /// left to show, or the Skip button jumped past the steps that would have. The view calls it when its step
    /// driver reaches the end of the queue without having shown anything.
    func announceStanding() {
        if displayIsGameOver, let winner = displayTable.winningTeam {
            Self.postAnnouncement(winnerText(forTeam: winner))
        } else {
            turnAnnouncements.forEach(Self.postAnnouncement)
        }
    }

    static var discardPrompt: String {
        String(localized: "Choose a card to discard", comment: "Euchre prompt shown to the dealer after picking up the up-card")
    }

    static var upCardText: String {
        String(localized: "Up-card", comment: "Euchre VoiceOver label for the face-up card the dealer may pick up during the first bidding round")
    }

    static var turnedDownText: String {
        String(localized: "Turned down", comment: "Euchre VoiceOver value for the up-card once every seat passed on it in the first bidding round")
    }

    /// Queues a VoiceOver announcement at low priority so rapid events line up instead of cutting each other off.
    static func postAnnouncement(_ text: String?) {
        guard let text, !text.isEmpty else { return }
        #if DEBUG
        simHeard(text) //the table testers have no VoiceOver to listen with: they read what it was handed (EuchreTableSim.swift)
        #endif
        guard UIAccessibility.isVoiceOverRunning else { return }
        UIAccessibility.post(notification: .announcement, argument: NSAttributedString(
            string: text,
            attributes: [.accessibilitySpeechAnnouncementPriority: UIAccessibilityPriority.low]))
    }
}

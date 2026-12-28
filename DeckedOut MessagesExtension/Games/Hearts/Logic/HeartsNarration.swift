//
//  HeartsNarration.swift
//  DeckedOut
//
//  What Hearts says about a move in words: the seat names, the summary that goes out with each message
//  (the whole group's notification), why a card was refused, and what VoiceOver hears as each step lands.
//  Foundation and UIKit only, like the manager, so the table harness builds it.
//

import Foundation
import UIKit

extension HeartsManager {

    // MARK: - Names

    /// A seat's position counted clockwise from the viewer (0 = the viewer), which drives its colour and glyph.
    func relativeSeat(of seat: Int) -> Int {
        (seat - viewerSeat + 4) % 4
    }

    func seatName(_ seat: Int) -> String {
        Self.seatName(seat, seenFrom: mySeat)
    }

    /// Seat names are relative to the viewer; someone watching without a seat sees the seats by number.
    static func seatName(_ seat: Int, seenFrom viewer: Int?) -> String {
        guard let viewer else { return String(localized: "Player \(seat + 1)", comment: "Hearts seat name shown to a group member watching a game they have no seat in. %lld is the seat number") }
        switch (seat - viewer + 4) % 4 {
        case 0:  return String(localized: "You", comment: "Hearts seat name for the local player")
        case 1:  return String(localized: "Left Opponent", comment: "Hearts seat name for the opponent on the player's left (next to play after them)")
        case 2:  return String(localized: "Opponent", comment: "Hearts seat name for the opponent sitting across the table")
        default: return String(localized: "Right Opponent", comment: "Hearts seat name for the opponent on the player's right (plays just before them)")
        }
    }

    static func cardName(_ card: Card) -> String {
        String(format: String(localized: "%@ of %@", comment: "Voice Control card name, e.g. Queen of Hearts"), card.rank.localizedName, card.suit.localizedName)
    }

    /// Put together with a format and not by interpolation, which sets each value apart with invisible marks in a
    /// right-to-left language: with nothing but a colon between them the line would then read left to right on screen.
    static func labeled(_ label: String, _ value: String) -> String {
        String(format: String(localized: "%@: %@", comment: "Hearts VoiceOver announcement joining a name and what it has or did, e.g. 'Left Opponent: Queen of Spades'"), label, value)
    }

    /// "1 point", "12 points": the catalog has the plural forms.
    static func pointsText(_ points: Int) -> String {
        String(localized: "\(points) points", comment: "Hearts: a number of penalty points, e.g. the points a seat captured in a hand. %lld is how many")
    }

    /// Several things in one breath ("Queen of Spades, 2 of Hearts and Ace of Clubs"), joined the way the language does.
    static func listed(_ items: [String]) -> String {
        ListFormatter.localizedString(byJoining: items)
    }

    // MARK: - What the table is waiting for

    /// Which way this hand's 3 cards go, as the prompt for whoever is choosing them; nil on a hold hand.
    var passPrompt: String? {
        switch passDirection {
        case .left:   return String(localized: "Pass 3 cards left", comment: "Hearts prompt: choose 3 cards to pass to the player on your left")
        case .right:  return String(localized: "Pass 3 cards right", comment: "Hearts prompt: choose 3 cards to pass to the player on your right")
        case .across: return String(localized: "Pass 3 cards across", comment: "Hearts prompt: choose 3 cards to pass to the player across the table")
        case .hold:   return nil
        }
    }

    /// Every fourth hand nobody passes. Said until that hand's first trick is done, so the missing pass doesn't look like a fault.
    var holdNote: String? {
        guard lobbyIsFull, displayTable.phase == .playing, displayTable.passDirection == .hold, displayTable.trickNumber == 0 else { return nil }
        return String(localized: "No passing this hand", comment: "Hearts note shown at the start of every fourth hand, on which no cards are passed")
    }

    static var yourTurnText: String {
        String(localized: "Your turn!", comment: "Hearts prompt and VoiceOver announcement when the game is waiting on the local player")
    }

    /// "Waiting for Left Opponent…": who the table is waiting on while it isn't the viewer. Nil in the lobby, at the
    /// viewer's own turn and once the game is over.
    var waitingStatus: String? {
        guard lobbyIsFull else { return nil }
        return Self.waitingStatus(for: displayTable, seenFrom: mySeat)
    }

    static func waitingStatus(for table: HeartsTable, seenFrom viewer: Int?) -> String? {
        guard !table.isOver, let actor = table.actor, actor != viewer else { return nil }
        return String(localized: "Waiting for \(seatName(actor, seenFrom: viewer))…", comment: "Hearts note in the utility row and under the bubble while another seat is passing or playing. %@ is that seat's name, e.g. Left Opponent")
    }

    /// Why the card the player tapped wasn't played, in a few words.
    static func hint(for refusal: HeartsPlayRefusal) -> String {
        switch refusal {
        case .mustLeadTwoOfClubs:
            return String(localized: "The 2 of Clubs leads", comment: "Hearts hint when the player taps another card while holding the 2 of clubs, which must open the hand")
        case .mustFollow:
            return String(localized: "You must follow suit", comment: "Hearts hint when the player taps a card of another suit while holding a card of the suit that was led")
        case .heartsNotBroken:
            return String(localized: "Hearts aren't broken yet", comment: "Hearts hint when the player tries to lead a heart before any heart has been played in the hand")
        case .noPointsOnFirstTrick:
            return String(localized: "No points on the first trick", comment: "Hearts hint when the player tries to play a heart or the Queen of Spades on the first trick of a hand")
        }
    }

    /// Who won, by seat: the win screen's headline, and what VoiceOver hears as the game ends. Nil until it is over.
    var winnerHeadline: String? {
        Self.winnerHeadline(of: displayTable, seenFrom: mySeat)
    }

    static func winnerHeadline(of table: HeartsTable, seenFrom viewer: Int?) -> String? {
        guard let winner = table.winningSeat else { return nil }
        return winner == viewer
            ? String(localized: "You won!", comment: "Hearts win screen headline when the local player has the lowest total")
            : String(localized: "\(seatName(winner, seenFrom: viewer)) won!", comment: "Hearts win screen headline when another seat has the lowest total. %@ is the seat name, e.g. Left Opponent or Player 2 (never the word You)")
    }

    // MARK: - The message summary

    static var passedText: String {
        String(localized: "Passed 3 cards", comment: "Hearts message summary and VoiceOver announcement after a player hands their 3 cards to another player")
    }

    /// A short, neutral account of a turn for the notification everyone in the chat gets: its last decision, which
    /// is the card the table is now looking at (a trick's winner leads in the same turn).
    func moveSummary(for decisions: [HeartsDecision]) -> String? {
        switch decisions.last {
        case .pass?:
            return Self.passedText
        case .play(let card)?:
            return String(localized: "Played \(card.rank.localizedName) of \(card.suit.localizedName)", comment: "Hearts message summary after playing a card to the trick. The first %@ is the rank, the second the suit, e.g. Played Queen of Hearts")
        case nil:
            return nil
        }
    }

    // MARK: - VoiceOver

    /// What a step that has just landed sounds like: who passed or played what, what came in the pass, who took the
    /// trick and what it cost them, who won the game, and that it is the player's turn once nothing is left to show.
    /// A scored hand is read from its results panel. Each entry is spoken on its own.
    ///
    /// `isLive` is true for a step the player's own tap has just queued: a card of theirs then needs no telling.
    /// The same card played back on a later open (they closed before it was shown, as the extension does on every
    /// send with VoiceOver on) is told like any other seat's, under the name "You", so that "You took the trick"
    /// has its card. Their own pass is never told: the hand says which cards are gone.
    func announcements(for step: HeartsStep, isLive: Bool = false) -> [String] {
        var parts: [String] = []
        switch step.event {
        case .passed(let seat):
            if seat != mySeat { parts.append(Self.labeled(seatName(seat), Self.passedText)) }
        case .exchanged(let received):
            if let seat = mySeat, received.indices.contains(seat), !received[seat].isEmpty {
                let cards = Self.listed(received[seat].map(Self.cardName))
                parts.append(Self.labeled(String(localized: "Received in the pass", comment: "Hearts VoiceOver value for a card in hand that came from another player in the pass"), cards))
            }
        case .played(let seat, let card):
            if seat != mySeat || !isLive { parts.append(Self.labeled(seatName(seat), Self.cardName(card))) }
        case .trickWon(let seat, _, let points):
            let taker = seat == mySeat
                ? String(localized: "You took the trick", comment: "Hearts VoiceOver announcement: the player took the trick that was just completed")
                : String(localized: "\(seatName(seat)) took the trick", comment: "Hearts VoiceOver announcement: another seat took the trick that was just completed. %@ is the seat name, e.g. Left Opponent")
            parts.append(taker)
            if points > 0 { parts.append(Self.pointsText(points)) }
        case .newDeal:
            if let holdNote { parts.append(holdNote) }
        case .gameWon:
            if let winnerHeadline { parts.append(winnerHeadline) }
        case .handScored:
            break
        }
        parts += turnAnnouncements
        return parts
    }

    /// "Your turn!", and which way to pass if that is what the turn is.
    var turnAnnouncements: [String] {
        switch phase {
        case .passingPhase: return [Self.yourTurnText] + (passPrompt.map { [$0] } ?? [])
        case .playPhase:    return [Self.yourTurnText]
        default:            return []
        }
    }

    /// Queues a VoiceOver announcement at low priority so rapid events line up instead of cutting each other off.
    static func postAnnouncement(_ text: String?) {
        guard let text, !text.isEmpty, UIAccessibility.isVoiceOverRunning else { return }
        UIAccessibility.post(notification: .announcement, argument: NSAttributedString(
            string: text,
            attributes: [.accessibilitySpeechAnnouncementPriority: UIAccessibilityPriority.low]))
    }
}

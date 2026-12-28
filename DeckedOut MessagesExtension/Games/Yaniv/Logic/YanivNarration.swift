//
//  YanivNarration.swift
//  DeckedOut
//
//  What Yaniv says about a move in words: the seat names, the prompts of a turn, the summary that goes out with
//  each message (the whole group's notification), and what VoiceOver hears as each step lands.
//  Foundation and UIKit only, like the manager, so the table harness builds it.
//

import Foundation
import UIKit

extension YanivManager {

    // MARK: - Names

    /// A seat's position counted clockwise from the viewer (0 = the viewer), which drives its colour and glyph.
    func relativeSeat(of seat: Int) -> Int {
        Self.relativeSeat(of: seat, playerCount: playerCount, viewerSeat: viewerSeat)
    }

    /// Total: each seat is brought round the table on its own before the two are compared, so no pair of numbers
    /// can overflow (a seat that reaches a bubble from a message could be any Int).
    static func relativeSeat(of seat: Int, playerCount: Int, viewerSeat: Int) -> Int {
        guard playerCount > 0 else { return 0 }
        return ((seat % playerCount - viewerSeat % playerCount) % playerCount + playerCount) % playerCount
    }

    func seatName(_ seat: Int) -> String {
        Self.seatName(seat, playerCount: playerCount, viewerSeat: mySeat)
    }

    /// Seat names are where the seat is drawn from the viewer's own, so the same word names the same plate all game
    /// (with five players the plates sit in two rows: the neighbours below, the two further round the table above).
    /// Someone watching without a seat sees the seats by number. Static so a transcript bubble, which has no manager
    /// bound to its own payload, names seats the same way.
    static func seatName(_ seat: Int, playerCount: Int, viewerSeat: Int?) -> String {
        guard let viewerSeat else {
            let number = relativeSeat(of: seat, playerCount: playerCount, viewerSeat: 0) + 1 //the seat itself, for every seat at the table
            return String(localized: "Player \(number)", comment: "Yaniv seat name shown to a group member watching a game they have no seat in. %lld is the seat number")
        }
        let relative = relativeSeat(of: seat, playerCount: playerCount, viewerSeat: viewerSeat)
        if relative == 0 { return String(localized: "You", comment: "Yaniv seat name for the local player") }
        if playerCount == 2 { return String(localized: "Opponent", comment: "Yaniv seat name for the other player in a 2-player game") }
        if relative == 1 { return String(localized: "Left Opponent", comment: "Yaniv seat name for the opponent on the player's left (next to play after them)") }
        if relative == playerCount - 1 { return String(localized: "Right Opponent", comment: "Yaniv seat name for the opponent on the player's right (plays just before them)") }
        if playerCount == 4 { return String(localized: "Opponent", comment: "Yaniv seat name for the opponent sitting across the table") }
        return relative == 2
            ? String(localized: "Top Left Opponent", comment: "Yaniv seat name in a 5-player game: the second opponent round the table, whose cards are drawn above the Left Opponent's")
            : String(localized: "Top Right Opponent", comment: "Yaniv seat name in a 5-player game: the third opponent round the table, whose cards are drawn above the Right Opponent's")
    }

    /// A joker has no `Card` to name, so it gets its own fixed word.
    static func cardName(_ card: YanivCard) -> String {
        guard let base = card.card else {
            return String(localized: "Joker", comment: "Voice Control/VoiceOver name for a Yaniv joker card")
        }
        return String(format: String(localized: "%@ of %@", comment: "Voice Control card name, e.g. Queen of Hearts"), base.rank.localizedName, base.suit.localizedName)
    }

    /// Several cards in one breath ("7 of Hearts, 7 of Clubs and Joker"), joined the way the language does.
    static func cardNames(_ cards: [YanivCard]) -> String {
        listed(cards.map(cardName))
    }

    /// Several things said as one ("Score: 40, Their turn"), joined the way the language does.
    static func listed(_ items: [String]) -> String {
        ListFormatter.localizedString(byJoining: items)
    }

    static func labeled(_ label: String, _ value: String) -> String {
        String(format: String(localized: "%@: %@", comment: "Yaniv VoiceOver announcement joining a name and what it has or did, e.g. 'Left Opponent: 5 cards'"), label, value) //put in by format: a line that interpolates both has no letter of its own, and Arabic and Hebrew would read it left to right
    }

    /// VoiceOver label for a face-down hand.
    static func cardsLabel(_ owner: String, _ count: Int) -> String {
        String(localized: "\(owner). Cards: \(count)", comment: "Yaniv VoiceOver label for a face-down hand. %@ is whose it is (e.g. Left Opponent), %lld how many cards it holds")
    }

    static func scoreText(_ score: Int) -> String {
        String(localized: "Score: \(score)", comment: "Yaniv: a seat's running score, on the table and for VoiceOver. %lld is the score")
    }

    static func handText(_ total: Int) -> String {
        String(localized: "Hand: \(total)", comment: "Yaniv: the point value of a hand, in the round results and beside the player's own score. %lld is the total")
    }

    /// "Round 3": rounds are counted from 1 for the player, from 0 in the table.
    static func roundText(_ roundNumber: Int) -> String {
        String(localized: "Round \(roundNumber + 1)", comment: "Yaniv caption showing the current round number, 1-based. %lld is the round")
    }

    static var eliminatedText: String {
        String(localized: "Eliminated", comment: "Yaniv: a seat whose score went over the limit and is out of the game")
    }

    static var gameOverText: String {
        String(localized: "Game over!", comment: "Caption under a finished game's bubble for someone who didn't win a group game")
    }

    // MARK: - What the table is waiting for

    static var yourTurnText: String {
        String(localized: "Your turn!", comment: "Yaniv VoiceOver announcement when the game is waiting on the local player")
    }

    /// "Waiting for Left Opponent…": who the table is waiting on while it isn't the viewer. Nil in the lobby, at the
    /// viewer's own turn and once the game is over.
    var waitingStatus: String? {
        guard lobbyIsFull else { return nil }
        return Self.waitingStatus(for: displayTable, seenFrom: mySeat)
    }

    static func waitingStatus(for table: YanivTable, seenFrom viewer: Int?) -> String? {
        guard !table.isOver, let actor = table.actor, actor != viewer else { return nil }
        return String(localized: "Waiting for \(seatName(actor, playerCount: table.playerCount, viewerSeat: viewer))…", comment: "Yaniv note in the utility row and under the bubble while another seat is playing. %@ is that seat's name, e.g. Left Opponent")
    }

    /// What the player is asked to do next, on the line over the button row: pick cards, finish a run, choose where to draw from,
    /// and then what the Play button will do. Nil when it isn't their turn.
    var turnPrompt: String? {
        guard phase == .playPhase else { return nil }
        switch selectionState {
        case .nothing:
            return String(localized: "Pick cards to discard", comment: "Yaniv prompt shown on the player's turn before any hand card is raised")
        case .unfinishedRun:
            return String(localized: "Add a card to finish the run", comment: "Yaniv prompt while the raised cards are part of a run (cards in a row in one suit) that needs at least one more card from the hand before it can be discarded")
        case .noCombo:
            return String(localized: "Not a valid combo", comment: "Yaniv hint shown when the raised cards don't form a single card, a matching-rank set, or a same-suit run")
        case .combo:
            if pendingSource == .stock { return Self.drawFromDeckText }
            return pendingPickupCard.map(Self.takeText)
                ?? Self.chooseDrawText
        }
    }

    /// The longest of the prompts, in every language the table is translated into: the room it takes is the room they all have.
    static var chooseDrawText: String {
        String(localized: "Tap the deck or a discarded card to draw", comment: "Yaniv prompt once the raised cards can be discarded: the player now chooses where their new card comes from by tapping the face-down deck, or the first or last card of the previous player's discard")
    }

    static var drawFromDeckText: String {
        String(localized: "Draw from the deck", comment: "Yaniv: the face-down deck is where the player's new card comes from. The button row says it once the deck is chosen, and it is the deck's VoiceOver hint")
    }

    static func takeText(_ card: YanivCard) -> String {
        String(localized: "Take \(cardName(card))", comment: "Yaniv: the player takes this card from the previous discard instead of drawing from the deck, e.g. 'Take Queen of Hearts'. %@ is the card's name")
    }

    /// Said to the player who called Yaniv and won the round, until their first discard of the next one sends it.
    static var unsentCallNote: String {
        String(localized: "Your Yaniv isn't sent yet. Discard to start the next round.", comment: "Yaniv notice to the player who just called Yaniv and won the round: they begin the next round, and the other players are only told once they make its first discard")
    }

    // MARK: - A scored round

    /// Who called, as the results panel's headline and for VoiceOver.
    func callHeadline(for result: YanivRoundResult) -> String {
        Self.callHeadline(callerSeat: result.callerSeat, playerCount: playerCount, viewerSeat: mySeat)
    }

    /// Static so a transcript bubble can say whose call ended the round its message carries.
    static func callHeadline(callerSeat: Int, playerCount: Int, viewerSeat: Int?) -> String {
        callerSeat == viewerSeat
            ? String(localized: "You called Yaniv!", comment: "Yaniv round results headline when the local player ended the round by calling Yaniv")
            : String(localized: "\(seatName(callerSeat, playerCount: playerCount, viewerSeat: viewerSeat)) called Yaniv!", comment: "Yaniv round results headline when another seat ended the round by calling Yaniv. %@ is the seat name, e.g. Left Opponent or Player 2 (never the word You)")
    }

    /// Why the caller is charged: said under the headline of a call that failed.
    static var asafText: String {
        String(localized: "Asaf! Another hand was as low or lower.", comment: "Yaniv round results line under the headline when the call failed: another player's hand total was equal to or less than the caller's, which is called Asaf and costs the caller 30 points")
    }

    /// Who won, by seat: the win screen's headline, and what VoiceOver hears as the game ends.
    var winnerHeadline: String {
        guard let winner = displayTable.winningSeat else {
            return String(localized: "The game has ended", comment: "Yaniv win screen headline for the rare case where every remaining seat is eliminated in the same round and nobody wins")
        }
        return winner == mySeat
            ? String(localized: "You won!", comment: "Yaniv win screen headline when the local player is the last one standing")
            : String(localized: "\(seatName(winner)) won!", comment: "Yaniv win screen headline when another seat is the last one standing. %@ is the seat name, e.g. Left Opponent or Player 2 (never the word You)")
    }

    /// Every seat's final score under the headline, the viewer's first. Above them, for a game whose last round put
    /// everyone left over the limit, how that was settled: a winner who is over the limit too needs explaining.
    var standingsLines: [String] {
        let table = displayTable
        var lines = (0..<playerCount).map { relative -> String in
            let seat = (viewerSeat + relative) % playerCount
            return Self.labeled(seatName(seat), "\(table.scores[seat])")
        }
        guard table.isOver else { return lines }
        let limit = table.rules.eliminationScore
        if let winner = table.winningSeat {
            if table.scores.indices.contains(winner), table.scores[winner] > limit {
                lines.insert(String(localized: "Everyone left went over \(limit), so the lowest score wins.", comment: "Yaniv win screen line, shown with the winner's name, for the rare game whose last round put every remaining player over the elimination score at once: the lowest of those players' scores won. %lld is that score, e.g. 200. Keep it short: it is shown on one line"), at: 0)
            }
        } else {
            lines.insert(String(localized: "Everyone went over \(limit), so nobody wins.", comment: "Yaniv win screen line for the rare game where the last round put every remaining player over the elimination score at once. %lld is that score, e.g. 200"), at: 0)
        }
        return lines
    }

    // MARK: - The message summary

    /// A short, neutral account of a turn for the notification everyone in the chat gets. A call comes first: it
    /// ended a round, and when the caller won it the message is also the first anyone else hears of that.
    func moveSummary(for decisions: [YanivDecision], calls: [YanivRoundResult]) -> String? {
        if let call = calls.last, call.handTotals.indices.contains(call.callerSeat), let total = call.handTotals[call.callerSeat] {
            return call.isAsaf
                ? String(localized: "Called Yaniv with \(total), but was beaten", comment: "Yaniv message summary: the sender called Yaniv and it failed (another hand was as low or lower). %lld is the sender's hand total")
                : String(localized: "Called Yaniv with \(total) and won the round", comment: "Yaniv message summary: the sender called Yaniv and won the round. %lld is the sender's hand total")
        }
        // What lies on the pile is what the next player may take from, so the cards are named, as they lie.
        guard let discard = decisions.last(where: { !$0.isYanivCall })?.discard, !discard.isEmpty else { return nil }
        return Self.discardedText(YanivTable.laidOrder(of: discard))
    }

    /// "Discarded 7 of Hearts", "Discarded 7 of Hearts, 7 of Clubs and Joker".
    static func discardedText(_ cards: [YanivCard]) -> String {
        String(localized: "Discarded \(cardNames(cards))", comment: "Yaniv: what a player just discarded, as the message summary everyone in the chat is notified with and for VoiceOver. %@ is the card, or the cards as a list, e.g. '7 of Hearts and 7 of Clubs'")
    }

    // MARK: - VoiceOver

    /// What a step that has just landed sounds like: what another seat discarded and where it drew from, the card
    /// the player drew, who called and whether it held, the new round, who won, and that it is the player's turn once
    /// nothing is left to show. A scored round's totals are read from its results panel. Each entry is spoken on its own.
    func announcements(for step: YanivStep) -> [String] {
        var parts: [String] = []
        switch step.event {
        case .discarded(let seat, let cards):
            if seat != mySeat {
                parts.append(Self.labeled(seatName(seat), Self.discardedText(cards)))
            }
        case .drew(let seat, let source, let card):
            if seat == mySeat {
                if source == .stock {
                    parts.append(String(localized: "You drew \(Self.cardName(card))", comment: "Yaniv VoiceOver announcement: the card the player just drew from the face-down deck. %@ is the card's name"))
                }
            } else if source == .stock {
                parts.append(Self.labeled(seatName(seat), String(localized: "Drew from the deck", comment: "Yaniv VoiceOver announcement: another seat took its new card from the face-down deck")))
            } else {
                parts.append(Self.labeled(seatName(seat), String(localized: "Took \(Self.cardName(card))", comment: "Yaniv VoiceOver announcement: another seat took this card from the previous discard instead of drawing from the deck. %@ is the card's name")))
            }
        case .stockReshuffled:
            parts.append(String(localized: "The discards were shuffled into a new deck", comment: "Yaniv VoiceOver announcement when the face-down deck ran out and the earlier discards were shuffled to replace it"))
        case .roundScored(let result):
            parts.append(callHeadline(for: result))
            if result.isAsaf { parts.append(Self.asafText) }
        case .roundBegan(let round, _):
            parts.append(Self.roundText(round))
            if let waitingStatus { parts.append(waitingStatus) } //who begins it, when that isn't the player
        case .gameOver:
            parts.append(winnerHeadline)
        }
        parts += turnAnnouncements
        return parts
    }

    /// "Your turn!" with what the hand is worth, and that a call still unsent needs its discard.
    var turnAnnouncements: [String] {
        guard phase == .playPhase else { return [] }
        return [Self.yourTurnText, Self.handText(myHandValue)] + (callAwaitingDiscard ? [Self.unsentCallNote] : [])
    }

    /// Queues a VoiceOver announcement at low priority so rapid events line up instead of cutting each other off.
    static func postAnnouncement(_ text: String?) {
        guard let text, !text.isEmpty else { return }
        #if DEBUG
        simHeard(text) //the table testers have no VoiceOver to listen with: they read what it was handed (YanivTableSim.swift)
        #endif
        guard UIAccessibility.isVoiceOverRunning else { return }
        UIAccessibility.post(notification: .announcement, argument: NSAttributedString(
            string: text,
            attributes: [.accessibilitySpeechAnnouncementPriority: UIAccessibilityPriority.low]))
    }
}

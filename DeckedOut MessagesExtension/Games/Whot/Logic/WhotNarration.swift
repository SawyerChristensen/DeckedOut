//
//  WhotNarration.swift
//  DeckedOut
//
//  What Whot says about a move in words: the seat and card names, the prompts of a turn, the notices over the
//  table, the summary that goes out with each message (the whole group's notification), and what VoiceOver hears
//  as each step lands. Foundation and UIKit only, like the manager, so the table harness builds it.
//

import Foundation
import UIKit

extension WhotManager {

    // MARK: - Names

    /// A seat's position counted clockwise from the viewer (0 = the viewer), which drives its colour and glyph.
    func relativeSeat(of seat: Int) -> Int {
        Self.relativeSeat(of: seat, playerCount: playerCount, viewerSeat: viewerSeat)
    }

    static func relativeSeat(of seat: Int, playerCount: Int, viewerSeat: Int) -> Int {
        guard playerCount > 0 else { return 0 }
        return ((seat - viewerSeat) % playerCount + playerCount) % playerCount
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
            return String(localized: "Player \(seat + 1)", comment: "Whot seat name shown to a group member watching a game they have no seat in. %lld is the seat number")
        }
        let relative = relativeSeat(of: seat, playerCount: playerCount, viewerSeat: viewerSeat)
        if relative == 0 { return String(localized: "You", comment: "Whot seat name for the local player") }
        if playerCount == 2 { return String(localized: "Opponent", comment: "Whot seat name for the other player in a 2-player game") }
        if relative == 1 { return String(localized: "Left Opponent", comment: "Whot seat name for the opponent on the player's left (next to play after them)") }
        if relative == playerCount - 1 { return String(localized: "Right Opponent", comment: "Whot seat name for the opponent on the player's right (plays just before them)") }
        if playerCount == 4 { return String(localized: "Opponent", comment: "Whot seat name for the opponent sitting across the table") }
        return relative == 2
            ? String(localized: "Top Left Opponent", comment: "Whot seat name in a 5-player game: the second opponent round the table, whose cards are drawn above the Left Opponent's")
            : String(localized: "Top Right Opponent", comment: "Whot seat name in a 5-player game: the third opponent round the table, whose cards are drawn above the Right Opponent's")
    }

    /// Voice Control/VoiceOver name for a card, e.g. "Circle 4", or "Whot" for a wild card.
    static func cardName(_ card: WhotCard) -> String {
        guard let suit = card.suit else {
            return String(localized: "Whot", comment: "Voice Control/VoiceOver name for a wild Whot card")
        }
        return String(localized: "\(suit.localizedName) \(card.number)", comment: "Voice Control/VoiceOver name for a Whot card, e.g. 'Circle 4'. %@ is the suit name (Circle/Triangle/Cross/Square/Star), %lld the number")
    }

    /// Several things in one breath ("Circle 4, Star 7 and Whot"), joined the way the language does.
    static func listed(_ items: [String]) -> String {
        ListFormatter.localizedString(byJoining: items)
    }

    static func labeled(_ label: String, _ value: String) -> String {
        String(format: String(localized: "%@: %@", comment: "Whot VoiceOver announcement joining a name and what it has, e.g. 'Left Opponent: 5 cards'"), label, value) //put in by format: a line that interpolates both has no letter of its own, and Arabic and Hebrew would read it left to right
    }

    /// VoiceOver label for a face-down hand.
    static func cardsLabel(_ owner: String, _ count: Int) -> String {
        String(localized: "\(owner). Cards: \(count)", comment: "Whot VoiceOver label for a face-down hand. %@ is whose it is (e.g. Left Opponent), %lld how many cards it holds")
    }

    // MARK: - What the table is waiting for

    static var yourTurnText: String {
        String(localized: "Your turn!", comment: "Whot VoiceOver announcement when the game is waiting on the local player")
    }

    static var theirTurnText: String {
        String(localized: "Their turn", comment: "Whot VoiceOver: the table is waiting on this seat to play or draw")
    }

    static var gameOverText: String {
        String(localized: "Game over!", comment: "Caption under a finished game's bubble for someone who didn't win a group game")
    }

    /// "Waiting for Left Opponent…": who the table is waiting on while it isn't the viewer. Nil in the lobby, at the
    /// viewer's own turn and once the game is over.
    var waitingStatus: String? {
        guard lobbyIsFull else { return nil }
        return Self.waitingStatus(for: displayTable, seenFrom: mySeat)
    }

    static func waitingStatus(for table: WhotTable, seenFrom viewer: Int?) -> String? {
        guard !table.isOver, let actor = table.actor, actor != viewer else { return nil }
        return String(localized: "Waiting for \(seatName(actor, playerCount: table.playerCount, viewerSeat: viewer))…", comment: "Whot note in the utility row and under the bubble while another seat is playing. %@ is that seat's name, e.g. Left Opponent")
    }

    /// "To pick up: 4": the cards a Pick Two or Pick Three has built up for whoever plays next.
    static func owedText(_ amount: Int) -> String {
        String(localized: "To pick up: \(amount)", comment: "Whot: how many cards the player whose turn it is must pick up for the 2s (Pick Two) or 5s (Pick Three) just played, unless they play another one. VoiceOver reads it for the pile and for that player. %lld is the number of cards")
    }

    /// Said to the player who owes a pick and holds the card that answers it, which they have to play.
    static func answerHint(for penalty: WhotPenalty) -> String {
        let number = penalty.kind == .pickTwo ? 2 : 5
        return String(localized: "Play a \(number) to pass the penalty on", comment: "Whot prompt on the player's turn when they owe a Pick Two or Pick Three and hold another card of the same number: playing it passes the cards to pick up on to the next player, with more added. %lld is the card's number, 2 or 5")
    }

    /// The Play button. A key of its own, because the catalog's "Play" is the menu's button that starts a game, and
    /// several languages word that differently from playing a card.
    static let playLabel = LocalizedStringResource("whot.play", defaultValue: "Play", comment: "Whot button that plays the raised card onto the pile. English is \"Play\"; kept apart from the menu's \"Play\", which starts a game: use the verb for playing a card")

    /// The Draw button: "Draw a card", or "Draw 4 cards" for a pick penalty.
    static func drawLabel(_ count: Int) -> String {
        count == 1
            ? String(localized: "Draw a card", comment: "Whot mode-bar button that draws one card, shown when the viewer has no legal play and no pick penalty is pending")
            : String(localized: "Draw \(count) cards", comment: "Whot button that picks up the cards owed for a Pick Two or Pick Three. %lld is how many, always 2 or more")
    }

    static var endsGameHint: String {
        String(localized: "The market can't cover this. It will end the game.", comment: "Whot warning shown over the Draw or Play button: the market (the face-down pile cards are drawn from) doesn't hold as many cards as this move makes someone pick up, so making it ends the game and the lowest hand wins")
    }

    static var lastCardText: String {
        String(localized: "Last card!", comment: "Whot: a player is down to one card. Shown over the table and on that player's cards, sent in the message summary and read by VoiceOver")
    }

    // MARK: - Notices

    static var marketRanOutText: String {
        String(localized: "The market ran out", comment: "Whot notice over the table when a card had to be picked up and the market (the face-down pile cards are drawn from) had none left, which ends the game")
    }

    /// What a step is worth saying over the table, if anything. `hasJustLanded` is true for the step that has just
    /// been committed, and false for one that was skipped over.
    func notice(for step: WhotStep, hasJustLanded: Bool = true) -> WhotNotice? {
        let after = step.after
        switch step.event {
        case .played(let seat, let card, _):
            guard !after.isOver else { return nil }
            // "Play again" is for a 1 that leaves the player deciding. A turn of theirs being played back (from a
            // payload, with the cards that followed still to come) would be asking for a card they played long ago.
            if seat == mySeat, card.number == 1, hasJustLanded, phase == .playPhase { return .holdOn }
            return after.hands.indices.contains(seat) && after.hands[seat].count == 1 ? .lastCard(seat: seat) : nil
        case .skipped(let seats):
            return .skipped(seats: seats)
        case .marketReshuffled:
            return .marketRefilled
        case .marketRanOut:
            return .marketRanOut
        case .dealt, .drew, .generalMarketDrawn, .gameOver:
            return nil
        }
    }

    /// What is still worth saying once a run of steps has been skipped instead of shown: the last of them that the
    /// settled table doesn't show by itself. Nothing once the game is over (the result says it).
    func notice(afterSkipping steps: [WhotStep]) -> WhotNotice? {
        let table = displayTable
        guard !table.isOver else { return nil }
        return steps.compactMap { step -> WhotNotice? in
            switch notice(for: step, hasJustLanded: false) {
            case .skipped(let seats)?:
                guard let mySeat, seats.contains(mySeat) else { return nil }
                return .skipped(seats: [mySeat])
            case .lastCard(let seat)?:
                return table.hands.indices.contains(seat) && table.hands[seat].count == 1 ? .lastCard(seat: seat) : nil
            case .marketRefilled?:
                return .marketRefilled
            case .holdOn?, .marketRanOut?, nil:
                return nil
            }
        }.last
    }

    /// What a notice says, a line for each thing: who was skipped, that a 1 gives another turn, that someone is on
    /// their last card, what became of the market.
    func lines(for notice: WhotNotice) -> [String] {
        switch notice {
        case .skipped(let seats):
            return seats.map { seat in
                seat == mySeat
                    ? String(localized: "You were skipped", comment: "Whot notice over the table when an 8 (Suspension) made the local player miss their turn")
                    : String(localized: "\(seatName(seat)) was skipped", comment: "Whot notice over the table when an 8 (Suspension) made another seat miss its turn. %@ is the seat name in its standalone form, e.g. Left Opponent or Player 2 (never the word You)")
            }
        case .holdOn:
            return [String(localized: "You played a 1: play again", comment: "Whot notice over the table after the local player plays a 1 (the card called Hold On): they take another turn straight away")]
        case .lastCard(let seat):
            return [seat == mySeat ? Self.lastCardText : Self.labeled(seatName(seat), Self.lastCardText)]
        case .marketRefilled:
            return [String(localized: "The played cards became a new market", comment: "Whot notice over the table when the market (the face-down pile cards are drawn from) ran out and the cards already played were shuffled to replace it. It happens once a game")]
        case .marketRanOut:
            return [Self.marketRanOutText]
        }
    }

    // MARK: - The result

    /// Who won, by seat: what the win screen and VoiceOver say as the game ends. Nil until it is over.
    var winnerHeadline: String? {
        guard displayTable.isOver, let winner = displayTable.winningSeat else { return nil }
        return winner == mySeat
            ? String(localized: "You won!", comment: "Whot win screen headline when the local player won")
            : String(localized: "\(seatName(winner)) won!", comment: "Whot win screen headline when another seat won. %@ is the seat name, e.g. Left Opponent or Player 2 (never the word You)")
    }

    /// Under the headline of a game that was settled by counting hands: why, what decided it if the lowest total is
    /// shared, and every seat's total, the viewer's first. Empty when somebody simply went out.
    var countLines: [String] {
        let table = displayTable
        guard table.endedOnCount else { return [] }
        let totals = (0..<playerCount).map { relative -> String in
            let seat = (viewerSeat + relative) % playerCount
            return Self.labeled(seatName(seat), table.handTotal(forSeat: seat).formatted())
        }
        return [Self.marketRanOutText, Self.lowestHandWinsText] + Self.tieBreakTexts(for: table) + totals
    }

    /// Why one of two equal lowest totals won (`WhotTable.countWinner`): the tie-breaks that told the winner from
    /// the others with that total, in the rules page's words. Nearly always one of the two, and none without a tie.
    static func tieBreakTexts(for table: WhotTable) -> [String] {
        guard let winner = table.winningSeat, table.hands.indices.contains(winner) else { return [] }
        let tied = table.hands.indices.filter { $0 != winner && table.handTotal(forSeat: $0) == table.handTotal(forSeat: winner) }
        var texts: [String] = []
        if tied.contains(where: { table.hands[$0].count > table.hands[winner].count }) {
            texts.append(String(localized: "If hands tie, fewer cards wins", comment: "Whot result line, under 'The lowest hand wins': two or more hands have the same lowest total, and the one with fewer cards won. The same words as in the last rules page"))
        }
        if tied.contains(where: { table.hands[$0].count == table.hands[winner].count }) {
            texts.append(String(localized: "If hands tie, the next player in turn wins", comment: "Whot result line, under 'The lowest hand wins': two or more hands have the same lowest total and as many cards, and the player whose turn comes first after the one who ended the game won. The same words as in the last rules page"))
        }
        return texts
    }

    static var lowestHandWinsText: String {
        String(localized: "The lowest hand wins", comment: "Whot result line, under 'The market ran out': the game ended because no card was left to pick up, so each hand's card numbers are added up and the lowest total wins. Each player's total is listed under it")
    }

    // MARK: - The message summary

    static func playedText(_ card: WhotCard, calledSuit: WhotSuit?) -> String {
        if card.isWhot, let calledSuit {
            return String(localized: "Played Whot and called \(calledSuit.localizedName)", comment: "Whot message summary and VoiceOver announcement after a wild Whot card is played. %@ is the shape the player named for the next card: Circle, Triangle, Cross, Square or Star")
        }
        return String(localized: "Played \(cardName(card))", comment: "Whot message summary and VoiceOver announcement after a card is played. %@ is the card's name, e.g. Circle 7")
    }

    /// "Drew 1 card", "Drew 4 cards": the catalog has the plural forms.
    static func drewText(_ count: Int) -> String {
        String(localized: "Drew \(count) cards", comment: "Whot message summary and VoiceOver announcement after a player picks up cards from the market. %lld is how many")
    }

    /// A short, neutral account of a turn for the notification everyone in the chat gets: its last decision, which
    /// is the card the table is now looking at (a Hold On is followed by another card in the same turn), or what
    /// was drawn. A sender left holding one card says so.
    func moveSummary(for decisions: [WhotDecision], drew: Int, after table: WhotTable) -> String? {
        switch decisions.last {
        case .play(let card, let calledSuit)?:
            let played = Self.playedText(card, calledSuit: calledSuit)
            guard !table.isOver, let seat = mySeat, table.hands.indices.contains(seat), table.hands[seat].count == 1 else { return played }
            return "\(played) · \(Self.lastCardText)"
        case .draw?:
            return drew > 0 ? Self.drewText(drew) : nil
        case nil:
            return nil
        }
    }

    // MARK: - VoiceOver

    /// What a step that has just landed sounds like: what a seat played and called, who was skipped, what the
    /// player picked up, what a pick now asks of them, who is on a last card, what became of the market, who won,
    /// and that it is the player's turn once nothing is left to show. Each entry is spoken on its own.
    /// `isLive` is true for a step the player's own tap has just queued: a card of theirs then needs no telling.
    /// Played back (the game was closed before the card had landed) it is told as theirs, "You: Played Circle 7".
    func announcements(for step: WhotStep, isLive: Bool = false) -> [String] {
        var parts: [String] = []
        let after = step.after
        switch step.event {
        case .dealt:
            break
        case .played(let seat, let card, let calledSuit):
            if seat != mySeat || !isLive { parts.append(Self.labeled(seatName(seat), Self.playedText(card, calledSuit: calledSuit))) }
        case .skipped, .marketReshuffled, .marketRanOut:
            break //the step's notice, below, says it
        case .generalMarketDrawn(let seats):
            if let mySeat, seats.contains(mySeat) { parts += drawAnnouncement(seat: mySeat, count: 1, in: after) }
        case .drew(let seat, let count):
            parts += drawAnnouncement(seat: seat, count: count, in: after)
        case .gameOver:
            if let winnerHeadline { parts.append(winnerHeadline) }
            // Played out, the step before this one has just said that the market ran out, and its notice is still
            // up: the count is told from its second line. Played back from this step alone, it is told whole.
            parts += self.notice == .marketRanOut ? Array(countLines.dropFirst()) : countLines
        }
        if let notice = notice(for: step) { parts += lines(for: notice) }
        parts += turnAnnouncements
        return parts
    }

    /// The player's own new cards by name (they are the last ones in the hand), another seat's by number.
    private func drawAnnouncement(seat: Int, count: Int, in table: WhotTable) -> [String] {
        guard seat == mySeat else { return [Self.labeled(seatName(seat), Self.drewText(count))] }
        guard table.hands.indices.contains(seat) else { return [] }
        let cards = table.hands[seat].suffix(count).map(Self.cardName)
        return [String(localized: "You drew \(Self.listed(cards))", comment: "Whot VoiceOver announcement: the card or cards the player just picked up from the market. %@ is the card's name, or the cards as a list, e.g. 'Circle 4 and Star 7'")]
    }

    /// "Your turn!", what a pick aimed at the player asks of them, and the warning shown over the button row when the
    /// draw they have to make would end the game.
    var turnAnnouncements: [String] {
        guard phase == .playPhase else { return [] }
        var parts = [Self.yourTurnText]
        if let penalty = penaltyOnViewer {
            parts.append(Self.owedText(penalty.amount))
            if !mustDrawForViewer { parts.append(Self.answerHint(for: penalty)) }
        }
        if nextTapEndsGameOnCount { parts.append(Self.endsGameHint) }
        return parts
    }

    /// What VoiceOver hears once a skip has settled, in place of everything the skipped steps would have said: the
    /// notice still standing, then where the skip landed. That is the player's turn, or, at the end of the game,
    /// who won and how the hands counted (what the `.gameOver` step says when it is played out).
    var announcementsAfterSkip: [String] {
        var parts = notice.map(lines(for:)) ?? []
        if let winnerHeadline { parts += [winnerHeadline] + countLines }
        return parts + turnAnnouncements
    }

    /// Queues a VoiceOver announcement at low priority so rapid events line up instead of cutting each other off.
    static func postAnnouncement(_ text: String?) {
        guard let text, !text.isEmpty, UIAccessibility.isVoiceOverRunning else { return }
        UIAccessibility.post(notification: .announcement, argument: NSAttributedString(
            string: text,
            attributes: [.accessibilitySpeechAnnouncementPriority: UIAccessibilityPriority.low]))
    }
}

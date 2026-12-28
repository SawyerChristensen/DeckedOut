//
//  IdiotNarration.swift
//  DeckedOut
//
//  What Idiot says about a move in words: the seat names and placings, what the pile asks for, the summary that
//  goes out with each message (the whole group's notification), and what VoiceOver hears as each step lands.
//  Foundation and UIKit only, like the manager, so the table harness builds it.
//

import Foundation
import UIKit

extension IdiotManager {

    // MARK: - Names

    /// A seat's position counted clockwise from the viewer (0 = the viewer), for 2-5 seats.
    func relativeSeat(of seat: Int) -> Int {
        (seat - viewerSeat + playerCount) % playerCount
    }

    /// Seat names are relative to the viewer: `You`, `Opponent`, `Left/Right Opponent` (the keys Hearts and Yaniv
    /// use). With 5 seats the two further round the table are named for where their plates are, in the row above
    /// the nearer two (`IdiotOpponentsView`). Someone watching without a seat sees every seat by number.
    func seatName(_ seat: Int) -> String {
        Self.seatName(seat, playerCount: playerCount, viewerSeat: mySeat)
    }

    /// The same for the bubble, which has a table and no session.
    static func seatName(_ seat: Int, playerCount: Int, viewerSeat: Int?) -> String {
        guard let viewerSeat, playerCount > 0 else {
            return String(localized: "Player \(seat + 1)", comment: "Idiot seat name shown to a group member watching a game they have no seat in. %lld is the seat number")
        }
        let relative = (seat - viewerSeat + playerCount) % playerCount
        if relative == 0 { return String(localized: "You", comment: "Idiot seat name for the local player") }
        switch playerCount {
        case 2:
            return String(localized: "Opponent", comment: "Idiot seat name for the other player in a 2-player game")
        case 3:
            return relative == 1
                ? String(localized: "Left Opponent", comment: "Idiot seat name for the opponent on the player's left (next to play after them)")
                : String(localized: "Right Opponent", comment: "Idiot seat name for the opponent on the player's right (plays just before them)")
        case 4:
            switch relative {
            case 1:  return String(localized: "Left Opponent", comment: "Idiot seat name for the opponent on the player's left (next to play after them)")
            case 2:  return String(localized: "Opponent", comment: "Idiot seat name for the opponent sitting across the table")
            default: return String(localized: "Right Opponent", comment: "Idiot seat name for the opponent on the player's right (plays just before them)")
            }
        default: // 5
            switch relative {
            case 1:  return String(localized: "Left Opponent", comment: "Idiot seat name for the opponent on the player's left (next to play after them)")
            case 4:  return String(localized: "Right Opponent", comment: "Idiot seat name for the opponent on the player's right (plays just before them)")
            case 2:  return String(localized: "Top Left Opponent", comment: "Idiot seat name in a 5-player game: the second opponent round the table, whose cards are drawn above the Left Opponent's")
            default: return String(localized: "Top Right Opponent", comment: "Idiot seat name in a 5-player game: the third opponent round the table, whose cards are drawn above the Right Opponent's")
            }
        }
    }

    /// "Place 1" for a seat already in `finishOrder`, nil while it's still playing.
    func placeLabel(forSeat seat: Int) -> String? {
        guard let index = displayTable.finishOrder.firstIndex(of: seat) else { return nil }
        return String(localized: "Place \(index + 1)", comment: "Idiot finished-seat badge: the order this seat went out in, 1 = first out (Idiot's own seat is always last). %lld is the place number")
    }

    /// The win screen's final placings, first out to the Idiot, e.g. "Place 1: Left Opponent".
    var placingLines: [String] {
        displayTable.finishOrder.compactMap { seat in
            placeLabel(forSeat: seat).map { Self.labeled($0, seatName(seat)) }
        }
    }

    static func cardName(_ card: Card) -> String {
        String(format: String(localized: "%@ of %@", comment: "Voice Control card name, e.g. Queen of Hearts"), card.rank.localizedName, card.suit.localizedName)
    }

    static func labeled(_ label: String, _ value: String) -> String {
        String(format: String(localized: "%@: %@", comment: "Idiot VoiceOver announcement joining a name and what it has, e.g. 'Left Opponent: 5 cards'"), label, value) //put in by format: a line that interpolates both has no letter of its own, and Arabic and Hebrew would read it left to right
    }

    /// VoiceOver label for a face-down hand.
    static func cardsLabel(_ owner: String, _ count: Int) -> String {
        String(localized: "\(owner). Cards: \(count)", comment: "Idiot VoiceOver label for a face-down hand. %@ is whose it is (e.g. Left Opponent), %lld how many cards it holds")
    }

    /// "1 card", "12 cards": the catalog has the plural forms.
    static func cardCountText(_ count: Int) -> String {
        String(localized: "\(count) cards", comment: "Idiot: a number of cards, e.g. how many the pile holds. %lld is how many")
    }

    /// Several things in one breath ("7 of Hearts, 7 of Spades and 7 of Clubs"), joined the way the language does.
    static func listed(_ items: [String]) -> String {
        ListFormatter.localizedString(byJoining: items)
    }

    // MARK: - What the table is waiting for

    /// What the pile asks of the next play, beside it: "Any card" on an empty pile or a 2, otherwise the top card's
    /// rank by name ("Queen or higher"), since no card says 12.
    static func requirementText(for table: IdiotTable) -> String {
        guard table.requirement != nil, let top = table.pile.last else {
            return String(localized: "Any card", comment: "Idiot pile requirement label: any card may be played, either the pile is empty or a 2 was just played")
        }
        return String(localized: "\(top.rank.localizedName) or higher", comment: "Idiot pile requirement label: the lowest rank the next play may be. %@ is that rank's name, e.g. 'Queen or higher', '7 or higher'")
    }

    static var yourTurnText: String {
        String(localized: "Your turn!", comment: "Idiot VoiceOver announcement when the game is waiting on the local player")
    }

    /// What Voice Control hears for the button that plays the raised cards. A key of Idiot's own: the catalog's
    /// "Play" belongs to the menu's start button, and is "Start" there in some languages.
    static let playLabel = LocalizedStringResource("idiot.play", defaultValue: "Play", comment: "Idiot Voice Control input label for the button that plays the raised cards. English is \"Play\"; kept apart from the menu's \"Play\", which starts a game: use the verb for playing cards")

    static var readyText: String {
        String(localized: "Ready", comment: "Idiot button that ends a seat's swap turn")
    }

    static var swapPromptText: String {
        String(localized: "Swap cards, then Ready", comment: "Idiot prompt shown to the seat swapping hand cards with face-up cards before play begins")
    }

    static var blindPromptText: String {
        String(localized: "Tap a face-down card", comment: "Idiot prompt shown once the seat's hand and face-up cards are gone and it must play a face-down card blind")
    }

    static var pickUpPileText: String {
        String(localized: "Pick up the pile", comment: "Idiot button shown when the seat has no legal play and must take the whole pile")
    }

    /// "Confirm: Pick up the pile": Vändtia's pick-up by choice once it has been tapped and waits for the second tap.
    static var confirmPickUpText: String {
        labeled(String(localized: "Confirm", comment: "Idiot: said before 'Pick up the pile' for VoiceOver once Vändtia's Pick up button has been tapped once and waits for a second tap, e.g. 'Confirm: Pick up the pile'"), pickUpPileText)
    }

    /// What VoiceOver hears on that first tap: that the pile is still there, and what taking it costs.
    var pickUpArmedAnnouncement: String {
        [Self.confirmPickUpText, Self.cardCountText(displayTable.pile.count)].joined(separator: ". ")
    }

    static var pickedUpText: String {
        String(localized: "Picked up the pile", comment: "Idiot message summary and VoiceOver announcement after a player takes the whole pile into their hand")
    }

    /// The same of the player's own seat, which a third-person "Picked up the pile" after "You:" gets wrong in the
    /// languages that conjugate it.
    static var youPickedUpText: String {
        String(localized: "You picked up the pile", comment: "Idiot VoiceOver announcement after the local player takes the whole pile into their hand, by choice or because a face-down card couldn't be played. Followed by how many cards it was, e.g. 'You picked up the pile: 5 cards'")
    }

    static var burnedText: String {
        String(localized: "Burned the pile", comment: "Idiot VoiceOver announcement and table callout when a 10 or four cards of one rank remove the pile from the game")
    }

    static var faceUpText: String {
        String(localized: "Face up", comment: "Idiot VoiceOver label for one card lying face up on the table in front of a seat, e.g. 'Face up: 7 of Hearts'")
    }

    static var faceUpCardsText: String {
        String(localized: "Face-up cards", comment: "Idiot VoiceOver label for a seat's row of cards lying face up on the table, followed by their names, e.g. 'Face-up cards: 7 of Hearts and Queen of Spades'")
    }

    static var faceDownText: String {
        String(localized: "Face-down cards", comment: "Idiot VoiceOver label for a seat's 3 blind cards, under its face-up cards")
    }

    /// "Waiting for Left Opponent…": who the table is waiting on while it isn't the viewer. Nil in the lobby, at the
    /// viewer's own turn and once the game is over.
    var waitingStatus: String? {
        guard lobbyIsFull else { return nil }
        return Self.waitingStatus(for: displayTable, seenFrom: mySeat)
    }

    /// The same for the bubble, which has a table and no session.
    static func waitingStatus(for table: IdiotTable, seenFrom viewerSeat: Int?) -> String? {
        guard !table.isOver, let actor = table.actor, actor != viewerSeat else { return nil }
        let name = seatName(actor, playerCount: table.playerCount, viewerSeat: viewerSeat)
        return String(localized: "Waiting for \(name)…", comment: "Idiot note in the utility row and under the bubble while another seat is swapping or playing. %@ is that seat's name, e.g. Left Opponent")
    }

    // MARK: - What VoiceOver reads on the table

    /// The pile in words: how many cards a pick-up would cost, the equal cards on top (a fourth burns it), and what
    /// the next play has to reach.
    var pileDescription: String {
        var parts: [String] = []
        if !displayTable.pile.isEmpty {
            parts.append(Self.cardCountText(displayTable.pile.count))
            parts.append(Self.listed(pileTopRun.map(Self.cardName)))
        }
        parts.append(Self.requirementText(for: displayTable))
        return parts.joined(separator: ". ")
    }

    /// A seat's table cards in words, for its plate: what lies face up, and how many are still face down.
    func tableCardsDescription(forSeat seat: Int) -> String {
        guard displayTable.faceUp.indices.contains(seat) else { return "" }
        var parts: [String] = []
        if let place = placeLabel(forSeat: seat) { parts.append(place) }
        let faceUp = displayTable.faceUp[seat]
        if !faceUp.isEmpty { parts.append(Self.labeled(Self.faceUpCardsText, Self.listed(faceUp.map(Self.cardName)))) }
        let blind = displayTable.faceDown[seat].filter { $0 != nil }.count
        if blind > 0 { parts.append(Self.labeled(Self.faceDownText, "\(blind)")) }
        return parts.joined(separator: ". ")
    }

    // MARK: - The message summary

    static func playedText(_ cards: [Card]) -> String? {
        guard let first = cards.first else { return nil }
        let suits = listed(cards.map(\.suit.localizedName))
        return String(localized: "Played \(first.rank.localizedName) of \(suits)", comment: "Idiot message summary after playing cards of one rank. The first %@ is the rank, the second the suit or suits, e.g. 'Played 7 of Hearts', 'Played 7 of Hearts and Spades'")
    }

    /// A short, neutral account of a turn for the notification everyone in the chat gets: what its last decision
    /// did, which is what the table is now looking at.
    func moveSummary(for steps: [IdiotStep]) -> String? {
        var summary: String? = nil
        for step in steps {
            switch step.event {
            case .ready:                           summary = Self.readyText
            case .played(_, let cards, _):         summary = Self.playedText(cards)
            case .blindFlipped(_, _, let card, _): summary = Self.playedText([card])
            case .pickedUp:                        summary = Self.pickedUpText
            default:                               break
            }
        }
        return summary
    }

    // MARK: - VoiceOver

    /// What a step that has just landed sounds like: who played or picked up what, what a burn or a pick-up did to
    /// the pile, who went out, and what the player has to do once nothing is left to show. The end of the game is
    /// read from the win screen, which someone watching doesn't get. Each entry is spoken on its own.
    /// `isLive` is true for a step the player's own tap has just queued: the cards they chose then need no telling.
    /// A turn of theirs played back when the bubble is opened again is told like anyone else's, under "You".
    func announcements(for step: IdiotStep, isLive: Bool = false) -> [String] {
        var parts: [String] = []
        switch step.event {
        case .playBegan:
            break
        case .swapped(let seat, let hand, _):
            // A face-up row is there for everyone to see, so a card that reaches one is said, as one turned up is.
            parts.append(Self.labeled(seatName(seat), Self.labeled(Self.faceUpText, Self.cardName(hand))))
        case .gameOver:
            if mySeat == nil { parts.append(String(localized: "Game over!", comment: "Idiot, spoken by VoiceOver to someone watching without a seat when the game ends")) }
        case .ready(let seat):
            if seat != mySeat || !isLive { parts.append(Self.labeled(seatName(seat), Self.readyText)) }
        case .played(let seat, let cards, _):
            if seat != mySeat || !isLive { parts.append(Self.labeled(seatName(seat), Self.listed(cards.map(Self.cardName)))) }
        case .blindFlipped(let seat, _, let card, _):
            parts.append(Self.labeled(seatName(seat), Self.cardName(card))) // the player's own blind card is news to them too
        case .turnedUp(let seat, _, let card):
            parts.append(Self.labeled(seatName(seat), Self.labeled(Self.faceUpText, Self.cardName(card))))
        case .drew(let seat, let count):
            if seat == mySeat, step.after.hands.indices.contains(seat) {
                let drawn = step.after.hands[seat].suffix(count).map(Self.cardName)
                parts.append(Self.labeled(String(localized: "Draw pile", comment: "Idiot VoiceOver label for the face-down stock cards are drawn from during play"), Self.listed(drawn)))
            }
        case .reset:
            parts.append(Self.requirementText(for: step.after))
        case .burned:
            parts.append(Self.burnedText)
        case .pickedUp(let seat, let count):
            parts.append(seat == mySeat
                ? Self.labeled(Self.youPickedUpText, Self.cardCountText(count))
                : Self.labeled(seatName(seat), Self.labeled(Self.pickedUpText, Self.cardCountText(count))))
        case .finished(let seat, let place):
            let placeText = String(localized: "Place \(place)", comment: "Idiot finished-seat badge: the order this seat went out in, 1 = first out (Idiot's own seat is always last). %lld is the place number")
            // The player's own is a sentence of its own, which a label's colon after its "!" would spoil.
            parts += seat == mySeat ? [Self.madeItOutText, placeText] : [Self.labeled(seatName(seat), placeText)]
        }
        parts += turnAnnouncements
        return parts
    }

    static var madeItOutText: String {
        String(localized: "You made it out!", comment: "Idiot win screen message when the local player got rid of all their cards")
    }

    /// "Your turn!", and what the turn is: swapping, the pile's requirement, a blind card, or taking the pile.
    var turnAnnouncements: [String] {
        switch phase {
        case .swapPhase:
            return [Self.yourTurnText, Self.swapPromptText]
        case .playPhase:
            if canPlayBlind { return [Self.yourTurnText, Self.blindPromptText] }
            if mustPickUp { return [Self.yourTurnText, Self.pickUpPileText] }
            return [Self.yourTurnText, Self.requirementText(for: displayTable)]
        default:
            return []
        }
    }

    /// Queues a VoiceOver announcement at low priority so rapid events line up instead of cutting each other off.
    static func postAnnouncement(_ text: String?) {
        guard let text, !text.isEmpty else { return }
        #if DEBUG
        simHeard(text) //the table testers have no VoiceOver to listen with: they read what it was handed (IdiotTableSim.swift)
        #endif
        guard UIAccessibility.isVoiceOverRunning else { return }
        UIAccessibility.post(notification: .announcement, argument: NSAttributedString(
            string: text,
            attributes: [.accessibilitySpeechAnnouncementPriority: UIAccessibilityPriority.low]))
    }
}

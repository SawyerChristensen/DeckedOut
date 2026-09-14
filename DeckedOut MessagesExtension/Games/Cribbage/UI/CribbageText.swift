//
//  CribbageText.swift
//  DeckedOut
//
//  Created by Sawyer Christensen on 9/11/26.
//

import SwiftUI

/// Every player-facing cribbage string. Each is a full literal key with a translator comment, never a sentence
/// assembled from fragments (SPEC A19, A21). Seat names are relative to the viewer.
extension CribbageManager {

    enum SeatRole {
        case you, opponent, left, partner, right
        case player(Int) // 1-based, for watchers without a seat
    }

    func seatRole(_ seat: Int) -> SeatRole {
        guard let me = mySeat else { return .player(seat + 1) }
        if seat == me { return .you }
        switch playerCount {
        case 2: return .opponent
        case 3: return seat == (me + 1) % 3 ? .left : .right
        default:
            switch (seat - me + 4) % 4 {
            case 1:  return .left
            case 2:  return .partner
            default: return .right
            }
        }
    }

    func seatName(_ seat: Int) -> String {
        switch seatRole(seat) {
        case .you:      return String(localized: "You", comment: "Cribbage seat name for the local player, used on the score board and in VoiceOver announcements")
        case .opponent: return String(localized: "Opponent", comment: "Cribbage seat name for the other player in a 1v1 game, used on the score board and in VoiceOver announcements")
        case .left:     return String(localized: "Left Opponent", comment: "Cribbage seat name for the opponent on the player's left (next to play after them)")
        case .right:    return String(localized: "Right Opponent", comment: "Cribbage seat name for the opponent on the player's right (plays just before them)")
        case .partner:  return String(localized: "Partner", comment: "Cribbage seat name for the teammate sitting across the table in a 4-player partnership game")
        case .player(let number): return String(localized: "Player \(number)", comment: "Cribbage seat name shown to a group member watching a game they have no seat in. %lld is the seat number")
        }
    }

    /// Title of a seat's hand when it is counted in the show.
    func handTitle(_ seat: Int) -> String {
        switch seatRole(seat) {
        case .you:      return String(localized: "Your Hand", comment: "Cribbage show panel title while the player's own hand is counted")
        case .opponent: return String(localized: "Opponent's Hand", comment: "Cribbage show panel title while the opponent's hand is counted (1v1)")
        case .left:     return String(localized: "Left Opponent's Hand", comment: "Cribbage show panel title while the left opponent's hand is counted")
        case .right:    return String(localized: "Right Opponent's Hand", comment: "Cribbage show panel title while the right opponent's hand is counted")
        case .partner:  return String(localized: "Partner's Hand", comment: "Cribbage show panel title while the partner's hand is counted (4-player partnerships)")
        case .player(let number): return String(localized: "Player \(number)'s Hand", comment: "Cribbage show panel title for a watcher. %lld is the seat number")
        }
    }

    /// Name of the dealer's crib (the bonus hand made of everyone's discards), from the viewer's point of view.
    func cribTitle(_ dealer: Int) -> String {
        switch seatRole(dealer) {
        case .you:      return String(localized: "Your Crib", comment: "Cribbage: the crib (the dealer's bonus hand made of discards) when the player is the dealer")
        case .opponent: return String(localized: "Opponent's Crib", comment: "Cribbage: the crib when the opponent is the dealer (1v1)")
        case .left:     return String(localized: "Left Opponent's Crib", comment: "Cribbage: the crib when the left opponent is the dealer")
        case .right:    return String(localized: "Right Opponent's Crib", comment: "Cribbage: the crib when the right opponent is the dealer")
        case .partner:  return String(localized: "Partner's Crib", comment: "Cribbage: the crib when the player's partner is the dealer (4-player partnerships)")
        case .player(let number): return String(localized: "Player \(number)'s Crib", comment: "Cribbage: the crib for a watcher. %lld is the dealer's seat number")
        }
    }

    /// Score board lane label for a team, counted clockwise from the viewer's team.
    func laneLabel(forRelativeTeam relative: Int) -> String {
        let seat = seatOfRelativeTeam(relative)
        guard playerCount == 4 else { return seatName(seat) }
        if mySeat == nil {
            return String(localized: "Team \(team(ofSeat: seat) + 1)", comment: "Cribbage score board lane for a partnership, shown to a watcher. %lld is 1 or 2")
        }
        return relative == 0
            ? String(localized: "Your Team", comment: "Cribbage score board lane for the player's partnership (4-player game)")
            : String(localized: "Opponents", comment: "Cribbage score board lane for the other partnership (4-player game)")
    }

    /// A seat on the given relative team (for 4 players, the one nearer the viewer in turn order).
    func seatOfRelativeTeam(_ relative: Int) -> Int {
        let teams = displayTable.teamCount
        return (0..<playerCount).map { (viewerSeat + $0) % playerCount }.first { relativeTeam(ofSeat: $0) == relative % teams } ?? viewerSeat
    }

    /// The hint beside the Crib button. Picks the owner by team, so a partner's crib is never called an opponent's (SPEC A21).
    var discardHint: String {
        let ownCrib = team(ofSeat: displayTable.dealer) == myTeam
        if playerCount == 2 {
            return ownCrib
                ? String(localized: "Choose 2 cards for your crib", comment: "Cribbage hint while discarding in 1v1 when the player deals and the crib is theirs")
                : String(localized: "Choose 2 cards for your opponent's crib", comment: "Cribbage hint while discarding in 1v1 when the opponent deals and the crib is theirs")
        }
        if displayTable.dealer == mySeat {
            return String(localized: "Choose 1 card for your crib", comment: "Cribbage hint while discarding in a group game when the player deals")
        }
        return ownCrib
            ? String(localized: "Choose 1 card for your partner's crib", comment: "Cribbage hint while discarding in a 4-player game when the player's partner deals")
            : String(localized: "Choose 1 card for the dealer's crib", comment: "Cribbage hint while discarding in a group game when an opponent deals")
    }

    // MARK: - Scoring lines

    /// One callout per scoring item of a card laid in the play (SPEC A21).
    static func calloutLines(for score: CribbageScore) -> [String] {
        score.items.compactMap { item in
            switch item.category {
            case .fifteenPlay: return String(localized: "15 for 2", comment: "Cribbage callout: the running count reached exactly 15, worth 2 points")
            case .thirtyOne:   return String(localized: "31 for 2", comment: "Cribbage callout: the running count reached exactly 31, worth 2 points")
            case .pair:
                switch item.points {
                case 2:  return String(localized: "Pair for 2", comment: "Cribbage callout: the card pairs the one before it, worth 2 points")
                case 6:  return String(localized: "3 of a kind for 6", comment: "Cribbage callout: three cards of the same rank in a row during the play, worth 6 points")
                default: return String(localized: "4 of a kind for 12", comment: "Cribbage callout: four cards of the same rank in a row during the play, worth 12 points")
                }
            case .run(let length):
                return String(localized: "Run of \(length) for \(item.points)", comment: "Cribbage callout: the last cards played form a sequence (a run). The first %lld is how many cards, the second the points (the same number)")
            default:
                return nil //show-only categories never happen during the play
            }
        }
    }

    static var goText: String { String(localized: "Go", comment: "Cribbage callout: this player can't play without the count passing 31 (the traditional call is 'Go')") }
    static var goPointText: String { String(localized: "Go for 1", comment: "Cribbage callout: nobody else could play, so the last player to lay a card scores 1 point") }
    static var lastCardText: String { String(localized: "Last card for 1", comment: "Cribbage callout: 1 point for laying the final card of the play") }
    static var heelsText: String { String(localized: "His heels for 2", comment: "Cribbage callout: the starter card is a Jack, so the dealer scores 2 points (traditionally called 'his heels')") }

    /// Show breakdown lines, summed by category, in the order the scorer counts them.
    static func showLines(for score: CribbageScore) -> [String] {
        var fifteens = 0, pairs = 0, runs = 0, flush = 0, nobs = 0
        for item in score.items {
            switch item.category {
            case .fifteen: fifteens += item.points
            case .pair:    pairs += item.points
            case .run:     runs += item.points
            case .flush:   flush += item.points
            case .nobs:    nobs += item.points
            default:       break
            }
        }
        var lines: [String] = []
        if fifteens > 0 { lines.append(String(localized: "Fifteens: \(fifteens)", comment: "Cribbage show breakdown: points from combinations of cards adding up to 15")) }
        if pairs > 0    { lines.append(String(localized: "Pairs: \(pairs)", comment: "Cribbage show breakdown: points from pairs of the same rank")) }
        if runs > 0     { lines.append(String(localized: "Runs: \(runs)", comment: "Cribbage show breakdown: points from runs (sequences of consecutive ranks)")) }
        if flush > 0    { lines.append(String(localized: "Flush: \(flush)", comment: "Cribbage show breakdown: points from a flush (cards of one suit)")) }
        if nobs > 0     { lines.append(String(localized: "Nobs: \(nobs)", comment: "Cribbage show breakdown: 1 point for holding the Jack of the starter card's suit (traditionally called 'nobs')")) }
        return lines
    }

    static func totalText(_ total: Int) -> String {
        String(localized: "Total: \(total)", comment: "Cribbage show panel: total points for the hand or crib being counted")
    }

    static func cardName(_ card: Card) -> String {
        String(format: String(localized: "%@ of %@", comment: "Voice Control card name, e.g. Queen of Hearts"), card.rank.localizedName, card.suit.localizedName)
    }

    static func labeled(_ label: String, _ value: String) -> String {
        String(localized: "\(label): \(value)", comment: "Cribbage VoiceOver announcement joining a name and what happened, e.g. 'Opponent: Go' or 'Your Hand: Total: 12'")
    }

    static func starterLabel(_ card: Card) -> String {
        String(localized: "Starter: \(cardName(card)).", comment: "Cribbage VoiceOver: the starter card (cut from the deck, it counts with every hand). %@ is the card, e.g. Queen of Hearts")
    }

    /// VoiceOver label for a face-down hand or the crib.
    static func cardsLabel(_ owner: String, _ count: Int) -> String {
        String(localized: "\(owner). Cards: \(count)", comment: "Cribbage VoiceOver label for a face-down hand or the crib. %@ is whose it is (e.g. Opponent, Your Crib), %lld how many cards it holds")
    }

    /// Queues a VoiceOver announcement at low priority so rapid events line up instead of cutting each other off (SPEC A18).
    static func postAnnouncement(_ text: String?) {
        guard let text, !text.isEmpty, UIAccessibility.isVoiceOverRunning else { return }
        UIAccessibility.post(notification: .announcement, argument: NSAttributedString(
            string: text,
            attributes: [.accessibilitySpeechAnnouncementPriority: UIAccessibilityPriority.low]))
    }

    // MARK: - VoiceOver

    /// One sentence per replayed or local event (SPEC A18). Game end is covered by the win screen.
    func announcement(for event: CribbageEvent) -> String? {
        switch event {
        case .discarded(let seat, _):
            return seat == mySeat
                ? String(localized: "You discarded to the crib.", comment: "Cribbage VoiceOver announcement: the player put cards in the crib")
                : String(localized: "\(seatName(seat)) discarded to the crib.", comment: "Cribbage VoiceOver announcement: another player put cards in the crib. %@ is their seat name, e.g. Opponent")
        case .starterCut(let card):
            return Self.starterLabel(card)
        case .heels(let dealer):
            return Self.labeled(seatName(dealer), Self.heelsText)
        case .played(let seat, let card, let count, let score):
            let sentence = seat == mySeat
                ? String(localized: "You played \(Self.cardName(card)). Count \(count).", comment: "Cribbage VoiceOver announcement. %@ is the card, %lld the running count after it")
                : String(localized: "\(seatName(seat)) played \(Self.cardName(card)). Count \(count).", comment: "Cribbage VoiceOver announcement. The first %@ is the seat name, the second the card, %lld the running count after it")
            return ([sentence] + Self.calloutLines(for: score)).joined(separator: " ")
        case .go(let seat):
            return Self.labeled(seatName(seat), Self.goText)
        case .goPoint(let seat, let isLastCard):
            return Self.labeled(seatName(seat), isLastCard ? Self.lastCardText : Self.goPointText)
        case .countReset:
            return nil
        case .showHand(let seat, _, let score):
            return Self.labeled(handTitle(seat), Self.totalText(score.total))
        case .showCrib(let dealer, _, let score):
            return Self.labeled(cribTitle(dealer), Self.totalText(score.total))
        case .newDeal(let dealer):
            return String(localized: "New hand: \(cribTitle(dealer))", comment: "Cribbage VoiceOver announcement when a new hand is dealt. %@ names whose crib it is, e.g. Your Crib")
        case .gameWon:
            return nil
        }
    }
}

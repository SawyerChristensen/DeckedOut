//
//  YanivText.swift
//  DeckedOut
//
//  Created by Sawyer Christensen on 9/29/26.
//

import SwiftUI

/// Player-facing Yaniv strings that only the views use. The seat and card names, the turn's prompts, the move
/// summaries and what VoiceOver hears live beside the manager, in `YanivNarration.swift`.
extension YanivManager {

    /// The round-results panel for a scored round (SPEC §5.4): who called and whether it held, then a row per seat
    /// that was still in the round, the viewer's first, with its hand, what the round cost it and its new score.
    /// Read before the step commits.
    func roundResultsContent(id: Int, result: YanivRoundResult) -> YanivResultsContent {
        let rows = (0..<playerCount).compactMap { relative -> YanivResultsContent.Row? in
            let seat = (viewerSeat + relative) % playerCount
            guard result.handTotals.indices.contains(seat), result.deltas.indices.contains(seat), result.scoresAfter.indices.contains(seat),
                  let handTotal = result.handTotals[seat], let delta = result.deltas[seat] else { return nil }
            var tags: [String] = []
            if seat == result.callerSeat && result.isAsaf {
                tags.append(String(localized: "+30 Asaf", comment: "Yaniv round results tag on the caller's row: their Yaniv call failed (someone tied or beat their hand total), so they take a 30-point penalty instead of scoring 0"))
            }
            if result.halved.contains(seat) {
                tags.append(String(localized: "Halved", comment: "Yaniv round results tag: this seat's score landed exactly on 100 or 200 this round and was cut in half"))
            }
            if result.newlyEliminated.contains(seat) {
                tags.append(Self.eliminatedText)
            }
            let deltaText = delta.formatted(.number.sign(strategy: .always(includingZero: false)))
            let total = result.scoresAfter[seat]
            return YanivResultsContent.Row(
                id: relative,
                label: seatName(seat),
                handCaption: Self.handText(handTotal),
                deltaText: deltaText,
                total: total,
                tags: tags,
                spoken: Self.labeled(seatName(seat), Self.listed([Self.handText(handTotal), deltaText, Self.scoreText(total)] + tags)))
        }
        return YanivResultsContent(
            id: id,
            result: result,
            headline: callHeadline(for: result),
            subheadline: result.isAsaf ? Self.asafText : nil,
            // The caller who won the round also begins the next one, so nothing has been sent yet.
            note: result.callerSeat == mySeat && callAwaitingDiscard ? Self.unsentCallNote : nil,
            rows: rows)
    }

    /// What VoiceOver reads for a seat's plate besides its cards: its score or that it is out, and that the table is
    /// waiting on it.
    func seatAccessibilityValue(_ seat: Int) -> String {
        let table = displayTable
        let isActive = table.activeSeats.indices.contains(seat) ? table.activeSeats[seat] : true
        var parts = [isActive ? Self.scoreText(table.scores.indices.contains(seat) ? table.scores[seat] : 0) : Self.eliminatedText]
        if lobbyIsFull, !table.isOver, table.actor == seat {
            parts.append(String(localized: "Their turn", comment: "Yaniv VoiceOver: the table is waiting on this seat to discard or call"))
        }
        return Self.listed(parts)
    }

    static var watchingText: String {
        String(localized: "Watching", comment: "Label over the table for someone in the conversation who has no seat in this game and is following it")
    }

    /// The Play button's word. A key of its own: the catalog's "Play" is the menu's, which starts a game, and some
    /// languages use another verb for laying cards down.
    static let playLabel = LocalizedStringResource("yaniv.play", defaultValue: "Play", comment: "Yaniv button that plays the raised cards and draws the chosen card. English is \"Play\"; kept apart from the menu's \"Play\", which starts a game: use the verb for playing cards")
}

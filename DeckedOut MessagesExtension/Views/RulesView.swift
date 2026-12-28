//
//  RulesView.swift
//  DeckedOut
//
//  Created by Sawyer Christensen on 2/19/26.
//

import SwiftUI

/// A game's rules, all on one page in the system's sheet, which is as tall as they are and scrolls once they're taller
/// than the room there is. Opened with `rulesSheet`.
struct RulesView: View {
    let gameType: GameType
    var showsGinKnockRules: Bool = false
    /// The active Crazy 8s rule variant, so the header reads the variant's name. Defaults to the
    /// region's variant when not supplied (e.g. from the pre-game menu).
    var crazy8sVariant: Crazy8sVariant? = nil
    /// The active Idiot rules (Idiot or Vändtia), likewise defaulting to the region's when not supplied.
    var idiotVariant: IdiotVariant? = nil

    @Environment(\.dismiss) private var dismiss
    @State private var rulesHeight: CGFloat = 0
    @State private var barHeight: CGFloat = 0

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    ForEach(Array(pages.enumerated()), id: \.offset) { index, page in
                        RuleRow(symbol: page.symbol, title: page.title, description: page.description, position: index)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 24)
                .padding(.vertical, 12)
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { rulesHeight = $0 }
            }
            .scrollBounceBehavior(.basedOnSize)
            .softTopEdge()
            .onGeometryChange(for: CGFloat.self) { $0.safeAreaInsets.top } action: { barHeight = $0 }
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .principal) {
                    Text(title)
                        .font(.title3.weight(.semibold)) // a little larger than a sheet's own title
                        .shadow(color: LetteringShadow.color, radius: LetteringShadow.size, y: LetteringShadow.size) // not part of its style, as the rules' is: the bar would tint the white
                        .lineLimit(1)
                        .minimumScaleFactor(0.7) // whole beside the close button in every language
                        .accessibilityAddTraits(.isHeader)
                }
                ToolbarItem(placement: .topBarTrailing) {
                    if #available(iOS 26.0, *) {
                        Button(role: .close) { dismiss() }
                    } else {
                        SystemCloseButton { dismiss() }
                    }
                }
            }
        }
        .presentationDetents([.height(rulesHeight + barHeight)])
        .environment(\.layoutDirection, .ofAppLanguage) // opened over a table, which is laid out left to right in every language; the rules are read
        .presentationBackground { SheetFelt().overlay(.black.opacity(0.15)) } // a little darker than the table's, for the white text
        .preferredColorScheme(.dark) // white lettering on the felt, whatever the phone's setting
    }
    
    // MARK: - Per-game content
    private var title: LocalizedStringKey {
        switch gameType {
        case .ginRummy: return "Gin Rummy Rules"
        case .crazy8s:
            // Interpolating the (already-localized) variant name yields the "%@ Rules" key.
            let name = (crazy8sVariant ?? Crazy8sVariant.forCurrentRegion()).displayName
            return "\(name) Rules"
        case .golf:     return "Golf Rules"
        case .cribbage: return "Cribbage Rules"
        case .spades:   return "Spades Rules"
        case .hearts:   return "Hearts Rules"
        case .euchre:   return "Euchre Rules"
        case .idiot:
            let variant = idiotVariant ?? IdiotVariant.forCurrentRegion()
            guard variant != .idiot else { return "Idiot Rules" }
            return "\(variant.displayName) Rules" // the "%@ Rules" key, as Crazy 8s' variants use
        case .scopa:    return "Scopa Rules"
        case .whot:     return "Whot Rules"
        case .yaniv:    return "Yaniv Rules"
        case .unknown:  return "Rules"
        }
    }
    
    private var pages: [(symbol: SymbolType, title: LocalizedStringKey, description: LocalizedStringKey)] {
        switch gameType {
        case .ginRummy:
            var ginPages: [(symbol: SymbolType, title: LocalizedStringKey, description: LocalizedStringKey)] = [
                (.custom("colored.rectangle.stack.3d.up"), "The Deal", "Each player is dealt a hand of cards. The remaining cards form the draw pile, and the top card starts the discard pile."),
                (.system("arrow.trianglehead.2.clockwise.rotate.90"), "Your Turn", "Draw one card from either the deck or the discard pile, then discard one card from your hand."),
                (.custom("colored.rectangle.3.group"), "Melds", "Arrange your cards into sets (same rank) or runs (consecutive cards of the same suit) of 3 or more.")
            ]
            if showsGinKnockRules {
                //ginPages.append((.custom("hand.knocking.fill"), "Knocking", "In 1v1 Gin, you can knock if discarding would leave you with 10 or less deadwood. Your opponent may undercut you."))
                //ginPages.append((.custom("person.fill.checkmark.and.xmark.mono"), "Layoffs", "After a knock, your opponent may lay off deadwood onto your melds. If their deadwood ties or beats yours, they undercut and win.")) //could use symbol: sharedwithyou
                ginPages.append((.crown, "How to Win", "Once all your cards form valid melds, you win! You can also knock with 10 or less deadwood to end the round early. If you do, your opponent may undercut you."))
                //ginPages.append((.custom("hand.knocking.fill"), "Knocking", "In 1v1 Gin, you can knock if discarding would leave you with 10 or less deadwood. Your opponent may undercut you."))
            } else {
                ginPages.append((.crown, "How to Win", "Once all your cards form valid melds, you win! The fewer turns it takes, the better."))
            }
            return ginPages
            
        case .crazy8s:
            // The deal, turn, and win pages are shared; only the wild/action-rank page differs per variant.
            let variant = crazy8sVariant ?? Crazy8sVariant.forCurrentRegion()
            let specialPage: (symbol: SymbolType, title: LocalizedStringKey, description: LocalizedStringKey)
            switch variant {
            case .crazy8s:
                specialPage = (.system("8.circle.fill"), "Crazy 8s!", "Eights are wild! Twos make the next opponent draw two, Queens skip, Aces reverse the direction of play.")
            case .mauMau:
                specialPage = (.system("j.circle.fill"), "Mau-Mau!", "Jacks are wild! Sevens make the next opponent draw two, Eights skip, Nines reverse the direction of play.")
            case .irishSwitch:
                specialPage = (.system("a.circle.fill"), "Switch!", "Aces are wild! Twos make the next opponent draw two, and black Jacks make them draw five — unless a red Jack cancels it. Eights skip, Kings reverse the direction of play.")
            case .pesten:
                specialPage = (.system("j.circle.fill"), "Pesten!", "Jacks are wild! Twos make the next opponent draw two, Sevens let you play again, Eights skip, Aces reverse the direction of play.")
            }
            return [
                (.custom("colored.rectangle.stack.3d.up"), "The Deal", "Each player is dealt a hand of cards. The remaining cards form the draw pile, and the top card starts the discard pile."),
                (.system("arrow.trianglehead.2.clockwise.rotate.90"), "Your Turn", "Discard a card that matches the discard's rank or suit. If you can't, draw from the deck. If you draw three cards and still can't discard, your turn is skipped."),
                specialPage,
                (.crown, "How to Win", "Be the first player to get rid of all of your cards!")
            ]
            
        case .golf:
            return [
                (.custom("colored.rectangle.grid.3x2"), "The Layout", "Each player gets 6 cards arranged in a grid. Most start face down, with 2 cards randomly revealed."),
                (.system("arrow.trianglehead.2.clockwise.rotate.90"), "Your Turn", "Draw a card from the deck or the discard pile, then swap it with any card in your grid. The swapped card is discarded."),
                (.system("figure.golf"), "Scoring", "Aces are 1 point, number cards are face value, Jacks and Queens are 10, and Kings are 0. Matching pairs in the same column cancel out!"),
                (.crown, "How to Win", "The player with the lowest total score wins. If there is a tie, the player who went out first loses.")
            ]

        case .cribbage:
            return [
                (.custom("colored.rectangle.stack.3d.up"), "The Deal", "Each player is dealt 6 cards (5 with 3 or 4 players) and discards to the crib, a bonus hand for the dealer. With 3 players, the crib also gets a card from the deck. A starter card is then cut. If it's a Jack, the dealer scores 2."),
                (.system("15.circle.fill"), "The Play", "Take turns playing cards without letting the count go over 31. Score 2 for making 15 or 31, plus points for pairs and runs. If you can't play, it's a Go and the last player to play scores 1."),
                (.custom("colored.rectangle.3.group"), "The Show", "Each hand scores with the starter: 2 for every 15 and every pair, plus points for runs, flushes, and a Jack matching the starter's suit. The dealer scores the crib last. In the crib, a flush only counts with all 5 cards."),
                (.plain("list.number"), "Scoring", "Aces count 1 and face cards count 10. After a Go or a 31, the count starts again from 0. A 31 scores 2 with no extra point for the last card. Hands are counted starting to the dealer's left, and the game ends the moment someone reaches 121."),
                (.crown, "How to Win", "Be the first to reach 121 points! With 4 players, partners sitting across from each other score together. The 1st and 3rd players to join play against the 2nd and 4th.")
            ]

        case .spades:
            return [
                (.custom("colored.rectangle.stack.3d.up"), "The Deal", "Each of the 4 players is dealt 13 cards. You and the player across from you are partners. The 1st and 3rd players to join play against the 2nd and 4th."),
                (.system("hand.raised.fill"), "Bidding", "Each player bids how many tricks they'll take, or bids Nil to try for zero. Your team's bid is the sum of you and your partner's numbered bids. The player left of the dealer bids first and leads the first trick."),
                (.system("suit.spade.fill"), "The Play", "Aces are high. Follow the suit that was led if you can; if you can't, play any card. Highest card of that suit wins the trick, unless a spade was played, then the highest spade wins. The winner leads the next trick. Spades can't be led until one has been played, unless spades are all you have."),
                (.system("bag.fill"), "Bags", "Every trick your team takes beyond its bid is a bag, worth 1 point. Each time your team collects 10 bags, it loses 100 points. If you bid Nil and take a trick anyway, your tricks still count toward your team's bid."),
                (.crown, "How to Win", "Make your bid for 10 points per trick bid, plus 1 for every extra trick. Miss your bid and lose 10 points per trick bid. Making Nil is worth 100 points; breaking it costs 100. First team to 500 wins! If both teams get there in the same hand, the higher score wins, and a tie means another hand.")
            ]

        case .hearts:
            return [
                (.custom("colored.rectangle.stack.3d.up"), "The Deal", "Each of the 4 players is dealt 13 cards. Everyone plays for themselves — the goal is to take as few points as possible."),
                (.system("arrow.left.arrow.right"), "Passing", "Pick 3 cards to pass to another player. You pass left, then right, then across, and then hold and keep your hand. Everyone picks in turn, and the cards change hands once all four have chosen."),
                (.system("suit.heart.fill"), "The Play", "The 2 of clubs leads. Follow the suit led if you can; if you can't, play any card. The highest card of the suit led wins the trick. The winner leads the next trick. Hearts can't be led until one has been played, unless hearts are all you have. On the first trick you can't play a heart or the Queen of Spades unless you have nothing else. Aces are high."),
                (.crown, "How to Win", "Every heart is 1 point and the Queen of Spades is 13. Take all of them and you 'shoot the moon': you score 0 and everyone else gets 26. When someone reaches 100, the lowest score wins! If the lowest score is tied, another hand is played.")
            ]

        case .euchre:
            return [
                (.custom("colored.rectangle.stack.3d.up"), "The Deal", "Four players in two teams play with a 24-card deck (9 through Ace). Partners sit across from each other: the 1st and 3rd players to join against the 2nd and 4th. Each player gets 5 cards and one card is turned face up."),
                (.system("suit.spade.fill"), "Choosing Trump", "Starting left of the dealer, each player may order up the turned card's suit as trump or pass. If it's ordered up, the dealer picks up that card and discards one. If all pass, each may name a different suit. If all pass again, the hand is redealt by the next dealer."),
                (.system("person.fill"), "Going Alone", "When you choose trump you can go alone: your partner sits out the hand. Taking all 5 tricks alone scores 4 points instead of 2."),
                (.system("suit.club.fill"), "The Play", "The player left of the dealer leads first. Follow suit if you can. Trump beats everything. The Jack of trump (the right bower) is the highest card, then the other Jack of the same color (the left bower), which counts as trump, not as its own suit."),
                (.crown, "How to Win", "The team that picks trump needs 3 of the 5 tricks: 1 point, or 2 for all 5. If they fall short they're 'euchred' and the other team gets 2. First to 10 points wins!")
            ]

        case .idiot where (idiotVariant ?? IdiotVariant.forCurrentRegion()) == .vandtia:
            // Vändtia's face-down cards sit under the face-up ones and turn up instead of being played blind, and you
            // may pick up the pile by choice; the special cards are Idiot's.
            return [
                (.custom("colored.rectangle.stack.3d.up"), "The Deal", "Everyone gets 3 face-down cards, each with a face-up card on top, and 3 cards in hand. Before play, you may swap your hand cards with your face-up cards. Then the player with the lowest card in hand goes first. 2s and 10s don't count."),
                (.system("arrow.up.circle"), "The Play", "Play one or more cards of the same rank that are equal to or higher than the top of the pile, or pick up the whole pile instead. If you can't play, you must pick it up. Keep 3 cards in hand while there are cards left to draw."),
                (.system("flame"), "Special Cards", "Aces are high. 2s and 10s can be played on anything. A 2 resets the pile. A 10 burns it, and so do four cards of the same rank in a row. Burn the pile and you go again."),
                (.system("person.fill.xmark"), "How to Lose", "When your hand is gone, play your face-up cards. Each face-down card turns face up when the card on it is played. The last player with cards loses!")
            ]

        case .idiot:
            return [
                (.custom("colored.rectangle.stack.3d.up"), "The Deal", "Everyone gets 3 face-down cards, 3 face-up cards, and 3 cards in hand. Before play, you may swap your hand cards with your face-up cards. Then the player with the lowest card in hand goes first. 2s and 10s don't count."),
                (.system("arrow.up.circle"), "The Play", "Play one or more cards of the same rank that are equal to or higher than the top of the pile. If you can't, pick up the whole pile. Keep 3 cards in hand while there are cards left to draw."),
                (.system("flame"), "Special Cards", "Aces are high. 2s and 10s can be played on anything. A 2 resets the pile. A 10 burns it, and so do four cards of the same rank in a row. Burn the pile and you go again."),
                (.system("person.fill.xmark"), "How to Lose", "When your hand is gone, play your face-up cards, then your face-down cards blind. A face-down card that can't be played goes to your hand with the whole pile. The last player with cards is the Idiot!")
            ]

        case .scopa:
            return [
                (.custom("colored.rectangle.stack.3d.up"), "The Deal", "Scopa uses 40 cards: a regular deck without the 8s, 9s and 10s. Everyone gets 3 cards and 4 cards go face-up on the table. Cards are dealt again, 3 at a time, until the deck runs out. Aces are 1, and the jack, queen and king are 8, 9 and 10."),
                (.system("hand.point.up.left.fill"), "The Play", "Play one card. If a table card has the same value, you must take it. Otherwise you must take a set of cards that adds up to your card's value, if there is one. If your card can't take anything, it stays on the table."),
                (.system("sparkles"), "Scopa!", "Taking every card on the table is a scopa and scores 1 point, except on the last play of the round. Whoever captured last takes the leftover cards."),
                (.plain("list.number"), "Scoring", "When every card has been played, score 1 point each for the most cards, the most diamonds (coins), the 7 of diamonds, and the best primiera, plus 1 for each scopa. If sides tie for one of these, nobody scores it."),
                (.system("suit.diamond.fill"), "Primiera", "Add up your best card in each suit: a 7 counts 21, a 6 counts 18, an ace 16, a 5 counts 15, a 4 counts 14, a 3 counts 13, a 2 counts 12, and face cards 10. The highest total takes the point. Without a card of every suit, you can't win it."),
                (.crown, "How to Win", "Points add up from round to round. The first side to reach \(scopaTargetScore) wins. If more than one side gets there in the same round, the higher score wins; if they are level, another round is played. With 4 players you play in teams of two, with the player across from you.")
            ]

        case .whot:
            return [
                (.custom("colored.rectangle.stack.3d.up"), "The Deal", "Everyone gets 6 cards from a 54-card Whot deck: five shapes — circles, triangles, crosses, squares and stars — plus five wild Whot cards. The last player to come to the table goes first and may play any card. After that, match the shape or the number of the last card played, or play a Whot card and name the next shape. If you can play, you must."),
                (.system("hand.point.up.left.fill"), "Special Cards", "1 gives you another turn. 8 skips the next player — a Star 8 skips two. With two players, every 8 gives you another turn. 14 makes everyone else pick up a card. A Whot card lets you name the next shape."),
                (.system("plus.square.on.square"), "Pick Two and Pick Three", "2 makes the next player pick up two cards and miss their turn. 5 does the same with three cards. If that player has a card with the same number, they must play it instead: the cards add up and pass to the next player. A Whot card can't be played while cards are owed."),
                (.system("xmark"), "Can't Play?", "If none of your cards can be played, draw one from the market. Your turn ends there, even if the card you drew could be played."),
                (.crown, "How to Win", "The first player to play their last card wins. When the market runs out, the played cards are shuffled into a new one, but only once. If it runs out again when someone has to pick up a card, the game ends and the lowest hand wins: each card counts its number, and a Whot card counts 20. If hands tie, fewer cards wins, then the next player in turn.")
            ]

        case .yaniv:
            // The numbers are read from the rules the engine plays by, so these pages can't drift from it.
            let rules = YanivRules.standard
            let limit = rules.eliminationScore
            let half = rules.halvingScores.min() ?? limit
            let calling: LocalizedStringKey = "When your hand totals \(rules.callLimit) points or less, you can call Yaniv at the start of your turn instead of discarding. If your hand is the lowest, you score 0 and everyone else scores their hand. If anyone ties or beats you, that's Asaf: you score your hand plus a 30-point penalty, and everyone else still scores their hand. The lowest hand starts the next round."
            let winning: LocalizedStringKey = rules.lowestBustWins
                ? "Scores add up from round to round. Landing on exactly \(half) or \(limit) cuts your score in half; going over \(limit) puts you out of the game. The last player left wins! If one round puts everyone left over \(limit), the lowest of those scores wins."
                : "Scores add up from round to round. Landing on exactly \(half) or \(limit) cuts your score in half; going over \(limit) puts you out of the game. The last player left wins! If one round puts everyone left over \(limit), nobody wins."
            return [
                (.custom("colored.rectangle.stack.3d.up"), "The Deal", "Everyone gets 5 cards from a 54-card deck (a standard deck plus 2 jokers). Aces count 1, number cards count their number, face cards count 10 and jokers count 0. Keep your hand's total low!"),
                (.system("hand.point.up.left.fill"), "Your Turn", "Discard one card, two or more cards of the same rank, or three or more cards in a row in one suit. Then draw from the deck, or take the first or last card the player before you discarded. A run always lies in order; cards of the same rank lie in the order you tap them."),
                (.system("sparkles"), "Special Cards", "A joker can stand in for any card in a set or a run. Aces are always low: Ace, 2, 3 is a run, but Queen, King, Ace is not. If the deck runs out, the earlier discards are shuffled into a new one."),
                (.system("suit.spade.fill"), "Calling Yaniv", calling),
                (.system("trophy.fill"), "How to Win", winning)
            ]

        case .unknown:
            return [
                (.system("questionmark"), "Unknown Game", "No rules available for this game.")
            ]
        }
    }
}

/// The shadow straight below the lettering, as in the menu. It's darker here, or letters this thin would lose it.
private enum LetteringShadow {
    static let color = Color.black.opacity(0.66)
    static let size: CGFloat = 1.5
}

// MARK: - Rule Row
private struct RuleRow: View {
    let symbol: SymbolType
    let title: LocalizedStringKey
    let description: LocalizedStringKey
    let position: Int // from the top, which comes in first

    @ObservedObject private var theme = CurrentTheme.shared
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private var motionSpeed: Double { reduceMotion ? 0.66 : 1.0 } //animations should run at 2/3 speed when "Reduce Motion" is enabled
    @State private var isShown = false

    var body: some View {
        HStack(alignment: .top, spacing: 16) {
            icon
                .font(.system(size: 30))
                .applyGradientSymbolColor()
                .drawnOn(isShown, speed: motionSpeed)
                .frame(width: 42) // the widest symbol's, so the text lines up
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 10) {
                    Text(title)
                        .font(.headline)
                        .layoutPriority(1) // a long one takes the line's room before it wraps
                    Rectangle()
                        .fill(.white.opacity(0.3))
                        .frame(height: 1)
                }
                Text(description)
                    .font(.subheadline)
            }
            .foregroundStyle(.white.shadow(.drop(color: LetteringShadow.color, radius: LetteringShadow.size, y: LetteringShadow.size)))
            .opacity(isShown ? 1 : 0)
        }
        .foregroundStyle(.white)
        .animation(.easeOut(duration: 0.4).speed(motionSpeed), value: isShown)
        .accessibilityElement(children: .combine)
        .task { // rather than a delayed animation, which a symbol's drawing doesn't wait for
            try? await Task.sleep(for: .seconds((0.2 + 0.2 * Double(position)) / motionSpeed))
            isShown = true
        }
    }

    @ViewBuilder
    private var icon: some View {
        switch symbol {
        case .system(let name): themed(Image(systemName: name))
        case .custom(let name): themed(Image(name))
        case .plain(let name): Image(systemName: name).symbolRenderingMode(.monochrome)
        case .crown: WinCrown()
        }
    }

    /// White, with the equipped theme's color on the symbol's second layer.
    private func themed(_ image: Image) -> some View {
        image.foregroundStyle(.white, theme.selectedColor, .black)
    }
}

extension View {
    /// Opens a game's rules over the menu or its table.
    func rulesSheet(isPresented: Binding<Bool>, for gameType: GameType, showsGinKnockRules: Bool = false,
                    crazy8sVariant: Crazy8sVariant? = nil, idiotVariant: IdiotVariant? = nil) -> some View {
        overlay { // on top of the system's own dimming, which alone leaves the felt behind close to the sheet's
            Color.black.opacity(isPresented.wrappedValue ? 0.15 : 0)
                .ignoresSafeArea()
                .allowsHitTesting(false)
                .animation(.easeInOut(duration: 0.3), value: isPresented.wrappedValue)
        }
        .sheet(isPresented: isPresented) {
            RulesView(gameType: gameType, showsGinKnockRules: showsGinKnockRules, crazy8sVariant: crazy8sVariant, idiotVariant: idiotVariant)
        }
    }
}

enum SymbolType {
    case system(String)
    case custom(String)
    case plain(String) // a system symbol all in white, without the theme's color
    case crown // the win count's
}

extension View {
    /// Rules scrolled under the title fade out, where the system would draw a line across the felt.
    @ViewBuilder
    fileprivate func softTopEdge() -> some View {
        if #available(iOS 26.0, *) {
            self.scrollEdgeEffectStyle(.soft, for: .top)
        } else {
            self
        }
    }

    /// Draws a symbol on once it's shown, or fades it in before iOS 26.
    @ViewBuilder
    fileprivate func drawnOn(_ isShown: Bool, speed: Double) -> some View {
        if #available(iOS 26.0, *) {
            self.symbolEffect(.drawOn, options: .speed(speed), isActive: !isShown)
        } else {
            self.opacity(isShown ? 1 : 0)
        }
    }

    @ViewBuilder
    func applyGradientSymbolColor() -> some View {
        if #available(iOS 26.0, *) {
            self.symbolColorRenderingMode(.gradient)
        } else {
            self // Returns the view without the modifier on older versions
        }
    }
}

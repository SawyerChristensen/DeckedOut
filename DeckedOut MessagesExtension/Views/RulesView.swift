//
//  RulesView.swift
//  DeckedOut
//
//  Created by Sawyer Christensen on 2/19/26.
//

import SwiftUI

struct RulesView: View {
    let gameType: GameType
    var showsGinKnockRules: Bool = false
    /// The active Crazy 8s rule variant, so the header reads the variant's name. Defaults to the
    /// region's variant when not supplied (e.g. from the pre-game menu).
    var crazy8sVariant: Crazy8sVariant? = nil
    /// The active Idiot rules (Idiot or Vändtia), likewise defaulting to the region's when not supplied.
    var idiotVariant: IdiotVariant? = nil
    var isExpanded: Bool = false
    var onDismiss: () -> Void
    
    @ObservedObject private var cardBackSelection = CurrentTheme.shared
    @State private var currentPage: Int = 0
    @ScaledMetric(relativeTo: .body) private var scale: CGFloat = 1.0 //padding needs to shrink as text size increases. iOS does not do this automatically
    
    var body: some View {
        ZStack {
            // Dimmed tappable background
            Color.black.opacity(0.4)
                .ignoresSafeArea()
                .onTapGesture { onDismiss() }
            
            // Rules card
            VStack(spacing: 0) {
                // Header
                HStack {
                    Text(title)
                        .font(.title2)
                        .fontWeight(.bold)
                        .foregroundColor(.white)
                    
                    Spacer()
                    
                    Button(action: onDismiss) {
                        Image(systemName: "xmark.circle.fill")
                            .font(.title)
                            .symbolRenderingMode(.hierarchical)
                            .foregroundColor(.white.opacity(0.7))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(Text("Close", comment: "VoiceOver accessibility label for the rules window close button"))
                    .accessibilityHint(Text("Closes the rules window", comment: "VoiceOver accessibility hint describing what the rules close button does"))
                    .accessibilityInputLabels([
                        Text("Close rules", comment: "Voice Control input label"),
                        Text("Dismiss", comment: "Voice Control input label"),
                        Text("Dismiss rules", comment: "Voice Control input label"),
                        Text("Exit", comment: "Voice Control input label"),
                        Text("Exit rules", comment: "Voice Control input label")
                    ])
                }
                .padding(.horizontal, 20)
                .padding(.top, isExpanded ? 20 : 12)
                
                // The SF Symbol Icon
                if !pages.isEmpty {
                    pages[currentPage].symbol.image
                        .font(.system(size: 45))
                        .frame(width: 50, height: 50)
                        .foregroundStyle(
                            .white,                              // Primary (Layer 1)
                            cardBackSelection.selectedColor,     // Secondary (Layer 2) — matches equipped theme
                            .black                               // Tertiary (Layer 3)
                        )
                        .applyGradientSymbolColor()
                        //.shadow(color: .white.opacity(0.3), radius: 3)
                        .padding(.top, (isExpanded ? 24 : 12) / pow(scale, 3))
                        .contentTransition(.symbolEffect(.replace))
                }
                
                // Paged rule pages
                TabView(selection: $currentPage) {
                    ForEach(Array(pages.enumerated()), id: \.offset) { index, page in
                        RulePage(
                            //imageName: page.image,
                            title: page.title,
                            description: page.description,
                            pageNumber: index + 1,
                            totalPages: pages.count,
                            isExpanded: isExpanded
                        )
                        .tag(index)
                    }
                }
                .tabViewStyle(.page(indexDisplayMode: .always))
                .indexViewStyle(.page(backgroundDisplayMode: .always))
            }
            .frame(maxWidth: 350, maxHeight: 350) //used to be inifinite width but we have to limit for ipad
            .background(
                RoundedRectangle(cornerRadius: 24, style: .continuous)
                    .fill(.ultraThinMaterial)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 24, style: .continuous)
                    .stroke(
                        LinearGradient(
                            colors: [.white.opacity(0.5), .white.opacity(0.05)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ),
                        lineWidth: 1.5
                    )
            )
            .shadow(color: .black.opacity(0.25), radius: 30, x: 5, y: 15)
            .padding(.horizontal, 24)
        }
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
                (.custom("colored.square.stack.3d.up"), "The Deal", "Each player is dealt a hand of cards. The remaining cards form the draw pile, and the top card starts the discard pile."),
                (.system("arrow.trianglehead.2.clockwise.rotate.90"), "Your Turn", "Draw one card from either the deck or the discard pile, then discard one card from your hand."),
                (.custom("colored.rectangle.3.group"), "Melds", "Arrange your cards into sets (same rank) or runs (consecutive cards of the same suit) of 3 or more.")
            ]
            if showsGinKnockRules {
                //ginPages.append((.custom("hand.knocking.fill"), "Knocking", "In 1v1 Gin, you can knock if discarding would leave you with 10 or less deadwood. Your opponent may undercut you."))
                //ginPages.append((.custom("person.fill.checkmark.and.xmark.mono"), "Layoffs", "After a knock, your opponent may lay off deadwood onto your melds. If their deadwood ties or beats yours, they undercut and win.")) //could use symbol: sharedwithyou
                ginPages.append((.system("crown.fill"), "How to Win", "Once all your cards form valid melds, you win! You can also knock with 10 or less deadwood to end the round early. If you do, your opponent may undercut you."))
                //ginPages.append((.custom("hand.knocking.fill"), "Knocking", "In 1v1 Gin, you can knock if discarding would leave you with 10 or less deadwood. Your opponent may undercut you."))
            } else {
                ginPages.append((.system("crown.fill"), "How to Win", "Once all your cards form valid melds, you win! The fewer turns it takes, the better."))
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
                (.custom("colored.square.stack.3d.up"), "The Deal", "Each player is dealt a hand of cards. The remaining cards form the draw pile, and the top card starts the discard pile."),
                (.system("arrow.trianglehead.2.clockwise.rotate.90"), "Your Turn", "Discard a card that matches the discard's rank or suit. If you can't, draw from the deck. If you draw three cards and still can't discard, your turn is skipped."),
                specialPage,
                (.system("crown.fill"), "How to Win", "Be the first player to get rid of all of your cards!")
            ]
            
        case .golf:
            return [
                (.custom("colored.rectangle.grid.3x2"), "The Layout", "Each player gets 6 cards arranged in a grid. Most start face down, with 2 cards randomly revealed."),
                (.system("arrow.trianglehead.2.clockwise.rotate.90"), "Your Turn", "Draw a card from the deck or the discard pile, then swap it with any card in your grid. The swapped card is discarded."),
                (.system("figure.golf"), "Scoring", "Aces are 1 point, number cards are face value, Jacks and Queens are 10, and Kings are 0. Matching pairs in the same column cancel out!"),
                (.system("crown.fill"), "How to Win", "The player with the lowest total score wins. If there is a tie, the player who went out first loses.")
            ]

        case .cribbage:
            return [
                (.custom("colored.square.stack.3d.up"), "The Deal", "Each player is dealt 6 cards (5 with 3 or 4 players) and discards to the crib, a bonus hand for the dealer. A starter card is then cut. If it's a Jack, the dealer scores 2."),
                (.system("15.circle.fill"), "The Play", "Take turns playing cards without letting the count go over 31. Score 2 for making 15 or 31, plus points for pairs and runs. If you can't play, it's a Go and the last player to play scores 1."),
                (.custom("colored.rectangle.3.group"), "The Show", "Each hand scores with the starter: 2 for every 15 and every pair, plus points for runs, flushes, and a Jack matching the starter's suit. The dealer scores the crib last."),
                (.system("crown.fill"), "How to Win", "Be the first to reach 121 points! With 4 players, partners sitting across from each other score together.")
            ]

        case .spades:
            return [
                (.custom("colored.square.stack.3d.up"), "The Deal", "Each of the 4 players is dealt 13 cards. You and the player across from you are partners."),
                (.system("hand.raised.fill"), "Bidding", "Each player bids how many tricks they'll take, or bids Nil to try for zero. Your team's bid is the sum of you and your partner's numbered bids."),
                (.system("suit.spade.fill"), "The Play", "Follow the suit that was led if you can. Highest card of that suit wins the trick, unless a spade was played, then the highest spade wins. Spades can't be led until one has been played."),
                (.system("crown.fill"), "How to Win", "Make your bid for 10 points per trick bid, plus 1 for every extra trick. Miss your bid and lose 10 points per trick bid. Making Nil is worth 100 points; breaking it costs 100. First team to 500 wins!")
            ]

        case .hearts:
            return [
                (.custom("colored.square.stack.3d.up"), "The Deal", "Each of the 4 players is dealt 13 cards. Everyone plays for themselves — the goal is to take as few points as possible."),
                (.system("arrow.left.arrow.right"), "Passing", "Pick 3 cards to pass to another player. You pass left, then right, then across, and then hold and keep your hand."),
                (.system("suit.heart.fill"), "The Play", "The 2 of clubs leads. Follow the suit led if you can; the highest card of that suit wins the trick. Hearts can't be led until one has been played."),
                (.system("crown.fill"), "How to Win", "Every heart is 1 point and the Queen of Spades is 13. Take all of them and you 'shoot the moon': you score 0 and everyone else gets 26. When someone reaches 100, the lowest score wins!")
            ]

        case .euchre:
            return [
                (.custom("colored.square.stack.3d.up"), "The Deal", "Four players in two teams play with a 24-card deck (9 through Ace). Each player gets 5 cards and one card is turned face up."),
                (.system("suit.spade.fill"), "Choosing Trump", "Each player may order up the turned card's suit as trump or pass. If all pass, they may name a different suit. You can go alone without your partner for extra points."),
                (.system("suit.club.fill"), "The Play", "Follow suit if you can. Trump beats everything, and the Jack of trump (the right bower) and the other Jack of the same color (the left bower) are the two highest trump."),
                (.system("crown.fill"), "How to Win", "The team that picks trump needs 3 of the 5 tricks: 1 point, or 2 for all 5. If they fall short they're 'euchred' and the other team gets 2. First to 10 points wins!")
            ]

        case .idiot where (idiotVariant ?? IdiotVariant.forCurrentRegion()) == .vandtia:
            // Vändtia's face-down cards sit under the face-up ones and turn up instead of being played blind, and you
            // may pick up the pile by choice; the special cards are Idiot's.
            return [
                (.custom("colored.square.stack.3d.up"), "The Deal", "Everyone gets 3 face-down cards, each with a face-up card on top, and 3 cards in hand. Before play, you may swap your hand cards with your face-up cards."),
                (.system("arrow.up.circle"), "The Play", "Play one or more cards of the same rank that are equal to or higher than the top of the pile, or pick up the whole pile instead. If you can't play, you must pick it up. Keep 3 cards in hand while there are cards left to draw."),
                (.system("flame"), "Special Cards", "A 2 resets the pile and can be played on anything. A 10 burns the pile and lets you go again. Four of a kind in a row also burns it."),
                (.system("person.fill.xmark"), "How to Lose", "When your hand is gone, play your face-up cards. Each face-down card turns face up when the card on it is played. The last player with cards loses!")
            ]

        case .idiot:
            return [
                (.custom("colored.square.stack.3d.up"), "The Deal", "Everyone gets 3 face-down cards, 3 face-up cards, and 3 cards in hand. Before play, you may swap your hand cards with your face-up cards."),
                (.system("arrow.up.circle"), "The Play", "Play one or more cards of the same rank that are equal to or higher than the top of the pile. If you can't, pick up the whole pile. Keep 3 cards in hand while there are cards left to draw."),
                (.system("flame"), "Special Cards", "A 2 resets the pile and can be played on anything. A 10 burns the pile and lets you go again. Four of a kind in a row also burns it."),
                (.system("person.fill.xmark"), "How to Lose", "When your hand is gone, play your face-up cards, then your face-down cards blind. The last player with cards is the Idiot!")
            ]

        case .scopa:
            return [
                (.custom("colored.square.stack.3d.up"), "The Deal", "Everyone gets 3 cards and 4 cards go face-up on the table. Cards are dealt again, 3 at a time, until the deck runs out. Aces are 1, and the jack, queen and king are 8, 9 and 10."),
                (.system("hand.point.up.left.fill"), "The Play", "Play one card. If a table card has the same value, you must take it. Otherwise you may take any cards that add up to your card's value. If you can't take anything, your card stays on the table."),
                (.system("sparkles"), "Scopa!", "Taking every card on the table is a scopa and scores 1 point, except on the last play of the round. Whoever captured last takes the leftover cards."),
                (.system("list.number"), "Scoring", "After each round score 1 point each for the most cards, the most diamonds (coins), the 7 of diamonds, and the best primiera (highest cards across all four suits), plus each scopa. First to 11 wins. With 4 players you play in teams of two.")
            ]

        case .whot:
            return [
                (.custom("colored.square.stack.3d.up"), "The Deal", "Everyone gets 6 cards from a 54-card Whot deck: five shapes — circles, triangles, crosses, squares and stars — plus five wild Whot cards. Match the shape or the number of the last card played, or play a Whot card on anything."),
                (.system("hand.point.up.left.fill"), "Special Cards", "1 holds your turn for another go. 2 makes the next player pick up two cards (or play another 2). 5 does the same with three cards. 8 skips the next player — a Star 8 skips two. 14 makes everyone else pick up a card. A Whot card lets you name the next shape."),
                (.system("xmark"), "Can't Play?", "If you have no legal card, draw one from the market. If you owe a pick-two or pick-three, draw that many instead — unless you can play another matching card to pass it on."),
                (.system("crown.fill"), "How to Win", "The first player to play their last card wins.")
            ]

        case .yaniv:
            return [
                (.custom("colored.square.stack.3d.up"), "The Deal", "Everyone gets 5 cards from a 54-card deck (a standard deck plus 2 jokers). Aces count 1, face cards count 10, jokers count 0 — keep your hand's total low."),
                (.system("hand.point.up.left.fill"), "Your Turn", "Discard a single card, a group of matching cards, or a run of consecutive cards in one suit — jokers count as any card you need — then draw one card from the deck or take the first or last card the previous player just discarded."),
                (.system("suit.spade.fill"), "Calling Yaniv", "Once your hand totals 5 points or less, you may call Yaniv instead of taking a turn. If nobody else has an equal or lower total, you score 0 and everyone else scores their hand. If someone ties or beats you, you score your hand plus a 30-point penalty instead."),
                (.system("trophy.fill"), "How to Win", "Scores add up across rounds. Landing on exactly 100 or 200 cuts your score in half; going over 200 eliminates you. The last player left wins.")
            ]

        case .unknown:
            return [
                (.system("questionmark"), "Unknown Game", "No rules available for this game.")
            ]
        }
    }
}

// MARK: - Rule Page
private struct RulePage: View {
    //var imageName: String
    var title: LocalizedStringKey
    var description: LocalizedStringKey
    var pageNumber: Int
    var totalPages: Int
    var isExpanded: Bool = false
    @ScaledMetric(relativeTo: .body) private var scale: CGFloat = 1.0 //padding needs to shrink as text size increases. iOS does not do this automatically
    
    var body: some View {
        ScrollView {
            VStack(spacing: 12 / pow(scale, 3)) {
                Text(title)
                    .font(.headline)
                    .fontWeight(.bold)
                    .foregroundColor(.white)
                    .padding(.top, 8 / pow(scale, 3))

                Text(description)
                    .font(.subheadline)
                    .foregroundColor(.white.opacity(0.8))
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 24 / pow(scale, 2))
            }
            .frame(maxWidth: .infinity)
            .padding(.top, 8 / pow(scale, 3))
        }
        .scrollIndicators(.automatic)
        .scrollBounceBehavior(.basedOnSize)
    }
}

enum SymbolType {
    case system(String)
    case custom(String)
    
    var image: Image {
        switch self {
        case .system(let name):
            return Image(systemName: name)
        case .custom(let name):
            return Image(name)
        }
    }
}

extension View {
    @ViewBuilder
    func applyGradientSymbolColor() -> some View {
        if #available(iOS 26.0, *) {
            self.symbolColorRenderingMode(.gradient)
        } else {
            self // Returns the view without the modifier on older versions
        }
    }
}

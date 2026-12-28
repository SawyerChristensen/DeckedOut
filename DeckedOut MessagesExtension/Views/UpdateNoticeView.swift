//
//  UpdateNoticeView.swift
//  DeckedOut
//
//  What a message says when it is for a game this version of the app doesn't have: in its bubble, and on the whole
//  screen once the bubble is tapped. A game we know by name (the rebuilt Gin Rummy, Crazy 8s and Golf that 4.1 sends,
//  see `GameType.rebuiltGame`) is shown as in the menu, its card face up in the player's hand; any other is just a
//  new game, with a joker in its place.
//

import SwiftUI
#if canImport(PocketPokerKit)
import PocketPokerKit
#endif

struct UpdateNoticeView: View {
    /// The game's name in the player's language and its card from the menu, if this version knows what it is.
    let gameName: String?
    let gameCard: UIImage?
    var isFullScreen = false
    var onHeightChange: ((CGFloat) -> Void)? = nil //the bubble's

    /// "New game!" and what to do about it are two lines of one text, in every language.
    private static let newGame = String(localized: "New game! \nUpdate your app to play!")
        .split(separator: "\n", maxSplits: 1).map { $0.trimmingCharacters(in: .whitespaces) }

    private var title: String { gameName ?? Self.newGame[0] }
    private var instruction: String {
        gameName == nil ? Self.newGame.last! : String(localized: "Update the app to keep playing!", comment: "The update notice, on a message for a game this version of the app doesn't have")
    }

    var body: some View {
        Group {
            if isFullScreen { screen } else { bubble }
        }
        .background(FeltBackgroundView())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: "\(title). \(instruction)"))
    }

    /// Laid out like an invite: the hand stands behind the caption.
    private var bubble: some View {
        VStack(spacing: 0) {
            Text(verbatim: title)
                .font(.system(.title3, design: .serif, weight: .semibold))
                .foregroundStyle(.white)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .dynamicTypeSize(...DynamicTypeSize.accessibility1)
                .padding(.horizontal)
                .padding(.top, 12)
                .padding(.bottom, 10)

            UpdateNoticeHand(gameCard: gameCard, cardHeight: 110)
                .frame(height: 104, alignment: .top)

            CaptionTextView(isWaiting: false, altText: instruction, altTextIsLocalized: true, isFinalOverride: false)
        }
        .background( //for measuring & reporting the view height
            GeometryReader { geometry in
                Color.clear
                    .onAppear { onHeightChange?(geometry.size.height) }
                    .onChange(of: geometry.size.height) { _, newHeight in onHeightChange?(newHeight) }
            }
        )
    }

    private var screen: some View {
        GeometryReader { proxy in
            ViewThatFits(in: .vertical) {
                screen(cardHeight: 160)
                screen(cardHeight: 110) //a sheet that isn't at its full height, or half of an iPhone Duo's
            }
            .foregroundStyle(.white)
            .multilineTextAlignment(.center)
            .dynamicTypeSize(...DynamicTypeSize.accessibility2)
            .padding(.horizontal, 24)
            .frame(width: proxy.size.width, height: proxy.crease?.minY ?? proxy.size.height)
        }
    }

    private func screen(cardHeight: CGFloat) -> some View {
        VStack(spacing: 0) {
            Text(verbatim: title)
                .font(.largeTitle)
                .fontWeight(.semibold)
                .fontDesign(.serif)
                .lineLimit(1)
                .minimumScaleFactor(0.5)

            UpdateNoticeHand(gameCard: gameCard, cardHeight: cardHeight)
                .padding(.top, cardHeight * 0.22) //the same gap to the eye above and below
                .padding(.bottom, cardHeight * 0.46) //the outer cards hang a quarter of a card below the hand's frame

            Text(verbatim: instruction)
                .font(.title)
                .fontWeight(.semibold)
                .fontDesign(.serif)
        }
    }
}

/// The menu's hand at rest (`MenuCardWheel`), smaller: the player's own card backs, with the game's card face up in the middle.
private struct UpdateNoticeHand: View {
    let gameCard: UIImage?
    let cardHeight: CGFloat
    @ObservedObject private var theme = CurrentTheme.shared

    var body: some View {
        ZStack {
            ForEach(-2...2, id: \.self) { place in
                card(at: place)
                    .frame(width: cardHeight * 0.7, height: cardHeight)
                    .background { CardShadow(cardHeight: cardHeight, lean: Double(place) * 9) }
                    .rotationEffect(.degrees(Double(place) * 9))
                    .offset(x: CGFloat(place) * cardHeight * 0.18, y: CGFloat(abs(place)) * cardHeight * 0.08)
                    .zIndex(-Double(abs(place)))
            }
        }
        .environment(\.layoutDirection, .leftToRight)
    }

    @ViewBuilder
    private func card(at place: Int) -> some View {
        if place != 0 {
            Image(theme.selectedName, bundle: .kit)
                .resizable()
                .aspectRatio(0.7, contentMode: .fit)
                .cardFoil(theme.selectedName)
        } else if let gameCard {
            Image(uiImage: gameCard)
                .resizable()
                .aspectRatio(0.7, contentMode: .fit)
        } else {
            Image(theme.themedFrontName(for: "jokerBlack"))
                .resizable()
                .aspectRatio(0.7, contentMode: .fit)
        }
    }
}

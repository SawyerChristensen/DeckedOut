//
//  BubblePicture.swift
//  DeckedOut
//
//  The picture that goes out with every message, drawn here as the message is made. A device with the app never
//  shows it: it has the live bubble. A Mac, or a phone without the app, has only this.
//
//  Two rules:
//  - Everyone in the conversation gets the same picture, the opponent included. A hand is only ever drawn as card
//    backs, and the only faces are of cards that lie face up on the table (what `SeatedTable` games show someone watching).
//  - Its words are in the sender's language, like the message's caption, or there are none.
//

import SwiftUI
import os

@MainActor
enum BubblePicture {
    /// Three by two, the shape Messages gives a template's picture, at about a live bubble's width.
    static let size = CGSize(width: 270, height: 180)
    /// 900 x 600 pixels.
    private static let scale: CGFloat = 10 / 3

    /// The picture for the message carrying `stateData`; nil if it can't be drawn, and the message then has its caption alone.
    static func draw(_ gameType: GameType, stateData: Data) -> UIImage? {
        #if DEBUG
        let start = CACurrentMediaTime()
        defer { //in Console, from a phone too
            let time = (CACurrentMediaTime() - start) * 1000
            Logger(subsystem: Bundle.main.bundleIdentifier ?? "", category: "BubblePicture").notice("\(gameType.rawValue, privacy: .public) drawn in \(time, format: .fixed(precision: 1), privacy: .public) ms")
        }
        #endif
        guard let view = view(for: gameType, stateData: stateData) else { return nil }
        let renderer = ImageRenderer(content: view
            .frame(width: size.width)
            .environment(\.isBubblePicture, true)
            .environment(\.colorScheme, .light)
            .environment(\.layoutDirection, .ofAppLanguage)
            .dynamicTypeSize(.large)) //the reader's picture, not the sender's screen
        renderer.proposedSize = ProposedViewSize(width: size.width, height: nil)
        renderer.scale = scale //or everything is placed on whole points

        var picture: UIImage?
        renderer.render(rasterizationScale: scale) { drawn, draw in
            let format = UIGraphicsImageRendererFormat()
            format.scale = scale
            format.opaque = true
            format.preferredRange = .standard
            picture = UIGraphicsImageRenderer(size: size, format: format).image { context in
                (PageFelt.color ?? .systemGreen).setFill()
                context.fill(CGRect(origin: .zero, size: size))
                // A table taller than the picture is drawn smaller, whole. SwiftUI draws from the bottom left.
                let fit = min(1, size.height / max(drawn.height, 1))
                context.cgContext.translateBy(x: (size.width - drawn.width * fit) / 2, y: (size.height + drawn.height * fit) / 2)
                context.cgContext.scaleBy(x: fit, y: -fit)
                draw(context.cgContext)
            }
        }
        return picture
    }

    private static func image(_ size: CGSize, draw: (CGContext) -> Void) -> UIImage {
        let format = UIGraphicsImageRendererFormat()
        format.scale = scale
        format.preferredRange = .standard
        return UIGraphicsImageRenderer(size: size, format: format).image { draw($0.cgContext) }
    }

    // MARK: - Drawn once, for every card

    /// A card back at the largest size a picture has it. Drawing the full-size art for each card of a hand took longer
    /// than the rest of the picture.
    fileprivate static func cardBack(_ back: String) -> UIImage {
        let name = CurrentTheme.existingBackName(back)
        if let kept = keptCardBack, kept.name == name { return kept.image }
        let card = CGRect(x: 0, y: 0, width: InvitePicture.cardHeight * 0.7, height: InvitePicture.cardHeight)
        let drawn = image(card.size) { _ in UIImage(named: name)?.draw(in: card) }
        keptCardBack = (name, drawn)
        return drawn
    }
    private static var keptCardBack: (name: String, image: UIImage)?

    /// The shadow under a card, with ``shadowEdge`` round it on each side. A blur for each card is slow. In step with
    /// PocketPoker's.
    fileprivate static let cardShadow: UIImage = {
        let height = InvitePicture.cardHeight, edge = height * shadowEdge
        let size = CGSize(width: height * 0.7 + edge * 2, height: height + edge * 2)
        return image(size) { context in
            // Only the shadow is wanted, so the card that casts it is drawn outside the picture.
            context.setShadow(offset: CGSize(width: size.width, height: 1.5), blur: 7, color: UIColor.black.withAlphaComponent(0.4).cgColor)
            UIBezierPath(roundedRect: CGRect(x: edge - size.width, y: edge, width: height * 0.7, height: height), cornerRadius: height * 0.07).fill()
        }
    }()
    /// To the card's height.
    fileprivate static let shadowEdge: CGFloat = 0.06

    // MARK: - What is drawn

    private static func view(for gameType: GameType, stateData: Data) -> AnyView? {
        switch gameType {
        case .ginRummy: return gin(stateData)
        case .crazy8s: return crazy8s(stateData)
        case .golf: return golf(stateData)
        case .cribbage: return seated(stateData, name: { _ in String(localized: "Cribbage") }, hand: { $0.hands }) { CribbageTranscriptV2(gameState: $0, localParticipantID: $1) }
        case .spades: return seated(stateData, name: { _ in SpadesManager.gameName }, hand: { $0.hands }) { SpadesTranscriptV2(gameState: $0, localParticipantID: $1) }
        case .hearts: return seated(stateData, name: { _ in HeartsManager.gameName }, hand: { $0.hands }) { HeartsTranscriptV2(gameState: $0, localParticipantID: $1) }
        case .euchre: return seated(stateData, name: { _ in String(localized: "Euchre") }, hand: { $0.hands }) { EuchreTranscriptV2(gameState: $0, localParticipantID: $1) }
        case .idiot:
            return seated(stateData, name: { (table: IdiotTable) in table.rules.displayName }, hand: { $0.hands }) {
                IdiotTranscriptV2(gameState: $0, localParticipantID: $1)
            }
        case .scopa: return seated(stateData, name: { _ in String(localized: "Scopa") }, hand: { $0.hands }) { ScopaTranscriptV2(gameState: $0, localParticipantID: $1) }
        case .whot: return seated(stateData, name: { _ in String(localized: "Whot") }, hand: { $0.hands }) { WhotTranscriptV2(gameState: $0, localParticipantID: $1) }
        case .yaniv: return seated(stateData, name: { _ in String(localized: "Yaniv") }, hand: { $0.hands }) { YanivTranscriptV2(gameState: $0, localParticipantID: $1) }
        case .unknown: return nil
        }
    }

    /// A game built on `TableSession`: its invite, or its own bubble as someone with no seat sees it, which is what
    /// lies face up on the table and the scores. (Such a viewer hasn't won anything either, so drawing it counts no win.)
    private static func seated<Table: SeatedTable, HeldCard, Bubble: View>(
        _ stateData: Data, name: (Table) -> String, hand: (Table) -> [[HeldCard]], bubble: (SeatedEnvelope<Table>, UUID) -> Bubble
    ) -> AnyView? {
        guard let state = try? JSONDecoder().decode(SeatedEnvelope<Table>.self, from: stateData), state.isWellFormed else { return nil }
        if state.showsInvite {
            return AnyView(InvitePicture(name: name(state.table), joined: state.hasOpenSeat ? (state.claimedSeatCount, state.seats.count) : nil))
        }
        let hands = hand(state.table)
        let deck = state.table.actor.map { back(ofSeat: $0, in: state.cardBacks) }
        return AnyView(VStack(spacing: 6) {
            bubble(state, UUID()) //nobody's identifier: no seat, no hand
            if let deck, let seat = state.table.actor, hands.indices.contains(seat), !hands[seat].isEmpty {
                BackFan(count: hands[seat].count, back: deck).frame(height: 44, alignment: .top)
            }
        }
        .environment(\.pictureDeck, deck))
    }

    private static func gin(_ stateData: Data) -> AnyView? {
        let name = String(localized: "Gin Rummy")
        if let state = try? JSONDecoder().decode(GinRummyV2GameState.self, from: stateData) {
            if let joined = joined(state.seats, unclaimed: GinRummyManager.unclaimedSeat) { return AnyView(InvitePicture(name: name, joined: joined)) }
            if state.hands.contains(where: GinRummyValidator.canMeldAllCards) { return AnyView(GameOverTranscriptView(playerWon: true)) }
            guard state.hands.indices.contains(state.currentSeatIndex) else { return nil }
            return AnyView(PileAndHandPicture(top: state.discardPile.last, handCount: state.hands[state.currentSeatIndex].count,
                                              back: back(ofSeat: state.currentSeatIndex, in: state.seatCardBacks)))
        }
        guard let state = try? JSONDecoder().decode(GinRummyGameState.self, from: stateData) else { return nil }
        if state.turnNumber == 0 { return AnyView(InvitePicture(name: name)) }
        if state.roundWinner != nil || GinRummyValidator.canMeldAllCards(hand: state.senderHand) || GinRummyValidator.canMeldAllCards(hand: state.receiverHand) {
            return AnyView(GameOverTranscriptView(playerWon: true))
        }
        return AnyView(PileAndHandPicture(top: state.discardPile.last, handCount: state.receiverHand.count,
                                          back: GinRummyManager.shared.opponentCardBack))
    }

    private static func crazy8s(_ stateData: Data) -> AnyView? {
        if let state = try? JSONDecoder().decode(Crazy8sV2GameState.self, from: stateData) {
            let variant = state.variant ?? .crazy8s
            if let joined = joined(state.seats, unclaimed: Crazy8sManager.unclaimedSeat) { return AnyView(InvitePicture(name: variant.displayName, joined: joined)) }
            if state.hands.contains(where: \.isEmpty) { return AnyView(GameOverTranscriptView(playerWon: true)) }
            guard state.hands.indices.contains(state.currentSeatIndex) else { return nil }
            return AnyView(PileAndHandPicture(top: state.discardPile.last, chosenSuit: state.activeSuitOverride, handCount: state.hands[state.currentSeatIndex].count,
                                              back: back(ofSeat: state.currentSeatIndex, in: state.seatCardBacks)))
        }
        guard let state = try? JSONDecoder().decode(Crazy8sLegacyGameState.self, from: stateData) else { return nil }
        let variant = state.variant ?? .crazy8s
        if state.turnNumber == 0 { return AnyView(InvitePicture(name: variant.displayName)) }
        if state.senderHand.isEmpty || state.receiverHand.isEmpty { return AnyView(GameOverTranscriptView(playerWon: true)) }
        return AnyView(PileAndHandPicture(top: state.discardPile.last, chosenSuit: state.activeSuitOverride, handCount: state.receiverHand.count,
                                          back: Crazy8sManager.shared.opponentCardBack))
    }

    private static func golf(_ stateData: Data) -> AnyView? {
        let name = String(localized: "Golf")
        if let state = try? JSONDecoder().decode(GolfV2GameState.self, from: stateData) {
            if let joined = joined(state.seats, unclaimed: GolfManager.unclaimedSeat) { return AnyView(InvitePicture(name: name, joined: joined)) }
            let seat = state.currentSeatIndex
            if state.goingOutSeat == seat { return AnyView(GameOverTranscriptView(playerWon: true)) }
            guard state.hands.indices.contains(seat), state.faceUpIndices.indices.contains(seat) else { return nil }
            return AnyView(GolfPicture(cards: state.hands[seat], faceUp: state.faceUpIndices[seat], top: state.discardPile.last,
                                       back: back(ofSeat: seat, in: state.seatCardBacks)))
        }
        guard let state = try? JSONDecoder().decode(GolfGameState.self, from: stateData) else { return nil }
        if state.turnNumber == 0 { return AnyView(InvitePicture(name: name)) }
        if state.receiverFaceUpIndices.count == 6 { return AnyView(GameOverTranscriptView(playerWon: true)) }
        return AnyView(GolfPicture(cards: state.receiverHand, faceUp: state.receiverFaceUpIndices, top: state.discardPile.last,
                                   back: GolfManager.shared.opponentCardBack))
    }

    /// The card back a seat's player had equipped when they last sent something. A two-player message has only its sender's:
    /// the other player's is what the manager keeps for the table (`opponentCardBack`), from the message this one answers.
    private static func back(ofSeat seat: Int, in backs: [String]?) -> String {
        guard let backs, backs.indices.contains(seat) else { return "cardBackRed" }
        return backs[seat]
    }

    /// How many are in while a group's game still has seats to fill; nil once it hasn't.
    private static func joined(_ seats: [UUID], unclaimed: UUID) -> (Int, Int)? {
        seats.contains(unclaimed) ? (seats.filter { $0 != unclaimed }.count, seats.count) : nil
    }
}

// MARK: - The pictures

/// Every game's invite: a hand in the sender's deck reaching in from the bottom edge, and the game's name arced over it.
private struct InvitePicture: View {
    let name: String
    var joined: (count: Int, seats: Int)? = nil

    /// How far below the middle card's top the fan turns; the name bends as much, so it keeps its distance all along.
    private static let radius: CGFloat = 290
    private static let cardTop: CGFloat = 76 //from the picture's top
    static let cardHeight: CGFloat = 136
    private static let angle: Double = 8

    var body: some View {
        ZStack(alignment: .top) {
            ForEach(-2...2, id: \.self) { place in
                CardBack(name: CurrentTheme.shared.selectedName, height: Self.cardHeight)
                    .rotationEffect(.degrees(Double(place) * Self.angle),
                                    anchor: UnitPoint(x: 0.5, y: Self.radius / Self.cardHeight))
            }
            .padding(.top, Self.cardTop)

            ArcedName(name: name, radius: Self.radius)
                .frame(width: BubblePicture.size.width, height: Self.cardTop)
        }
        .environment(\.layoutDirection, .leftToRight) //which would draw the lettering in a mirror
        .frame(width: BubblePicture.size.width, height: BubblePicture.size.height, alignment: .top)
        .overlay(alignment: .bottom) {
            if let joined {
                Text("Joined: \(joined.count) / \(joined.seats)")
                    .font(.system(.subheadline, design: .serif, weight: .semibold))
                    .foregroundStyle(.white)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 5)
                    .background(Capsule().fill(.black.opacity(0.7)))
                    .padding(.bottom, 10)
            }
        }
        .clipped()
    }
}

/// A game's name bent along an arc, as large as fits, its middle letter halfway down the frame. The bent
/// thing is the outline of the whole line as Core Text sets it and not each letter's place, so names in Arabic and Hindi,
/// whose letters are joined, bend like the rest.
private struct ArcedName: View {
    let radius: CGFloat

    private static let room = CGSize(width: 244, height: 48)
    private let outline: CGPath
    private let ink: CGRect
    private let letterMiddle: CGFloat //of a letter of ordinary height: an accent or a tail doesn't move the name
    private let scale: CGFloat

    init(name: String, radius: CGFloat) {
        self.radius = radius
        // In capitals, but "8s" and Turkish "8’li" as they are. By no language's own rules: Turkish leaves most names in
        // English, and would dot their capital I's.
        let words = name.split(separator: " ").map { $0.contains(where: \.isNumber) ? String($0) : $0.uppercased() }
        (outline, letterMiddle) = Self.outline(of: words.joined(separator: " "))
        ink = outline.boundingBoxOfPath
        let fit = min(Self.room.width / max(ink.width, 1), Self.room.height / max(ink.height, 1))
        // The letters' tops lean outward past their feet, the more the taller they are.
        let spread = 2 * sin(ink.width * fit / 2 / radius) * (radius + ink.height * fit)
        scale = fit * min(1, Self.room.width / max(spread, 1))
    }

    /// Where the lowest ink is at the middle, at least a little clear of both edges.
    private func foot(in height: CGFloat) -> CGFloat {
        let centred = height / 2 + (letterMiddle - ink.minY) * scale
        return max(min(centred, height - 6), ink.height * scale + 6)
    }

    var body: some View {
        GeometryReader { frame in
            Path(Self.bent(outline, ink: ink, scale: scale, radius: radius, at: CGPoint(x: frame.size.width / 2, y: foot(in: frame.size.height))))
                .fill(.white)
                .shadow(color: .black.opacity(0.45), radius: 2.5, y: 2)
        }
    }

    /// The line's outline, upright and unbent, and the height of the middle of its letters.
    private static func outline(of name: String) -> (CGPath, letterMiddle: CGFloat) {
        let system = UIFont.systemFont(ofSize: 60, weight: .heavy)
        let serif = system.fontDescriptor.withDesign(.serif).map { UIFont(descriptor: $0, size: 60) }
        let isJapanese = Bundle.main.preferredLocalizations.first == "ja" //whose serif has only thin strokes for kana
        let font = isJapanese ? system : serif ?? system
        let line = CTLineCreateWithAttributedString(NSAttributedString(string: name, attributes: [.font: font]))
        let outline = CGMutablePath()
        var middles: [CGFloat] = []
        for run in (CTLineGetGlyphRuns(line) as? [CTRun]) ?? [] {
            let count = CTRunGetGlyphCount(run)
            var glyphs = [CGGlyph](repeating: 0, count: count)
            var places = [CGPoint](repeating: .zero, count: count)
            CTRunGetGlyphs(run, CFRange(), &glyphs)
            CTRunGetPositions(run, CFRange(), &places)
            // The font that has these letters, which for most scripts is not the one asked for.
            guard let attributes = CTRunGetAttributes(run) as? [NSAttributedString.Key: Any], let runFont = attributes[.font] as? UIFont else { continue }
            for (glyph, place) in zip(glyphs, places) {
                guard let shape = CTFontCreatePathForGlyph(runFont, glyph, nil) else { continue } //a space
                outline.addPath(shape, transform: CGAffineTransform(translationX: place.x, y: place.y))
                middles.append(shape.boundingBoxOfPath.midY + place.y)
            }
        }
        return (outline, middles.isEmpty ? 0 : middles.sorted()[middles.count / 2])
    }

    /// `outline` (its y upward) scaled and bent around a point `radius` below `foot`, the middle of its lowest ink (y downward).
    private static func bent(_ outline: CGPath, ink: CGRect, scale: CGFloat, radius: CGFloat, at foot: CGPoint) -> CGPath {
        func bend(_ point: CGPoint) -> CGPoint {
            let angle = (point.x - ink.midX) * scale / radius
            let distance = radius + (point.y - ink.minY) * scale
            return CGPoint(x: foot.x + sin(angle) * distance, y: foot.y + radius - cos(angle) * distance)
        }
        let result = CGMutablePath()
        var start = CGPoint.zero, last = CGPoint.zero
        /// A straight stroke in short steps: Hindi's is as long as the word.
        func line(to end: CGPoint) {
            let steps = max(1, Int((hypot(end.x - last.x, end.y - last.y) / 6).rounded(.up)))
            for step in 1...steps {
                let part = CGFloat(step) / CGFloat(steps)
                result.addLine(to: bend(CGPoint(x: last.x + (end.x - last.x) * part, y: last.y + (end.y - last.y) * part)))
            }
            last = end
        }
        outline.applyWithBlock { pointer in
            let element = pointer.pointee, points = element.points
            switch element.type {
            case .moveToPoint:
                start = points[0]; last = start
                result.move(to: bend(start))
            case .addLineToPoint:
                line(to: points[0])
            case .addQuadCurveToPoint:
                result.addQuadCurve(to: bend(points[1]), control: bend(points[0])); last = points[1]
            case .addCurveToPoint:
                result.addCurve(to: bend(points[2]), control1: bend(points[0]), control2: bend(points[1])); last = points[2]
            case .closeSubpath:
                if last != start { line(to: start) }
                result.closeSubpath()
            @unknown default: break
            }
        }
        return result
    }
}

/// Gin and Crazy 8s: the deck and the top of the discard pile, and under them the hand whose turn it is, from the back.
private struct PileAndHandPicture: View {
    let top: Card?
    var chosenSuit: Suit? = nil
    let handCount: Int
    let back: String

    var body: some View {
        VStack(spacing: 10) {
            HStack(spacing: 16) {
                CardBack(name: back, height: 88) //the deck is in the next player's back at the table too
                if let top {
                    PictureCard(imageName: top.imageName, height: 88)
                        .overlay(alignment: .topTrailing) {
                            if let chosenSuit { //the suit a wild card was played for
                                Image(systemName: chosenSuit.sfSymbolName)
                                    .font(.system(size: 17))
                                    .foregroundStyle(chosenSuit == .hearts || chosenSuit == .diamonds ? Color.lossRed : Color.black)
                                    .offset(x: 0.25, y: chosenSuit == .hearts ? 0.8 : 0.1) //a heart's weight is in its top
                                    .frame(width: 30, height: 30)
                                    .background(Circle().fill(.white).shadow(color: .black.opacity(0.3), radius: 2))
                                    .offset(x: 15, y: -8)
                            }
                        }
                }
            }
            BackFan(count: handCount, back: back)
                .frame(height: 66, alignment: .top)
        }
        .environment(\.pictureDeck, back)
        .environment(\.layoutDirection, .leftToRight) //a table is a diagram: its sides stay put in every language
        .frame(height: BubblePicture.size.height, alignment: .bottom)
    }
}

/// Golf: the six cards of whoever's turn it is, as they lie on the table, and the top of the discard pile.
private struct GolfPicture: View {
    let cards: [Card]
    let faceUp: Set<Int>
    let top: Card?
    let back: String

    var body: some View {
        HStack(spacing: 22) {
            VStack(spacing: 7) {
                ForEach(0..<2, id: \.self) { row in
                    HStack(spacing: 8) {
                        ForEach(0..<3, id: \.self) { column in
                            let index = row * 3 + column
                            if faceUp.contains(index), cards.indices.contains(index) {
                                PictureCard(imageName: cards[index].imageName, height: 78)
                            } else {
                                CardBack(name: back, height: 78)
                            }
                        }
                    }
                }
            }
            if let top { PictureCard(imageName: top.imageName, height: 78) }
        }
        .environment(\.pictureDeck, back)
        .environment(\.layoutDirection, .leftToRight)
        .frame(height: BubblePicture.size.height)
    }
}

// MARK: - The cards

/// A hand from the back, in its own player's deck. As in a live bubble's fan, but always inside the picture's width.
private struct BackFan: View {
    let count: Int
    let back: String

    private static let card = CGSize(width: 73, height: 104)
    private static let room = BubblePicture.size.width - 14

    /// From one card to the next.
    private var step: CGFloat { min(33, (Self.room - Self.card.width) / CGFloat(max(count - 1, 1))) }
    private var angle: Double { min(4, 24 / Double(max(count - 1, 1))) }

    var body: some View {
        let middle = Double(count - 1) / 2
        let width = Self.card.width + step * CGFloat(count - 1)
        HStack(spacing: step - Self.card.width) {
            ForEach(0..<count, id: \.self) { index in
                let place = Double(index) - middle
                CardBack(name: back, height: Self.card.height)
                    .rotationEffect(.degrees(place * angle))
                    .offset(y: abs(place) * angle * 1.1)
                    .zIndex(Double(index))
            }
        }
        .environment(\.layoutDirection, .leftToRight)
        .scaleEffect(min(1, Self.room / (width + 12)), anchor: .top) //the end cards lean out a little
        .frame(width: width, height: Self.card.height, alignment: .top)
    }
}

private struct CardBack: View {
    let name: String
    let height: CGFloat

    var body: some View {
        Image(uiImage: BubblePicture.cardBack(name))
            .resizable()
            .frame(width: height * 0.7, height: height)
            .background { CardUnderlay(height: height) }
    }
}

private struct PictureCard: View {
    let imageName: String
    let height: CGFloat

    var body: some View {
        CardView(frontImage: imageName, cardHeight: height)
            .frame(width: height * 0.7, height: height)
            .background { CardUnderlay(height: height) }
    }
}

private struct CardUnderlay: View {
    let height: CGFloat

    var body: some View {
        Image(uiImage: BubblePicture.cardShadow)
            .resizable()
            .padding(-height * BubblePicture.shadowEdge)
    }
}

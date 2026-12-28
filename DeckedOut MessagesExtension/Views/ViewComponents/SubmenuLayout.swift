//
//  SubmenuLayout.swift
//  DeckedOut
//
//  Created by Sawyer Christensen on 12/27/26.
//

import SwiftUI

/// Places a game page's back button, deck, New Game button and hand-size picker, in Messages' compact drawer
/// and in its expanded sheet, and everywhere between the two.
///
/// There is one of each view, and it moves. (The page used to be built twice, once for each height, and
/// faded from the one to the other.) Both arrangements are worked out from the space the page has at the
/// time, which Messages is itself changing meanwhile, and `expansion` is how far each view has got from
/// its compact place to its expanded one.
struct SubmenuLayout: Layout {
    /// What a view on the page is, given to it with `submenuRole(_:)`.
    enum Role: LayoutValueKey {
        case back, deck, start, picker
        static let defaultValue: Role? = nil
    }

    /// The compact arrangements. Expanded, every page is one column.
    enum Compact {
        /// The deck on the left, New Game over the hand-size picker on the right.
        case besidePicker
        /// The same, with New Game `startDrop` further down where the picker isn't shown and only keeps its room.
        case besideDeck
        /// New Game centered, as far down as it is beside a deck. The page has no deck in the layout.
        case startAlone
        /// New Game centered over the deck.
        case startOverDeck
    }

    let compact: Compact
    /// 0 in the compact drawer, 1 in the expanded sheet.
    var expansion: CGFloat
    /// Where a half folded iPhone Duo's crease runs across the page: the expanded page then stands on both sides of it.
    let crease: CGRect?
    /// Whether the page is a shut iPhone Duo's on its side: New Game is then over the cards, and they are side by side.
    let isSideways: Bool

    init(compact: Compact, isExpanded: Bool, crease: CGRect?, pose: TablePose) {
        self.compact = compact
        expansion = isExpanded ? 1 : 0
        self.crease = crease
        isSideways = pose == .sideways
    }

    var animatableData: CGFloat {
        get { expansion }
        set { expansion = newValue }
    }

    private static let columnSpacing: CGFloat = 20 //New Game to the picker under it
    private static let columnTrailing: CGFloat = 10
    private static let startDrop: CGFloat = 100
    private static let backLeading: CGFloat = 30
    /// The compact height of a page with no picker in it, as tall as the pages that have one.
    private static let compactBodyHeight: CGFloat = 290
    /// The room the expanded column keeps for a deck on a page that has none.
    private static let expandedDeckHeight: CGFloat = 200
    private static let minimumGap: CGFloat = 8

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        proposal.replacingUnspecifiedDimensions()
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var views: [Role: LayoutSubview] = [:]
        for view in subviews {
            if let role = view[Role.self] { views[role] = view }
        }

        var sizes: [Role: CGSize] = [:]
        for (role, view) in views where role != .start { sizes[role] = view.sizeThatFits(.unspecified) }
        // New Game may take what the deck leaves of the width, and wraps in a language too long for it.
        let besideDeck = compact == .besidePicker || compact == .besideDeck
        let compactRoom = besideDeck
            ? bounds.width - (sizes[.deck]?.width ?? 0) - Self.columnTrailing - 2 * Self.minimumGap
            : bounds.width
        let startProposal = ProposedViewSize(width: max(blend(compactRoom, bounds.width), 0), height: nil)
        sizes[.start] = views[.start]?.sizeThatFits(startProposal)

        let from = compactCenters(sizes, in: bounds)
        let isWide = isSideways && bounds.width > bounds.height * 1.3 // an upright one's drawer is wider than it's tall, too
        let split = crease.map { (start: $0.minY, cards: $0.maxY) } ?? (isWide ? (start: bounds.height * 0.42, cards: bounds.height * 0.42) : nil)
        let to = split.map { splitCenters(sizes, in: bounds, startAbove: $0.start, cardsBelow: $0.cards) } ?? expandedCenters(sizes, in: bounds)
        for (role, view) in views {
            guard let start = from[role], let end = to[role], let size = sizes[role] else { continue }
            view.place(at: CGPoint(x: blend(start.x, end.x), y: blend(start.y, end.y)),
                       anchor: .center,
                       proposal: role == .start ? startProposal : ProposedViewSize(size))
        }
    }

    private func blend(_ compact: CGFloat, _ expanded: CGFloat) -> CGFloat {
        compact + (expanded - compact) * expansion
    }

    private func compactCenters(_ sizes: [Role: CGSize], in bounds: CGRect) -> [Role: CGPoint] {
        let back = sizes[.back] ?? .zero, deck = sizes[.deck] ?? .zero
        let start = sizes[.start] ?? .zero, picker = sizes[.picker] ?? .zero
        let columnWidth = max(start.width, picker.width)
        let columnHeight = start.height + Self.columnSpacing + picker.height

        let bodyHeight = switch compact {
        case .besidePicker, .besideDeck: max(deck.height, columnHeight)
        case .startAlone: columnHeight
        case .startOverDeck: min(Self.compactBodyHeight, bounds.height)
        }
        let top = bounds.midY - max(bodyHeight, back.height) / 2

        var centers: [Role: CGPoint] = [
            .back: CGPoint(x: bounds.minX + Self.backLeading + back.width / 2, y: top + back.height / 2)
        ]
        switch compact {
        case .besidePicker, .besideDeck:
            let columnX = bounds.maxX - Self.columnTrailing - columnWidth / 2
            let columnTop = top + (bodyHeight - columnHeight) / 2
            let drop = compact == .besideDeck ? Self.startDrop : 0
            centers[.deck] = CGPoint(x: (bounds.minX + bounds.maxX - Self.columnTrailing - columnWidth) / 2,
                                     y: top + bodyHeight / 2)
            centers[.start] = CGPoint(x: columnX, y: columnTop + start.height / 2 + drop)
            centers[.picker] = CGPoint(x: columnX, y: columnTop + columnHeight - picker.height / 2)
        case .startAlone:
            centers[.start] = CGPoint(x: bounds.midX, y: top + start.height / 2 + Self.startDrop)
            centers[.picker] = CGPoint(x: bounds.midX, y: top + columnHeight - picker.height / 2)
        case .startOverDeck:
            centers[.start] = CGPoint(x: bounds.midX, y: top + start.height / 2)
            centers[.deck] = CGPoint(x: bounds.midX, y: top + deck.height / 2)
        }
        return centers
    }

    /// One centered column, what's left of the height shared out between its gaps.
    private func expandedCenters(_ sizes: [Role: CGSize], in bounds: CGRect) -> [Role: CGPoint] {
        let back = sizes[.back]?.height ?? 0, start = sizes[.start]?.height ?? 0
        let deck = sizes[.deck]?.height ?? Self.expandedDeckHeight
        let picker = compact == .besidePicker ? sizes[.picker]?.height ?? 0 : 0

        // Each gap is a fixed part and a number of shares.
        let beforeBack: (CGFloat, CGFloat), beforeStart: (CGFloat, CGFloat)
        let beforeDeck: (CGFloat, CGFloat), beforePicker: (CGFloat, CGFloat)
        if compact == .besidePicker {
            beforeBack = (16, 0)
            beforeStart = (16 + Self.minimumGap, 0)
            beforeDeck = (24, 1) //the stack leans 12 points up out of its frame, and had New Game sitting on it in a short sheet
            beforePicker = (0, 1)
        } else {
            beforeBack = (0, 1)
            beforeStart = (0, 1)
            beforeDeck = (0, 1)
            beforePicker = (0, 0)
        }
        let shares = beforeBack.1 + beforeStart.1 + beforeDeck.1 + beforePicker.1 + 2 //2 under everything
        let filled = beforeBack.0 + back + beforeStart.0 + start + beforeDeck.0 + deck + beforePicker.0 + picker
        let share = max((bounds.height - filled) / shares, Self.minimumGap)
        func gap(_ gap: (CGFloat, CGFloat)) -> CGFloat { gap.0 + gap.1 * share }

        // Too short for the column, as while the sheet is on its way up: it overflows both ends alike.
        var y = bounds.midY - max(filled + shares * share, bounds.height) / 2
        var centers: [Role: CGPoint] = [:]
        func add(_ role: Role, after space: CGFloat, height: CGFloat) {
            y += space
            centers[role] = CGPoint(x: bounds.midX, y: y + height / 2)
            y += height
        }
        add(.back, after: gap(beforeBack), height: back)
        add(.start, after: gap(beforeStart), height: start)
        add(.deck, after: gap(beforeDeck), height: deck)
        add(.picker, after: gap(beforePicker), height: picker)
        return centers
    }

    /// New Game over the crease, or over the wide page's cards, and those under it: the deck, and beside it the hand sizes
    /// where the page has any.
    private func splitCenters(_ sizes: [Role: CGSize], in bounds: CGRect, startAbove upperHeight: CGFloat, cardsBelow lowerTop: CGFloat) -> [Role: CGPoint] {
        let back = sizes[.back]?.height ?? 0, backTop: CGFloat = 16
        let upperMiddle = bounds.minY + (backTop + back + upperHeight) / 2
        let lowerMiddle = (bounds.minY + lowerTop + bounds.maxY) / 2
        let apart = compact == .besidePicker ? bounds.width * 0.2 : 0
        return [
            .back: CGPoint(x: bounds.midX, y: bounds.minY + backTop + back / 2),
            .start: CGPoint(x: bounds.midX, y: upperMiddle),
            .deck: CGPoint(x: bounds.midX - apart, y: lowerMiddle),
            .picker: CGPoint(x: bounds.midX + apart, y: lowerMiddle)
        ]
    }
}

extension View {
    /// Which of a game page's views this is, for `SubmenuLayout` to place.
    func submenuRole(_ role: SubmenuLayout.Role) -> some View {
        layoutValue(key: SubmenuLayout.Role.self, value: role)
    }
}

/// The font of the menu's words, a game page's serif ones among them, at a size that's set anew for every frame it
/// grows or shrinks in, so the words and what's drawn round them are measured at the size they're drawn. An animated
/// `font` has the words at one size and their frame at another on the way: New Game's button closed up behind its
/// text, and Rules lost its last letter.
struct GrowingFont: ViewModifier, Animatable {
    var size: CGFloat
    let weight: Font.Weight
    var design = Font.Design.serif

    var animatableData: CGFloat {
        get { size }
        set { size = newValue }
    }

    func body(content: Content) -> some View {
        content.font(.system(size: size, weight: weight, design: design))
    }
}

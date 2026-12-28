//
//  TableShape.swift
//  DeckedOut
//
//  The shapes an iPhone Duo gives a table that an upright sheet never has:
//   - half folded and standing like a laptop, with the crease across the middle. The other players are above it and the
//     player's own hand below: nothing is drawn over the fold.
//   - shut and on its side, a sheet wider than it is tall. The games that keep score have a panel for that at the right.
//   - fully open, twice as wide as a phone. Everything on it is drawn larger (`MessagesViewController.fit`), and Golf sets
//     the other players around the deck, instead of leaving it alone in the middle.
//  Shut and upright it is lower than a phone for its width, and Gin and Crazy 8s seat a group in rows instead of an arc.
//  In every one of them Gin, Crazy 8s, Golf and Cribbage have their icons at the side (`SideButtons`).
//  Read once around each game (`TableShapeReader`). `MessagesViewController` decides the pose.
//

import SwiftUI

/// How the sheet a table is on stands. `MessagesViewController` works it out along with the table's scale, once the space
/// has settled, so that a table keeps its layout while its sheet is dragged up or down.
enum TablePose {
    case upright              // every other device
    case narrow, sideways     // a shut iPhone Duo
    case open, folded         // an open one, flat or half folded with the crease across the table
}

struct TablePoseTrait: UITraitDefinition { static let defaultValue = TablePose.upright }

private struct TablePoseKey: UITraitBridgedEnvironmentKey {
    static let defaultValue = TablePose.upright
    static func read(from traits: UITraitCollection) -> TablePose { traits[TablePoseTrait.self] }
    static func write(to traits: inout any UIMutableTraits, value: TablePose) { traits[TablePoseTrait.self] = value }
}

extension EnvironmentValues {
    var tablePose: TablePose {
        get { self[TablePoseKey.self] }
        set { self[TablePoseKey.self] = newValue }
    }
}

/// How far down a shut iPhone Duo's sheet the camera and the time come at its side, for the buttons under them (`SideButtons`).
struct StatusHeightTrait: UITraitDefinition { static let defaultValue: CGFloat = 0 }

private struct StatusHeightKey: UITraitBridgedEnvironmentKey {
    static let defaultValue: CGFloat = 0
    static func read(from traits: UITraitCollection) -> CGFloat { traits[StatusHeightTrait.self] }
    static func write(to traits: inout any UIMutableTraits, value: CGFloat) { traits[StatusHeightTrait.self] = value }
}

extension EnvironmentValues {
    fileprivate var statusHeight: CGFloat {
        get { self[StatusHeightKey.self] }
        set { self[StatusHeightKey.self] = newValue }
    }
}

struct TableShape: Equatable {
    /// What is left of the table's height above the fold and below it, each clear of it by the margin the system asks for.
    struct Crease: Equatable {
        let upperHeight: CGFloat
        let lowerHeight: CGFloat
    }

    var size: CGSize = .zero
    var crease: Crease? = nil
    var openFelt: CGRect? = nil // between the scores and the buttons of a split table, where nothing lies: the waiting pill goes there
    var sideBar: CGRect? = nil // the side of a shut iPhone Duo kept for the camera and the time, under them. It is outside `size`
    var hasNoMargins = false // an iPhone Duo's table drawn larger than on a phone: the system leaves it none at its top and bottom
    var pose = TablePose.upright
    var splitsWhenOpen = false // for a game that then sets the others around the deck

    var isSideways: Bool { pose == .sideways }
    var isDuo: Bool { pose != .upright }

    /// The panel at the side of a sideways table, and what is between the two.
    static let panelWidth: CGFloat = 250
    static let panelGap: CGFloat = 12

    /// What the cards have of the table's width.
    var cardsWidth: CGFloat {
        isSideways ? size.width - Self.panelWidth - Self.panelGap : min(crease == nil ? 520 : 640, size.width)
    }

    /// What the other seats have of it: on its side, a table sets them along the whole of its top.
    var seatsWidth: CGFloat { isSideways ? size.width : cardsWidth }

    /// Whether a table's parts stand in two groups instead of one under the other.
    var splitsTable: Bool { crease != nil || isSideways || pose == .open && splitsWhenOpen }

    /// What is over the player's own part of a split table: up to the crease, or without one all but `own`.
    func heightAbove(own: CGFloat) -> CGFloat? { crease?.upperHeight ?? (splitsTable ? size.height - own : nil) }

    /// A part's height: what never shrinks (text, gaps), and the cards that lie over one another in it.
    typealias Height = (fixed: CGFloat, cards: CGFloat)

    /// How large the cards of a split table are drawn; nil for a table in one piece. Those on it, the deck and the pile
    /// too, are as large as those in the player's hand wherever there is room for it, and all of them larger than on a
    /// phone where that would leave the table bare.
    /// - seats: the other seats' fans at their design size.
    /// - table, hand: how many cards high they are.
    /// - full: the most a card stands.
    func cardSizes(seats: Height, table: Height, panel: CGFloat, hand: Height, full: CGFloat? = nil) -> CardSizes? {
        let usual: CGFloat = 130, small: CGFloat = 84 //the hand's cards and the table's on a phone
        func share(_ room: CGFloat, among cards: CGFloat, atMost full: CGFloat) -> CardSizes {
            let alike = room / (cards + seats.cards / usual) //with the fans as much over their design size as the cards
            let card = min(full, alike >= usual ? alike : (room - seats.cards) / cards)
            if card >= min(small, full) {
                return CardSizes(seats: min(2, (room - card * cards) / seats.cards), table: card, hand: card)
            }
            let scale = max(0.5, room / (seats.cards + small * cards)) //only now do the fans shrink with the others
            return CardSizes(seats: scale, table: small * scale, hand: small * scale)
        }
        if let crease {
            let own = min(full ?? 180, (crease.lowerHeight - panel - hand.fixed) / hand.cards)
            var sizes = share(crease.upperHeight - seats.fixed - table.fixed, among: table.cards, atMost: own)
            sizes.hand = min(own, max(usual, sizes.table))
            return sizes
        }
        return isSideways ? share(size.height - seats.fixed - table.fixed - hand.fixed, among: table.cards + hand.cards, atMost: full ?? usual) : nil
    }
}

/// How large a table's cards are drawn: the other seats' fans against their design size, the others by their height.
struct CardSizes {
    var seats: CGFloat
    var table: CGFloat
    var hand: CGFloat
}

extension TableShape {
    init(_ proxy: GeometryProxy, pose: TablePose, splitsWhenOpen: Bool, statusHeight: CGFloat, layoutDirection: LayoutDirection) {
        size = proxy.size
        self.pose = pose
        self.splitsWhenOpen = splitsWhenOpen
        if pose == .narrow || pose == .sideways {
            let insets = proxy.safeAreaInsets
            let left = layoutDirection == .leftToRight ? insets.leading : insets.trailing
            let width = max(insets.leading, insets.trailing)
            let top = max(0, statusHeight - insets.top)
            sideBar = CGRect(x: left == width ? -width : size.width, y: top, width: width, height: size.height - top)
        }
        hasNoMargins = isDuo && proxy.safeAreaInsets.bottom == 0
        crease = proxy.crease.map { Crease(upperHeight: $0.minY, lowerHeight: size.height - $0.maxY) }
    }
}

extension GeometryProxy {
    /// Where a half folded iPhone Duo's crease runs across the view, with the margins the system asks for on both sides of it.
    var crease: CGRect? {
        guard #available(iOS 27.1, *) else { return nil }
        return reservedRegions(kind: .division).map(\.frame).first { $0.width > $0.height && $0.minY > 0 && $0.maxY < size.height }
    }
}

extension EnvironmentValues {
    @Entry var tableShape = TableShape()
}

/// Goes around a game's screens and tells them the shape of the space they have.
struct TableShapeReader<Content: View>: View {
    var splitsWhenOpen = false
    @ViewBuilder let content: Content
    @State private var openFelt: CGRect? = nil
    @Environment(\.tablePose) private var pose
    @Environment(\.statusHeight) private var statusHeight
    @Environment(\.layoutDirection) private var layoutDirection

    var body: some View {
        GeometryReader { proxy in
            content
                .frame(width: proxy.size.width, height: proxy.size.height)
                .environment(\.tableShape, shape(proxy))
                .coordinateSpace(.named(OpenFeltKey.space))
                .onPreferenceChange(OpenFeltKey.self) { openFelt = $0 }
        }
    }

    private func shape(_ proxy: GeometryProxy) -> TableShape {
        var shape = TableShape(proxy, pose: pose, splitsWhenOpen: splitsWhenOpen, statusHeight: statusHeight, layoutDirection: layoutDirection)
        if shape.splitsTable { shape.openFelt = openFelt }
        return shape
    }
}

// MARK: - The buttons

/// A table's buttons on an iPhone Duo: one under the other at the side, out of the cards' way. On a shut one they are
/// where the system puts an app's own bar buttons and as large as those, though a Messages extension gets no such bar.
/// On an open one they are at the right of the player's own cards.
struct SideButtons<Buttons: View, Passing: View>: View {
    @ViewBuilder let buttons: Buttons
    /// The one that comes and goes, at the end where it moves none of the others.
    @ViewBuilder let passing: Passing
    @Environment(\.tableShape) private var shape

    // The system's, in points of the screen.
    private static var button: CGFloat { 49 }
    private static var gap: CGFloat { 16 }
    private static var bar: (width: CGFloat, center: CGFloat) { (76, 40) } // its middle is that far from the screen's edge

    var body: some View {
        if let bar = shape.sideBar {
            let point = bar.width / Self.bar.width //the table is drawn smaller than the screen
            let center = bar.minX < 0 ? Self.bar.center : Self.bar.width - Self.bar.center
            VStack(spacing: Self.gap * point) {
                buttons
                passing
            }
            .environment(\.sideButtonSize, Self.button * point)
            .frame(width: 0)
            .offset(x: bar.minX + center * point, y: bar.minY)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        } else if shape.isDuo {
            VStack(spacing: Self.gap) {
                passing
                buttons
            }
            .environment(\.sideButtonSize, Self.button)
            .padding(EdgeInsets(top: 0, leading: 0, bottom: 36, trailing: 18))
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
        }
    }
}

extension EnvironmentValues {
    @Entry fileprivate var sideButtonSize: CGFloat? = nil
}

private struct SideButtonLabel: ViewModifier {
    @Environment(\.sideButtonSize) private var size

    func body(content: Content) -> some View {
        content
            .frame(minWidth: size, minHeight: size)
            .contentShape(Rectangle())
    }
}

extension View {
    /// On a button's label: among the `SideButtons` it takes a bar button's room, and answers a tap anywhere in it.
    func sideButtonLabel() -> some View { modifier(SideButtonLabel()) }
}

private struct OpenFeltKey: PreferenceKey {
    static let space = "table"
    static let defaultValue: CGRect? = nil
    static func reduce(value: inout CGRect?, nextValue: () -> CGRect?) { value = value ?? nextValue() }
}

// MARK: - The table's parts

/// Where a part of a table goes when its parts stand in two groups. The spacers between them are parts, too.
enum TablePart {
    case seats // the other seats, where there can be four: above the crease, or along the whole of the top
    case table // the cards on the table, and up to three seats: above the crease, or on the left
    case panel // the scores and the buttons: below the crease, or at the right
    case hand  // the player's own: below the crease, or under the table on the left
}

private struct TablePartKey: LayoutValueKey {
    static let defaultValue = TablePart.table
}

extension View {
    func tablePart(_ part: TablePart) -> some View { layoutValue(key: TablePartKey.self, value: part) }

    /// The spacer between the scores and the buttons: see `TableShape.openFelt`.
    func isOpenFelt() -> some View {
        background {
            GeometryReader { Color.clear.preference(key: OpenFeltKey.self, value: $0.frame(in: .named(OpenFeltKey.space))) }
        }
        .tablePart(.panel)
    }
}

/// A table's parts from top to bottom: a `VStack` with no spacing. Across a crease, and on its side, it is several.
struct TableStack: Layout {
    let shape: TableShape
    let seatsAround: Bool // over a crease, the other seats have all the height above it, with the cards on the table between them
    let ownHeight: CGFloat? // what the player's own part takes of a table on its side that has no panel; nil where it has one
    private let stack: AnyLayout

    init(shape: TableShape, spacing: CGFloat? = 0, seatsAround: Bool = false, ownHeight: CGFloat? = nil) {
        self.shape = shape
        self.seatsAround = seatsAround
        self.ownHeight = ownHeight
        stack = AnyLayout(VStackLayout(spacing: spacing))
    }

    static var layoutProperties: LayoutProperties {
        var properties = LayoutProperties()
        properties.stackOrientation = .vertical //so that a Spacer in it grows down, not across
        return properties
    }

    func makeCache(subviews: Subviews) -> AnyLayout.Cache { stack.makeCache(subviews: subviews) }
    func updateCache(_ cache: inout AnyLayout.Cache, subviews: Subviews) { stack.updateCache(&cache, subviews: subviews) }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout AnyLayout.Cache) -> CGSize {
        shape.splitsTable ? proposal.replacingUnspecifiedDimensions() : stack.sizeThatFits(proposal: proposal, subviews: subviews, cache: &cache)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout AnyLayout.Cache) {
        if shape.crease != nil || ownHeight != nil, let above = shape.heightAbove(own: ownHeight ?? 0) {
            let own = shape.crease?.lowerHeight ?? bounds.height - above
            let upper = CGRect(x: bounds.minX, y: bounds.minY, width: bounds.width, height: above)
            let lower = CGRect(x: bounds.minX, y: bounds.maxY - own, width: bounds.width, height: own)
            if seatsAround {
                place(subviews, in: upper) { $0 == .seats }
                place(subviews, in: upper) { $0 == .table }
            } else {
                place(subviews, in: upper) { $0 == .seats || $0 == .table }
            }
            place(subviews, in: lower) { $0 == .panel || $0 == .hand }
        } else if shape.isSideways {
            let seats = place(subviews, in: CGRect(x: bounds.minX, y: bounds.minY, width: bounds.width, height: 0)) { $0 == .seats }
            let (panel, left) = bounds.divided(atDistance: seats, from: .minYEdge).remainder.divided(atDistance: TableShape.panelWidth, from: .maxXEdge)
            place(subviews, in: left.divided(atDistance: TableShape.panelGap, from: .maxXEdge).remainder) { $0 == .table || $0 == .hand }
            place(subviews, in: panel) { $0 == .panel }
        } else {
            stack.placeSubviews(in: bounds, proposal: proposal, subviews: subviews, cache: &cache)
        }
    }

    /// Stacks one of the groups from the top of `area`. Returns its height, which is more where it doesn't fit.
    @discardableResult
    private func place(_ subviews: Subviews, in area: CGRect, where belongs: (TablePart) -> Bool) -> CGFloat {
        let group = subviews[subviews.indices.filter { belongs(subviews[$0][TablePartKey.self]) }]
        var cache = stack.makeCache(subviews: group)
        let proposal = ProposedViewSize(area.size)
        let size = stack.sizeThatFits(proposal: proposal, subviews: group, cache: &cache)
        stack.placeSubviews(in: CGRect(x: area.midX - size.width / 2, y: area.minY, width: size.width, height: size.height), proposal: proposal, subviews: group, cache: &cache)
        return size.height
    }
}

/// The other seats of a half folded table with four of them: in columns on both sides of the cards in the middle,
/// clockwise from the viewer's left.
struct SeatColumns<Seat: View>: View {
    let seats: [Int]
    let columnWidth: CGFloat
    @ViewBuilder let seat: (_ seat: Int, _ side: HorizontalEdge) -> Seat

    var body: some View {
        let left = (seats.count + 1) / 2
        HStack(spacing: 0) {
            column(seats.prefix(left).reversed(), side: .leading)
            Spacer(minLength: 0)
            column(Array(seats.dropFirst(left)), side: .trailing)
        }
    }

    private func column(_ seats: [Int], side: HorizontalEdge) -> some View {
        VStack(spacing: 0) {
            ForEach(seats, id: \.self) { seat($0, side).frame(maxHeight: .infinity) }
        }
        .frame(width: columnWidth)
    }
}

// MARK: - What lies over a table

extension View {
    /// Keeps something centered over a table off the crease: in the middle of the half above it or of the one below.
    /// What is about the cards also stays beside the panel of a sideways table.
    func clearOfCrease(in half: VerticalEdge, besidePanel: Bool = false) -> some View {
        modifier(ClearOfCrease(half: half, besidePanel: besidePanel))
    }
}

private struct ClearOfCrease: ViewModifier {
    let half: VerticalEdge
    let besidePanel: Bool
    @Environment(\.tableShape) private var shape
    @Environment(\.layoutDirection) private var layoutDirection

    func body(content: Content) -> some View {
        let panelSide: Edge.Set = layoutDirection == .leftToRight ? .trailing : .leading //the tables are laid out left to right in every language, but not what is read over them
        let upper = shape.crease?.upperHeight ?? shape.size.height, lower = shape.crease?.lowerHeight ?? shape.size.height
        content
            .padding(half == .top ? .bottom : .top, shape.size.height - (half == .top ? upper : lower))
            .padding(panelSide, besidePanel && shape.isSideways ? TableShape.panelWidth + TableShape.panelGap : 0)
    }
}

/// The upper half of an ellipse around the deck, with a group's opponents spread evenly along it.
struct SeatArc {
    let rx: CGFloat, ry: CGFloat

    /// How large their hands are drawn: less, the more there are.
    static func handScale(of opponents: Int) -> CGFloat { 1.12 / sqrt(CGFloat(opponents)) }

    /// How far down the top hand comes, or the only one: the deck stands midway between that and the player's own hand.
    static func reach(of opponents: Int) -> CGFloat { opponents == 1 ? 187 : 33 + 150 * handScale(of: opponents) }

    private var steps: [CGFloat] { // the length of each degree of it, from the left end to the right one
        (0..<180).map { step in
            let angle = (CGFloat(step) - 89.5) * .pi / 180
            return hypot(rx * cos(angle), ry * sin(angle)) * .pi / 180
        }
    }
    var length: CGFloat { steps.reduce(0, +) }

    /// A seat's place from the middle of the deck's area, and how far it's turned; the first is at the left end.
    func seat(_ index: Int, of count: Int) -> (x: CGFloat, y: CGFloat, degrees: Double) {
        let steps = steps
        var left = steps.reduce(0, +) * CGFloat(index) / CGFloat(max(count - 1, 1)), degrees = -90.0
        for step in steps where left > step / 2 { (left, degrees) = (left - step, degrees + 1) }
        let angle = degrees * .pi / 180
        return (rx * sin(angle), -ry * cos(angle), degrees)
    }
}

/// A group's opponents over the deck of an iPhone Duo: in one row or two, whichever lets their hands be larger, seated
/// clockwise around the table from the viewer's left.
struct SeatRows {
    let width: CGFloat
    /// How large their hands are drawn.
    private(set) var handScale: CGFloat = 0
    private var rows: [[Int]] = []

    private var cellWidth: CGFloat { width / CGFloat(rows.map(\.count).max() ?? 1) }
    private var cellHeight: CGFloat { 150 * handScale * Self.fanHeight + 8 }
    private static let fanHeight: CGFloat = 1.15 // against its cards'
    private static let margin: CGFloat = 14
    /// What one hand has of the width.
    var handWidth: CGFloat { cellWidth - Self.margin }
    var height: CGFloat { CGFloat(rows.count) * cellHeight }

    init(count: Int, width: CGFloat, height room: CGFloat) {
        self.width = width
        var largest: CGFloat = 0
        for rows in [[Array(0..<count)], Self.twoRows(of: count)] where !rows[0].isEmpty {
            let cell = width / CGFloat(rows.map(\.count).max()!)
            let scale = min((room / CGFloat(rows.count) - 8) / (150 * Self.fanHeight), cell / 240, 0.95)
            guard scale > 0 else { continue }
            let drawn = HandMetrics.metrics(count: 7, availableWidth: (cell - Self.margin) / scale, scale: scale).height //cards are drawn smaller where so many don't fit side by side
            if drawn > largest * 1.05 { (largest, handScale, self.rows) = (drawn, scale, rows) }
        }
    }

    /// The first at the left end of the lower row, then along the upper one, and back along the lower. Empty for one or two.
    private static func twoRows(of count: Int) -> [[Int]] {
        guard count > 2 else { return [[]] }
        let upper = count == 3 ? 1 : (count + 1) / 2
        return [Array(1...upper), [0] + ((upper + 1)..<count).reversed()]
    }

    /// A seat's place from the middle of them all, and how far it's turned.
    func seat(_ index: Int) -> (x: CGFloat, y: CGFloat, degrees: Double) {
        let row = rows.firstIndex { $0.contains(index) } ?? 0, column = rows[row].firstIndex(of: index) ?? 0
        let x = (CGFloat(column) - CGFloat(rows[row].count - 1) / 2) * cellWidth
        return (x, (CGFloat(row) + 0.5) * cellHeight - height / 2, x / width * 20)
    }
}

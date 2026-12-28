import Foundation

// A chat of N people, each with a device of their own: a manager, its settings, and the part of the table's view that
// decides when things land. Messages are handed on as their payload and flags, as Messages would.

protocol ReleasedTable: GroupChatCapable {
    var harness: DeviceServices { get }
    var sessionID: UUID? { get }
    var deck: [Card] { get }
    var opponentHand: [Card] { get }
    var turnNumber: Int { get }
    var seats: [UUID] { get }
    var mySeatIndex: Int { get }
    var allHands: [[Card]] { get }
    var animatingOpponentSeat: Int { get }
    var isAnimatingOpponentTurn: Bool { get }
    var opponentHasWon: Bool { get }
    var hasPerformedInitialLoad: Bool { get set }
    var isShowing: Bool { get }
    var hasEnded: Bool { get }
    var phaseName: String { get }
}

protocol GinTable: ReleasedTable {
    var handSize: Int { get set }
    var isDrawing: Bool { get }
    var isDiscarding: Bool { get }
    var opponentDrewFromDeck: Bool { get }
    var indexDrawnTo: Int? { get }
    var indexDiscardedFrom: Int? { get }
    var canPlayerKnock: Bool { get }
    func drawFromDeck()
    func drawFromDiscard()
    func discardCard(card: Card)
    func requestKnock()
    func sortPlayerHand(sortState: Int)
    func opponentDrawFromDeck()
    func opponentDrawFromDiscard()
    func opponentDiscardCard(card: Card)
}

protocol Crazy8sTable: ReleasedTable {
    var isMyMove: Bool { get }
    var userNeedsToChooseSuit: Bool { get }
    var activeSuitOverride: Suit? { get }
    var pendingPlayerPenaltyDraws: Int { get }
    var opponentCardAnimatingToDiscard: Card? { get set }
    var playerCardAnimatingToDiscard: Card? { get set }
    func setVariant(_ name: String)
    func isCardPlayable(_ card: Card) -> Bool
    func discardCard(card: Card)
    func takeCard()
    func submitChosenSuit(_ suit: Suit)
    func sortPlayerHand(sortState: Int)
    func opponentDiscardCard(card: Card)
    func playerAutoDiscardLanded(card: Card)
    @MainActor func replay(motionSpeed: Double) async
}

protocol GolfTable: ReleasedTable {
    var isDrawing: Bool { get }
    var isPlacing: Bool { get }
    var hoveringCard: Card? { get }
    var drewFromDeck: Bool { get }
    var indexReplaced: Int? { get }
    var opponentDepartingFromIndex: Int? { get set }
    var playerFaceUpIndices: Set<Int> { get }
    func drawFromDeck()
    func drawFromDiscard()
    func replaceCard(at index: Int)
    func discardDrawnCard()
    func opponentReplaceCard()
}

enum Game: String { case gin, crazy8s, golf }

struct Message {
    let from: Int
    let isJoin: Bool
    let data: Data
    let is1v1: Bool
}

@MainActor
final class Device {
    let index: Int
    let id: UUID
    let isNew: Bool
    let table: any ReleasedTable
    unowned let world: World
    private(set) var isOpen = false
    var reducesMotion: Bool { get { table.harness.reducesMotion } set { table.harness.reducesMotion = newValue } }
    private var motionSpeed: Double { reducesMotion ? 0.66 : 1.0 }
    /// How long a card is in the air before the view commits it: `CardFlight.discard` and the few frames before it takes off, or
    /// what the released views wait.
    private func flight(released: Double) -> UInt64 { UInt64((isNew ? 660_000_000 : released) / motionSpeed) }

    private var hasAppeared = false
    private var shownTurn = 0
    private var flying: Card?
    private var flyingOwn: Card?
    private var departing: Int?

    init(index: Int, game: Game, isNew: Bool, world: World) {
        self.index = index
        self.isNew = isNew
        self.world = world
        id = Device.id(index)
        switch game {
        case .gin: table = isNew ? GinRummyManager() : OldGinRummyManager()
        case .crazy8s: table = isNew ? Crazy8sManager() : OldCrazy8sManager()
        case .golf: table = isNew ? GolfManager() : OldGolfManager()
        }
        table.harness.theme.selectedName = "back\(index)"
        table.onTurnCompleted = { [unowned self, unowned world] data, _ in
            world.messages.append(Message(from: self.index, isJoin: false, data: data, is1v1: self.table.is1v1))
            if self.sendsComplete { self.table.clearMidTurnState(conversationID: "") }
        }
        table.onJoinCompleted = { [unowned self, unowned world] data, _ in
            // The released host reads the flag off the manager; today's knows a join is never 1v1.
            world.messages.append(Message(from: self.index, isJoin: true, data: data, is1v1: self.isNew ? false : self.table.is1v1))
        }
    }

    nonisolated static func id(_ index: Int) -> UUID { UUID(uuidString: String(format: "5EA7%04X-0000-4000-8000-000000000000", index + 1))! }

    /// Whether Messages gets to say a move was sent before the process goes away.
    var sendsComplete = true

    /// The bubble is tapped: the table is built afresh.
    func open(_ message: Message) {
        load(message, explicit: true)
        isOpen = true
        hasAppeared = false
    }

    func close() { isOpen = false }

    /// The message arrives. It only matters to a table that is up.
    func receive(_ message: Message) {
        guard isOpen, message.from != index else { return }
        load(message, explicit: false)
    }

    private func load(_ message: Message, explicit: Bool) {
        table.loadState(from: message.data, isPlayersTurn: message.from != index, localParticipantID: id,
                        is1v1: message.is1v1, conversationID: "", isExplicitChange: explicit)
    }

    // MARK: - The view

    /// An opponent's cards are only drawn, and so only fly and land, at a seat that isn't the player's own.
    private var activeSeatIsDrawn: Bool { table.is1v1 || table.animatingOpponentSeat != table.mySeatIndex }

    func redraw() -> Bool {
        guard isOpen else { return false }
        if !hasAppeared {
            hasAppeared = true
            shownTurn = table.turnNumber
            flying = nil; flyingOwn = nil; departing = nil
            isShowingTurn = false //the view is a new one
            Clock.task {
                if !self.table.hasPerformedInitialLoad, !(self.table is Crazy8sTable) || self.table.isShowing { try? await Clock.sleep(nanoseconds: 500_000_000) }
                await self.show()
            }
            return true
        }
        var changed = false
        if table.turnNumber != shownTurn {
            shownTurn = table.turnNumber
            Clock.task { if self.table.isShowing { await self.show() } }
            changed = true
        }
        if let crazy8s = table as? Crazy8sTable {
            if crazy8s.opponentCardAnimatingToDiscard != flying {
                flying = crazy8s.opponentCardAnimatingToDiscard
                if let card = flying, activeSeatIsDrawn {
                    Clock.task {
                        guard crazy8s.opponentHand.contains(card) else { return }
                        try? await Clock.sleep(nanoseconds: self.flight(released: 500_000_000))
                        crazy8s.opponentDiscardCard(card: card)
                        crazy8s.opponentCardAnimatingToDiscard = nil
                    }
                }
                changed = true
            }
            if crazy8s.playerCardAnimatingToDiscard != flyingOwn {
                flyingOwn = crazy8s.playerCardAnimatingToDiscard
                if let card = flyingOwn {
                    Clock.task {
                        try? await Clock.sleep(nanoseconds: self.flight(released: 450_000_000))
                        crazy8s.playerAutoDiscardLanded(card: card)
                        crazy8s.playerCardAnimatingToDiscard = nil
                    }
                }
                changed = true
            }
        }
        if let golf = table as? GolfTable, golf.opponentDepartingFromIndex != departing {
            departing = golf.opponentDepartingFromIndex
            if departing != nil, activeSeatIsDrawn {
                Clock.task {
                    try? await Clock.sleep(nanoseconds: self.flight(released: 550_000_000))
                    golf.opponentReplaceCard()
                    golf.opponentDepartingFromIndex = nil
                }
            }
            changed = true
        }
        return changed
    }

    private var isShowingTurn = false

    private func show() async {
        let showsOneAtATime = isNew && !(table is Crazy8sTable) //showOpponentsTurn() in today's Gin and Golf views
        if showsOneAtATime, isShowingTurn { return }
        let hasTurnToShow = table.isShowing
        if hasTurnToShow { isShowingTurn = true }
        defer { if hasTurnToShow { isShowingTurn = false } }
        if let crazy8s = table as? Crazy8sTable {
            await crazy8s.replay(motionSpeed: motionSpeed)
        } else if let gin = table as? GinTable {
            guard gin.isShowing else { gin.hasPerformedInitialLoad = true; return }
            let held = gin.opponentHand.count
            if gin.opponentDrewFromDeck { gin.opponentDrawFromDeck() } else { gin.opponentDrawFromDiscard() }
            let hand = gin.opponentHand
            if hand.count > held, activeSeatIsDrawn {
                Clock.task {
                    try? await Clock.sleep(nanoseconds: UInt64(700_000_000 / self.motionSpeed))
                    guard let slot = gin.indexDiscardedFrom, hand.indices.contains(slot) else { return }
                    try? await Clock.sleep(nanoseconds: self.flight(released: 500_000_000))
                    gin.opponentDiscardCard(card: hand[slot])
                }
            }
            try? await Clock.sleep(nanoseconds: isNew ? UInt64(1_500_000_000 / motionSpeed) : 1_300_000_000)
            gin.hasPerformedInitialLoad = true
        } else if let golf = table as? GolfTable {
            if golf.isShowing {
                if let slot = golf.indexReplaced {
                    golf.opponentDepartingFromIndex = slot
                } else if !golf.deck.isEmpty {
                    Clock.task {
                        try? await Clock.sleep(nanoseconds: self.flight(released: 550_000_000))
                        golf.opponentReplaceCard()
                    }
                } else {
                    golf.opponentReplaceCard()
                }
            } else {
                golf.opponentReplaceCard()
            }
            try? await Clock.sleep(nanoseconds: isNew ? UInt64(800_000_000 / motionSpeed) : 800_000_000)
            golf.hasPerformedInitialLoad = true
        }
    }
}

/// Any of the three games' payloads, in either shape.
struct Payload: Decodable {
    let sessionID: UUID
    let deck: [Card]
    let discardPile: [Card]
    let turnNumber: Int
    let senderHand: [Card]?
    let receiverHand: [Card]?
    let seats: [UUID]?
    let hands: [[Card]]?
    let currentSeatIndex: Int?
    let lastPlayerSeatIndex: Int?
    let turnActions: [Crazy8sTurnAction]?

    init(_ data: Data) { self = try! JSONDecoder().decode(Payload.self, from: data) }

    /// Every participant's hand, by device, and those of seats nobody has yet.
    func hands(from sender: Int) -> [Int: [Card]] {
        if let senderHand, let receiverHand { return [sender: senderHand, 1 - sender: receiverHand] }
        var byDevice: [Int: [Card]] = [:]
        for (seat, hand) in hands!.enumerated() {
            byDevice[(0..<hands!.count).first { Device.id($0) == seats![seat] } ?? -1 - seat] = hand
        }
        return byDevice
    }

    var allCards: [Int] { (deck + discardPile + (senderHand ?? []) + (receiverHand ?? []) + (hands ?? []).flatMap { $0 }).map(\.id).sorted() }
}

@MainActor
final class World {
    let game: Game
    var dice: Dice
    private(set) var devices: [Device] = []
    var messages: [Message] = []
    var variant = "crazy8s"
    var handSize = 7
    /// Whether moves may arrive while the one before is still being shown.
    var overlaps = true

    init(game: Game, players: Int, seed: UInt64, isNew: (Int, inout Dice) -> Bool) {
        self.game = game
        dice = Dice(seed)
        DiceBox.shared = Dice(seed &* 31 &+ 7)
        for index in 0..<players { devices.append(Device(index: index, game: game, isNew: isNew(index, &dice), world: self)) }
        Clock.redraw = { [self] in devices.map { $0.redraw() }.contains(true) } //keeps this chat until the next one replaces it
    }

    var last: Message { messages.last! }
    var payload: Payload { Payload(last.data) }

    func create() {
        let creator = devices[0].table
        (creator as? GinTable)?.handSize = handSize
        (creator as? Crazy8sTable)?.setVariant(variant)
        let data = creator.createNewGameState(seats: devices.map(\.id))!
        messages.append(Message(from: 0, isJoin: false, data: data, is1v1: creator.is1v1))
    }

    /// Whose move the newest message asks for.
    var actor: Device? {
        let payload = payload
        guard let seats = payload.seats, let seat = payload.currentSeatIndex else { return devices[1 - last.from] }
        return devices.first { $0.id == seats[seat] }
    }

    func deliver() { for device in devices { device.receive(last) } }

    /// Bots that never got there, which is not the managers' doing: such a game was right for as long as it went on.
    static let unfinished = "no end after 600 turns"

    // MARK: - Whole games

    /// Plays one game out. Returns what went wrong in it, if anything: the first problem ends it.
    func play() async -> String? {
        create()
        if devices.count > 2, let problem = await fillLobby() { return problem }
        for _ in 0..<600 {
            guard let mover = devices.count > 2 && messages.last!.isJoin ? silentJoiner ?? actor : actor else { return "waits for nobody" }
            if let problem = await turn(of: mover) { return problem }
            if mover.table.hasEnded { return await end() }
        }
        return World.unfinished
    }

    /// Set once the last seat has been taken without a message.
    var silentJoiner: Device?

    /// Everyone joins.
    func fillLobby() async -> String? {
        for device in devices.dropFirst().shuffled(using: &dice) {
            device.open(last)
            await Clock.run()
            if device.table.needsToJoin { device.table.joinGame(shouldBroadcast: true) }
            await Clock.run()
            guard !device.table.needsToJoin else { return "\(name(device)): couldn't join" }
            if last.from == device.index {
                deliver()
                await Clock.run()
            } else {
                silentJoiner = device
            }
        }
        guard let joiner = silentJoiner else { return "the last joiner never took their seat" }
        if dice.chance(30) { //they look at their hand, leave, and come back to it
            joiner.open(last)
            await Clock.run()
            if joiner.table.needsToJoin { return "\(name(joiner)): told someone else took the seat they had" }
        }
        return nil
    }

    func turn(of mover: Device) async -> String? {
        let before = payload, sent = messages.count, from = last.from
        if !mover.isOpen || mover.table.sessionID != before.sessionID || dice.chance(25) { mover.open(last) }
        await Clock.run()
        if let problem = checkTables() { return problem }
        guard !mover.table.hasEnded else { return "\(name(mover)): the game is over for them, and for nobody else" }
        guard !mover.table.isShowing, mover.table.phaseName != "idlePhase" else { return "\(name(mover)): their turn never begins" }

        while messages.count == sent {
            if let problem = await act(mover) { return problem }
        }
        await Clock.run()
        guard messages.count == sent + 1 else { return "\(name(mover)): sent \(messages.count - sent) messages for one turn" }

        let after = payload
        if after.allCards != before.allCards {
            return "\(name(mover)): cards appeared or vanished"
        }
        if let problem = checkHands(before.hands(from: from), after.hands(from: mover.index), mover: mover, after: after) { return problem }
        if overlaps, dice.chance(30) { //someone opens the table just before this move reaches them, and is still being shown the last one
            let late = devices.filter { $0.index != mover.index }.randomElement(using: &dice)!
            late.open(messages[sent - 1])
            await Clock.run(seconds: Double(dice.below(30)) / 10)
        }
        deliver()
        await Clock.run()
        if let problem = checkTables() { return problem }
        if dice.chance(15), !mover.table.hasEnded { //a look at one's own last move
            mover.open(last)
            await Clock.run()
            if let problem = checkTables() { return problem }
        }
        for device in devices where dice.chance(20) { device.close() }
        return nil
    }

    private func name(_ device: Device) -> String { device.isNew ? "new" : "old" }

    /// Nobody's hand but the mover's changes, other than by what the turn's own script says it did to them.
    private func checkHands(_ before: [Int: [Card]], _ after: [Int: [Card]], mover: Device, after payload: Payload) -> String? {
        for (device, hand) in before where device >= 0 && device != mover.index { //a seat still open is the mover's own, taken without a message
            var expected = hand
            for action in payload.turnActions ?? [] {
                switch action {
                case .forceDraw(let card): if actor?.index == device { expected.append(card) }
                case .counterPlay(let card, _): expected.removeAll { $0 == card }
                case .seatPlay(let card, _, let seat): if payload.seats![seat] == Device.id(device), let slot = expected.firstIndex(of: card) { expected.remove(at: slot) }
                default: break
                }
            }
            if expected.map(\.id).sorted() != (after[device] ?? after[-1 - device] ?? []).map(\.id).sorted() { return "\(name(mover)): changed someone else's hand" }
        }
        return nil
    }

    /// Every table that is up shows what the newest message says. (One where the game has ended stops there, penalty or not.)
    func checkTables() -> String? {
        let payload = payload, hands = payload.hands(from: last.from)
        for device in devices where device.isOpen && !device.table.hasEnded && device.table.sessionID == payload.sessionID && !device.table.isJoiningPhase && device.table.turnNumber == payload.turnNumber {
            if device.table.discardPile != payload.discardPile { return "\(name(device)): the discard pile is not what was sent" }
            if device.table.deck != payload.deck { return "\(name(device)): the deck is not what was sent" }
            if let hand = hands[device.index], hand.map(\.id).sorted() != device.table.playerHand.map(\.id).sorted() { return "\(name(device)): their own hand is not what was sent" }
        }
        return nil
    }

    func end() async -> String? {
        for device in devices { device.open(last) }
        await Clock.run()
        for device in devices where !device.table.hasEnded { return "\(name(device)): never hears that the game is over" }
        let winners = devices.filter(\.table.playerHasWon)
        if winners.isEmpty { return "nobody won" }
        if winners.count > 1, game != .golf { return "\(winners.count) winners" } //a tie at golf is shared
        if game == .crazy8s, payload.hands(from: last.from)[winners[0].index]?.isEmpty != true { return "the winner still has cards" }
        for device in devices { device.open(last) } //once more, which must not count again
        await Clock.run()
        for device in devices where device.table.harness.wins.count != (device.table.playerHasWon ? 1 : 0) {
            return "\(name(device)): \(device.table.playerHasWon ? "won" : "lost"), counted \(device.table.harness.wins.count)"
        }
        return nil
    }

    // MARK: - One move

    private func act(_ mover: Device) async -> String? {
        if let gin = mover.table as? GinTable { return await act(mover, gin) }
        if let golf = mover.table as? GolfTable { return await act(mover, golf) }
        return await act(mover, mover.table as! Crazy8sTable)
    }

    private func act(_ mover: Device, _ table: Crazy8sTable) async -> String? {
        if dice.chance(10) { table.sortPlayerHand(sortState: dice.below(3)) }
        if table.userNeedsToChooseSuit {
            table.submitChosenSuit(Suit.allCases[dice.below(4)])
        } else if table.isMyMove {
            let playable = table.playerHand.filter(table.isCardPlayable)
            if playable.isEmpty {
                let held = table.playerHand.count
                table.takeCard()
                await Clock.settle()
                if table.isMyMove, table.playerHand.count == held { return "\(name(mover)): nothing to play and nothing to draw" }
            } else {
                table.discardCard(card: playable[dice.below(playable.count)])
            }
        } else {
            return "\(name(mover)): stuck in \(table.phaseName)"
        }
        await Clock.run()
        return nil
    }

    /// The player leaves in the middle of a turn, and comes back to it with the process gone.
    func leaveAndReturn(_ mover: Device) async {
        mover.table.saveMidTurnState(conversationID: "")
        mover.close()
        mover.open(last)
        await Clock.run()
    }

    private func act(_ mover: Device, _ table: GinTable) async -> String? {
        if dice.chance(10) { table.sortPlayerHand(sortState: dice.below(3)) }
        if table.isDrawing {
            let hand = table.playerHand, top = table.discardPile.last!
            let helps = hand.indices.contains { slot in GinRummyValidator.minimumDeadwoodPoints(hand: hand.indices.filter { $0 != slot }.map { hand[$0] } + [top]) < GinRummyValidator.minimumDeadwoodPoints(hand: hand) }
            if table.deck.isEmpty || helps { table.drawFromDiscard() } else { table.drawFromDeck() }
            if dice.chance(10) {
                let held = table.playerHand
                await leaveAndReturn(mover)
                if !table.isDiscarding || table.playerHand != held { return "\(name(mover)): the turn wasn't there to come back to" }
            }
        } else if table.isDiscarding {
            let hand = table.playerHand
            let left = hand.indices.map { slot in GinRummyValidator.minimumDeadwoodPoints(hand: hand.indices.filter { $0 != slot }.map { hand[$0] }) }
            let best = left.indices.filter { left[$0] == left.min()! }.randomElement(using: &dice)!
            if table.canPlayerKnock, left[best] > 0, dice.chance(30) { table.requestKnock() }
            mover.sendsComplete = !dice.chance(10)
            table.discardCard(card: hand[best])
        } else {
            return "\(name(mover)): stuck in \(table.phaseName)"
        }
        await Clock.run()
        return nil
    }

    private func act(_ mover: Device, _ table: GolfTable) async -> String? {
        if table.isDrawing {
            let fromDeck = dice.chance(50)
            if fromDeck { table.drawFromDeck() } else { table.drawFromDiscard() }
            if dice.chance(15) {
                let held = table.hoveringCard
                await leaveAndReturn(mover)
                if !table.isPlacing || table.hoveringCard != held { return "\(name(mover)): the turn wasn't there to come back to" }
                if table.drewFromDeck != fromDeck { return "\(name(mover)): forgot where the card in hand came from" }
            }
        } else if table.isPlacing {
            mover.sendsComplete = !dice.chance(10)
            if table.drewFromDeck, dice.chance(40) { table.discardDrawnCard() } else { table.replaceCard(at: dice.below(6)) }
        } else {
            return "\(name(mover)): stuck in \(table.phaseName)"
        }
        await Clock.run()
        return nil
    }
}

enum DiceBox { static var shared = Dice(0) }

import Foundation

// One check per fix, named as in docs/audit/released-games.md, run on the released managers and on today's.

@MainActor
enum Checks {
    struct Check {
        let name: String, what: String
        var crashesReleased = false
        let passes: (_ isNew: Bool) async -> Bool
    }

    static func run(only: String?) async -> Bool {
        var allRight = true
        print("check   released  now   what it takes")
        for check in all where only == nil || check.name.hasPrefix(only!) {
            let released = check.crashesReleased && only == nil ? "crashes" : await check.passes(false) ? "right" : "WRONG"
            await Clock.run()
            let now = await check.passes(true)
            await Clock.run()
            allRight = allRight && now
            print("\(check.name.padding(toLength: 7, withPad: " ", startingAt: 0)) \(released.padding(toLength: 9, withPad: " ", startingAt: 0)) \(now ? "right" : "WRONG") \(check.what)")
        }
        return allRight
    }

    // MARK: - Setting a table

    static func cards(_ text: String) -> [Card] {
        text.split(separator: " ").map { word in
            let ranks = ["A": 0, "2": 1, "3": 2, "4": 3, "5": 4, "6": 5, "7": 6, "8": 7, "9": 8, "T": 9, "J": 10, "Q": 11, "K": 12]
            let suits: [Character: Suit] = ["s": .spades, "h": .hearts, "c": .clubs, "d": .diamonds]
            return Card(suit: suits[word.last!]!, rank: Rank(rawValue: ranks[String(word.dropLast())]!)!)
        }
    }

    static func world(_ game: Game, _ players: Int, _ isNew: Bool, seed: UInt64 = 5) -> World {
        let world = World(game: game, players: players, seed: seed) { _, _ in isNew }
        world.overlaps = false //what a check is about happens in it on purpose
        return world
    }

    static func ids(_ devices: Int...) -> [UUID] { devices.map { $0 < 0 ? GinRummyManager.unclaimedSeat : Device.id($0) } }

    static func crazy8s(_ world: World, deck: String, discard: String, sender: String, receiver: String, turn: Int = 4, actions: [Crazy8sTurnAction] = [],
                        suit: Suit? = nil, variant: Crazy8sVariant = .crazy8s, from: Int = 1) {
        let state = Crazy8sLegacyGameState(sessionID: UUID(), deck: cards(deck), discardPile: cards(discard), senderHand: cards(sender), receiverHand: cards(receiver),
                                           didDiscard: !actions.isEmpty, activeSuitOverride: suit, turnNumber: turn, senderCardBack: nil, variant: variant, turnActions: actions)
        world.messages.append(Message(from: from, isJoin: false, data: try! JSONEncoder().encode(state), is1v1: true))
    }

    static func crazy8s(_ world: World, deck: String, discard: String, hands: [String], current: Int, from: Int, turn: Int = 9) {
        let state = Crazy8sV2GameState(sessionID: UUID(), deck: cards(deck), discardPile: cards(discard), seats: hands.indices.map(Device.id), hands: hands.map(cards),
                                       currentSeatIndex: current, turnNumber: turn, lastPlayerDidDiscard: false, activeSuitOverride: nil, seatCardBacks: nil,
                                       lastPlayerSeatIndex: from, directionIsReversed: false, variant: .crazy8s, turnActions: [])
        world.messages.append(Message(from: from, isJoin: false, data: try! JSONEncoder().encode(state), is1v1: false))
    }

    static func golf(_ world: World, hands: [String], deck: String, discard: String, current: Int, from: Int, goingOut: Int? = nil, slot: Int? = 0) {
        let state = GolfV2GameState(sessionID: UUID(), deck: cards(deck), discardPile: cards(discard), seats: hands.indices.map(Device.id), hands: hands.map(cards),
                                    currentSeatIndex: current, turnNumber: 9, lastPlayerDrewFromDeck: true, lastPlayerIndexReplaced: slot,
                                    faceUpIndices: hands.map { _ in [4, 5] }, goingOutSeat: goingOut, seatCardBacks: nil)
        world.messages.append(Message(from: from, isJoin: false, data: try! JSONEncoder().encode(state), is1v1: false))
    }

    static func gin(_ world: World, hands: [String], deck: String, discard: String, current: Int, from: Int, drewTo: Int?, discardedFrom: Int?) {
        let state = GinRummyV2GameState(sessionID: UUID(), deck: cards(deck), discardPile: cards(discard), seats: hands.indices.map(Device.id), hands: hands.map(cards),
                                        currentSeatIndex: current, turnNumber: 9, lastPlayerDrewFromDeck: true, lastPlayerIndexDrewTo: drewTo,
                                        lastPlayerIndexDiscardedFrom: discardedFrom, seatCardBacks: nil)
        world.messages.append(Message(from: from, isJoin: false, data: try! JSONEncoder().encode(state), is1v1: false))
    }

    static let golfHands = ["2s 3s 4s 5s 6s 7s", "2h 3h 4h 5h 6h 7h", "2c 3c 4c 5c 6c 7c", "2d 3d 4d 5d 6d 7d"]

    // MARK: - The checks

    static let all: [Check] = [
        Check(name: "C1", what: "Crazy 8s: an empty deck is refilled when someone has to draw") { isNew in
            let world = world(.crazy8s, 2, isNew)
            crazy8s(world, deck: "", discard: "3c 4c 5c 6c 9h", sender: "Ad 4d", receiver: "Ks Jc")
            let table = world.devices[0].table as! Crazy8sTable
            world.devices[0].open(world.last)
            await Clock.run()
            table.takeCard()
            await Clock.run()
            return table.playerHand.count == 3
        },
        Check(name: "C1", what: "Crazy 8s: with nothing left to draw anywhere, the turn is passed") { isNew in
            let world = world(.crazy8s, 2, isNew)
            crazy8s(world, deck: "", discard: "4c 9h", sender: "Ad 4d", receiver: "Ks Jc")
            world.devices[0].open(world.last)
            await Clock.run()
            (world.devices[0].table as! Crazy8sTable).takeCard()
            await Clock.run()
            guard world.messages.count == 2 else { return false }
            world.devices[1].open(world.last)
            await Clock.run()
            return (world.devices[1].table as! Crazy8sTable).isMyMove
        },
        Check(name: "C1", what: "Crazy 8s: a turn that takes the last card sends a refilled deck") { isNew in
            let world = world(.crazy8s, 2, isNew)
            crazy8s(world, deck: "9c", discard: "3c 4c 5c 6c 9h", sender: "Ad 4d", receiver: "Ks Jd")
            return await world.turn(of: world.devices[0]) == nil && world.payload.deck.count == 4
        },
        Check(name: "C2", what: "Crazy 8s: the player who started a stack of 2s keeps their hand") { isNew in
            let world = world(.crazy8s, 4, isNew)
            crazy8s(world, deck: "3d 4d 5d 6d Td Jd Qd", discard: "9h 3h", hands: ["2h Kc Jc", "2s 5c 7c", "7s 9d", "Tc Qc"], current: 0, from: 3)
            guard await world.turn(of: world.devices[0]) == nil, await world.turn(of: world.devices[2]) == nil else { return false }
            return world.payload.hands![0] == cards("Kc Jc")
        },
        Check(name: "C2", what: "Crazy 8s: likewise when the stack comes all the way round") { isNew in
            let world = world(.crazy8s, 3, isNew)
            crazy8s(world, deck: "3d 4d 5d 6d Td Jd Qd Kd", discard: "9h 3h", hands: ["2h Kc Jc", "2s 5c 7c", "2d 9d Tc"], current: 0, from: 2)
            //2h is answered by 2s and 2d, so its player draws the stack and plays on: kings and jacks stay unless they were played.
            guard await world.turn(of: world.devices[0]) == nil else { return false }
            let hands = world.payload.hands!
            return hands[1] == cards("5c 7c") && hands[2] == cards("9d Tc") && !hands[0].contains(cards("2h")[0])
        },
        Check(name: "C3", what: "Crazy 8s: with Reduce Motion, the opponent's card is on the pile when their turn is over") { isNew in
            let world = world(.crazy8s, 2, isNew)
            world.devices[0].reducesMotion = true
            crazy8s(world, deck: "3d 4d", discard: "5h 9h", sender: "Ad 4d", receiver: "Ks Jc", actions: [.play(cards("9h")[0], fromIndex: 1)])
            world.devices[0].open(world.last)
            await Clock.run()
            return world.devices[0].table.discardPile == cards("5h 9h") && world.devices[0].table.opponentHand == cards("Ad 4d")
        },
        Check(name: "C4", what: "Crazy 8s: made to play their last card, a 2, they win, and it's counted once") { isNew in
            let world = world(.crazy8s, 2, isNew)
            crazy8s(world, deck: "3d 4d 5d", discard: "9h 3h", sender: "2s", receiver: "2h Kc")
            guard await world.turn(of: world.devices[0]) == nil, await world.end() == nil else { return false }
            return world.devices[1].table.playerHasWon
        },
        Check(name: "C4", what: "Switch: made to play their last card, a red jack, they win, and hear of it") { isNew in
            let world = world(.crazy8s, 2, isNew)
            crazy8s(world, deck: "3d 4d 5d", discard: "9h 9s", sender: "Jh", receiver: "Js Kc", variant: .irishSwitch)
            world.devices[0].open(world.last)
            await Clock.run()
            (world.devices[0].table as! Crazy8sTable).discardCard(card: cards("Js")[0])
            await Clock.run()
            guard world.messages.count == 2, await world.end() == nil else { return false }
            return world.devices[1].table.playerHasWon
        },
        Check(name: "C4", what: "Crazy 8s: in a group, whoever that happens to is the only winner") { isNew in
            let world = world(.crazy8s, 3, isNew)
            crazy8s(world, deck: "3d 4d 5d 6d", discard: "9h 3h", hands: ["2h Kc", "2s", "9d Tc"], current: 0, from: 2)
            guard await world.turn(of: world.devices[0]) == nil, await world.end() == nil else { return false }
            return world.devices[1].table.playerHasWon
        },
        Check(name: "C6", what: "Crazy 8s: opening the bubble again during a penalty sends nothing for the turn that was left") { isNew in
            let world = world(.crazy8s, 2, isNew)
            crazy8s(world, deck: "3d 4d 5d", discard: "9h 3h", sender: "Ks 4c", receiver: "2h Kc")
            world.devices[0].open(world.last)
            await Clock.run()
            (world.devices[0].table as! Crazy8sTable).discardCard(card: cards("2h")[0])
            await Clock.run(seconds: 0.9)
            world.devices[0].open(world.messages[0])
            await Clock.run()
            return world.messages.count == 1 && world.devices[0].table.deck == cards("3d 4d 5d") && (world.devices[0].table as! Crazy8sTable).isMyMove
        },
        Check(name: "C9", what: "Crazy 8s: the chosen suit's label goes when a card is played on it, not after the draws") { isNew in
            let world = world(.crazy8s, 2, isNew)
            crazy8s(world, deck: "3d 4d 5d 6d", discard: "9h 3c", sender: "2h Kc Jd", receiver: "8c Ks 4c")
            let mine = world.devices[0], me = mine.table as! Crazy8sTable, them = world.devices[1]
            mine.open(world.last)
            await Clock.run()
            me.discardCard(card: cards("8c")[0])
            me.submitChosenSuit(.hearts)
            await Clock.run()
            them.open(world.last)
            await Clock.run()
            (them.table as! Crazy8sTable).discardCard(card: cards("2h")[0])
            await Clock.run()
            mine.receive(world.last)
            await Clock.run(seconds: 1.3)
            return me.pendingPlayerPenaltyDraws > 0 && me.activeSuitOverride == nil
        },
        Check(name: "last 2", what: "Crazy 8s (not in the audit): going out on a 2 wins on both phones, answerable or not") { isNew in
            let world = world(.crazy8s, 2, isNew)
            crazy8s(world, deck: "3d 4d 5d 6d 7d 9d", discard: "9h 3h", sender: "2s Kc", receiver: "2h")
            guard await world.turn(of: world.devices[0]) == nil, world.devices[0].table.hasEnded else { return false }
            return await world.end() == nil
        },
        Check(name: "last 2", what: "Crazy 8s (not in the audit): a released version that plays on after it isn't taken to have won") { isNew in
            let world = World(game: .crazy8s, players: 2, seed: 5) { device, _ in device == 1 && isNew }
            crazy8s(world, deck: "3d 4d 5d 6d 7d Td Jd", discard: "9h 3h", sender: "2s Kc", receiver: "2h")
            guard await world.turn(of: world.devices[0]) == nil else { return false }
            return await world.turn(of: world.devices[1]) == nil
        },
    ] + [Game.gin, .crazy8s, .golf].flatMap(shared) + [
        Check(name: "S7", what: "Crazy 8s: sorting back keeps the hand when it holds the same card twice") { isNew in
            let world = world(.crazy8s, 2, isNew)
            crazy8s(world, deck: "3d 4d", discard: "9c 9h", sender: "Ad", receiver: "Ks 7h 7h 3c")
            world.devices[0].open(world.last)
            await Clock.run()
            let table = world.devices[0].table as! Crazy8sTable
            table.sortPlayerHand(sortState: 1)
            table.discardCard(card: cards("7h")[0])
            table.sortPlayerHand(sortState: 0)
            return table.playerHand == cards("Ks 7h 3c")
        },
        Check(name: "S7", what: "Gin: likewise") { isNew in
            let world = world(.gin, 3, isNew)
            gin(world, hands: ["Ks 7h 7h 3c 9d", "2s 4s 6s 8s Ts", "2c 4c 6c 8c Tc"], deck: "3d 4d", discard: "9c 9h", current: 0, from: 2, drewTo: nil, discardedFrom: nil)
            world.devices[0].open(world.last)
            await Clock.run()
            let table = world.devices[0].table as! GinTable
            table.sortPlayerHand(sortState: 1)
            table.drawFromDeck()
            table.discardCard(card: cards("7h")[0])
            table.sortPlayerHand(sortState: 0)
            return table.playerHand == cards("Ks 7h 3c 9d 4d")
        },
        Check(name: "G5", what: "Gin: with two decks, coming back to a turn takes the drawn card off the right pile") { isNew in
            let world = world(.gin, 3, isNew)
            gin(world, hands: ["Ks 7h 4d 3c 9d", "2s 4s 6s 8s Ts", "2c 4c 6c 8c Tc"], deck: "3d 4d", discard: "9c 9h", current: 0, from: 2, drewTo: nil, discardedFrom: nil)
            world.devices[0].open(world.last)
            await Clock.run()
            (world.devices[0].table as! GinTable).drawFromDiscard()
            await world.leaveAndReturn(world.devices[0])
            return world.devices[0].table.deck == cards("3d 4d") && world.devices[0].table.discardPile == cards("9c")
        },
        Check(name: "F1", what: "Golf: the first turn of a group game shows no move, as there was none") { isNew in
            let world = world(.golf, 3, isNew)
            world.create()
            for device in world.devices.dropFirst() {
                device.open(world.last)
                await Clock.run(seconds: 0.2)
                if device.table.needsToJoin { device.table.joinGame(shouldBroadcast: true) }
                await Clock.run(seconds: 0.1)
            }
            return (world.devices[2].table as! GolfTable).isDrawing
        },
        Check(name: "F2", what: "Golf: a card drawn from the deck can still be discarded after leaving and coming back") { isNew in
            let world = world(.golf, 3, isNew)
            golf(world, hands: Array(golfHands.prefix(3)), deck: "Kd Qd Jd", discard: "Ks Qs", current: 0, from: 2)
            world.devices[0].open(world.last)
            await Clock.run()
            let table = world.devices[0].table as! GolfTable
            table.drawFromDeck()
            await world.leaveAndReturn(world.devices[0])
            table.discardDrawnCard()
            await Clock.run()
            return world.messages.count == 2 && world.payload.discardPile.last == cards("Jd")[0]
        },
        Check(name: "F3", what: "Golf: a card held in an earlier turn is not dealt into a later one") { isNew in
            let world = world(.golf, 3, isNew)
            golf(world, hands: Array(golfHands.prefix(3)), deck: "Kd Qd Jd Td 9d", discard: "Ks Qs", current: 0, from: 2)
            let mine = world.devices[0], me = mine.table as! GolfTable
            mine.open(world.last)
            await Clock.run()
            me.drawFromDeck()
            await world.leaveAndReturn(mine)
            mine.sendsComplete = false
            me.replaceCard(at: 0)
            await Clock.run()
            for other in 1...2 {
                let table = world.devices[other].table as! GolfTable
                world.devices[other].open(world.last)
                await Clock.run()
                table.drawFromDeck()
                table.replaceCard(at: 0)
                await Clock.run()
            }
            mine.open(world.last)
            await Clock.run()
            return me.isDrawing && me.hoveringCard == nil && me.discardPile == world.payload.discardPile
        },
        Check(name: "F4", what: "Golf: the final board has the cards of the seat before a loser's") { isNew in
            let world = world(.golf, 3, isNew)
            golf(world, hands: ["Ks Kh Kc Kd As Ah", "2h 3h 4h 5h 6h 7h", "2c 3c 4c 5c 6c 7c"], deck: "Td 9d", discard: "Js Qs", current: 0, from: 2, goingOut: 0)
            world.devices[1].open(world.last)
            await Clock.run()
            return world.devices[1].table.hasEnded && world.devices[1].table.opponentHand == cards("Ks Kh Kc Kd As Ah")
        },
        Check(name: "F5", what: "Golf: after opening their own last swap again, a player's next turn still begins") { isNew in
            let world = world(.golf, 3, isNew)
            golf(world, hands: Array(golfHands.prefix(3)), deck: "Kd Qd Jd Td 9d", discard: "Ks Qs", current: 0, from: 2)
            let mine = world.devices[0]
            for index in 0..<3 {
                let device = world.devices[index], table = device.table as! GolfTable
                device.open(world.last)
                await Clock.run()
                table.drawFromDeck()
                table.replaceCard(at: 0) //the same slot every time
                await Clock.run()
                if index == 0 { mine.open(world.last) } else { mine.receive(world.last) }
                await Clock.run()
            }
            return (mine.table as! GolfTable).isDrawing
        },
        Check(name: "G1", what: "Gin: five players with 10 cards each, and the first move takes the discard", crashesReleased: true) { isNew in
            let world = world(.gin, 5, isNew)
            world.handSize = 10
            world.create()
            guard await world.fillLobby() == nil else { return false }
            let before = world.payload.allCards, first = world.silentJoiner!, table = first.table as! GinTable
            table.drawFromDiscard()
            table.discardCard(card: table.playerHand[0])
            await Clock.run()
            return world.payload.allCards == before
        },
        Check(name: "G2", what: "Gin: a turn that arrives while the one before is being shown still begins") { isNew in
            let world = world(.gin, 4, isNew)
            gin(world, hands: ["As 3s 5s 7s", "2s 4s 6s 8s", "2c 4c 6c 8c", "2d 4d 6d 8d"], deck: "3h 4h 5h 6h", discard: "9c 9h", current: 1, from: 0, drewTo: nil, discardedFrom: nil)
            for index in 1...2 {
                let device = world.devices[index], table = device.table as! GinTable
                device.open(world.last)
                await Clock.run()
                table.drawFromDeck()
                table.discardCard(card: table.playerHand[0])
                await Clock.run()
            }
            let watching = world.devices[3]
            watching.open(world.messages[0])
            await Clock.run()
            watching.receive(world.messages[1])
            await Clock.run(seconds: 0.4)
            watching.receive(world.messages[2])
            await Clock.run()
            return (watching.table as! GinTable).isDrawing
        },
        Check(name: "G3", what: "Gin: a win by undercut is counted, once") { isNew in
            let world = world(.gin, 2, isNew)
            let state = GinRummyGameState(sessionID: UUID(), deck: cards("3d 4d"), discardPile: cards("9c 9h"), senderHand: cards("Ks Kh Kc 5s 5h 5d 4s"), receiverHand: cards("7s 7h 7c 8s 8h 8d As"),
                                          senderDrewFromDeck: true, indexSenderDrewTo: 7, indexSenderDiscardedFrom: 0, turnNumber: 9, senderCardBack: nil, receiverCardBack: nil,
                                          roundWinner: .receiver, roundWinType: .undercut)
            world.messages.append(Message(from: 1, isJoin: false, data: try! JSONEncoder().encode(state), is1v1: true))
            for _ in 0..<2 {
                world.devices[0].open(world.last)
                await Clock.run()
            }
            return world.devices[0].table.playerHasWon && world.devices[0].table.harness.wins.count == 1
        },
        Check(name: "G4", what: "Gin: everyone hears of a win whose last move can't be shown") { isNew in
            let world = world(.gin, 4, isNew)
            gin(world, hands: ["As 3s 5s 7s 9s Js Ks", "2s 2h 2c 8s 8h 8c 8d", "2d 4c 6c Tc 7c Jc Qc", "4d 6d Td 3d 5d Qd Kd"], deck: "3h 4h 5h 6h", discard: "9c 9h", current: 2, from: 1, drewTo: nil, discardedFrom: 3)
            world.devices[3].open(world.last)
            await Clock.run()
            return world.devices[3].table.hasEnded && world.devices[3].table.opponentHasWon
        },
    ]

    /// What the three games do the same way, and got wrong the same way.
    static func shared(_ game: Game) -> [Check] {
        let title = [Game.gin: "Gin", .crazy8s: "Crazy 8s", .golf: "Golf"][game]!
        return [
            Check(name: "S1", what: "\(title): after two people join at once, the one who tries again can be followed by the rest") { isNew in
                let world = world(game, 4, isNew)
                world.create()
                for index in 1...2 { world.devices[index].open(world.messages[0]) }
                await Clock.run()
                for index in 1...2 { world.devices[index].table.joinGame(shouldBroadcast: true) }
                await Clock.run()
                world.devices[1].open(world.last) //Messages kept the other one's
                await Clock.run()
                guard world.devices[1].table.needsToJoin else { return false }
                world.devices[1].table.joinGame(shouldBroadcast: true)
                await Clock.run()
                world.devices[3].open(world.last)
                await Clock.run()
                return world.devices[3].table.seats.contains(Device.id(1)) && world.devices[3].table.seats.contains(Device.id(2))
            },
            Check(name: "S1", what: "\(title): a released version's retried join, flagged as a two-player game, can be read") { isNew in
                let world = world(game, 3, isNew)
                world.create()
                world.devices[1].open(Message(from: 0, isJoin: false, data: world.last.data, is1v1: true))
                await Clock.run()
                return world.devices[1].table.sessionID == world.payload.sessionID && !world.devices[1].table.is1v1
            },
            Check(name: "S2", what: "\(title): the last to join can leave and come back without being told someone took their seat") { isNew in
                let world = world(game, 3, isNew)
                world.create()
                guard await world.fillLobby() == nil else { return false }
                let joiner = world.silentJoiner!
                joiner.open(world.last)
                await Clock.run()
                return !joiner.table.needsToJoin && joiner.table.seats.contains(joiner.id)
            },
            Check(name: "S5", what: "\(title): someone whose seat went to another watches the game, with no seat left to join") { isNew in
                let world = world(game, 4, isNew)
                world.create()
                world.devices[1].open(world.last)
                await Clock.run()
                world.devices[1].table.joinGame(shouldBroadcast: true)
                await Clock.run()
                // The same game with its seats filled by the others, in a chat one seat short.
                var state = try! JSONSerialization.jsonObject(with: world.last.data) as! [String: Any]
                state["seats"] = [0, 2, 3, 5].map { Device.id($0).uuidString }
                state["turnNumber"] = 6
                world.messages.append(Message(from: 2, isJoin: false, data: try! JSONSerialization.data(withJSONObject: state), is1v1: false))
                world.devices[1].open(world.last)
                await Clock.run()
                return !world.devices[1].table.needsToJoin && !world.devices[1].table.isJoiningPhase
            },
            Check(name: [Game.gin: "G2", .crazy8s: "C5", .golf: "F6"][game]!, what: "\(title): a move that arrives while the one before is being shown leaves the table right") { isNew in
                for tenths in 0..<20 { //into the first move
                    let world = world(game, 4, isNew)
                    world.create()
                    guard await world.fillLobby() == nil, await world.turn(of: world.silentJoiner!) == nil else { return false }
                    let watching = world.devices.first { $0.index != world.last.from && $0.index != world.actor!.index }!
                    let mover = world.actor!, before = world.last
                    watching.close()
                    guard await world.turn(of: mover) == nil else { return false }
                    watching.open(before)
                    await Clock.run(seconds: Double(tenths) / 10)
                    watching.receive(world.last)
                    await Clock.run()
                    if world.checkTables() != nil || watching.table.isShowing { return false }
                }
                return true
            },
            Check(name: "S6", what: "\(title): opening one's own last move again shows the table as it was left") { isNew in
                let world = world(game, 3, isNew)
                world.create()
                guard await world.fillLobby() == nil else { return false }
                for _ in 0..<3 {
                    guard let mover = world.last.isJoin ? world.silentJoiner : world.actor, await world.turn(of: mover) == nil else { return false }
                    if mover.table.hasEnded { return true }
                    mover.open(world.last)
                    await Clock.run()
                    if world.checkTables() != nil || mover.table.isAnimatingOpponentTurn { return false }
                }
                return true
            },
        ]
    }
}

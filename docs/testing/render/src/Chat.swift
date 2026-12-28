import SwiftUI

/// One picture a game asks for in src/games/<game>.swift, and the moment it is taken: the first time, in games played
/// from the seed, that someone of its kind is looking at the table and `when` is true.
@MainActor struct Picture {
    enum Who {
        case turn        // the player the game is waiting on, with everything shown and nothing decided yet
        case waiting     // anyone else at the table, with everything shown
        case watching    // someone in the chat with no seat, with everything shown
        case playing     // someone with steps still to be shown: the view plays them from there, on its own
        case over        // anyone, once the game has ended
    }
    let label: String
    var who: Who = .turn
    /// Taken in the chat of this many people; the first of the game's chats if nil.
    var people: Int? = nil
    /// How long the view has before the picture is taken: for `.playing`, from when its first step starts.
    var seconds = 1.2
    var when: @MainActor () -> Bool = { true }
    /// What the player taps first (through the manager, as the views do), and how that is taken back.
    var taps: @MainActor () -> Void = {}
    var undo: @MainActor () -> Void = {}
}

/// What a game's own file says about it.
@MainActor protocol GamePictures {
    associatedtype Table: View
    associatedtype Bubble: View
    static var game: any (GameEngine & GroupChatCapable & TableSimPlayable) { get }
    static var type: GameType { get }
    /// How many people are in the chats that are played, the fullest first (more than there are seats, so that
    /// someone watches). 2 is head to head: no lobby.
    static var chats: [Int] { get }
    static func table() -> Table
    static func bubble(_ data: Data, isFromMe: Bool, participant: UUID) -> Bubble
    static func rules() -> RulesView
    /// What goes up over the table for a moment (a panel of results the player hasn't seen, a notice) has pictures of
    /// its own. For every other one it has gone.
    static func putAwayPanels()
    static var pictures: [Picture] { get }
}

extension GamePictures {
    static func rules() -> RulesView { RulesView(gameType: type) }
    static func putAwayPanels() {}
}

/// A chat of `people` playing one game through its real manager, each message handed on as the payload its URL would
/// carry. The manager is a singleton, so it is one person's device at a time (as in the table harness).
@MainActor final class Chat<Game: GamePictures> {
    private struct Message { let sender: Int; let data: Data }
    private let game = Game.game
    private let people: Int
    private let place: Int // of this chat among the game's: 0 is the fullest, whose lobby is drawn
    private var messages: [Message] = []
    private var records: [Int: [String: Any]] = [:]
    private var me = -1

    init(people: Int) {
        self.people = people
        place = Game.chats.firstIndex(of: people) ?? 0
    }

    private var chat: String { Game.chats.count == 1 || place == 0 ? "" : people == 2 ? ", two people" : ", three people" }

    private static func id(_ person: Int) -> UUID { UUID(uuidString: String(format: "5EA7%04X-0000-4000-8000-000000000000", person + 1))! }
    private static func cardBack(_ person: Int) -> String { ["cardBackRed", "cardBackBlue", "cardBackPurple", "cardBackKoi", "cardBackSunset", "cardBackOcean"][person % 6] }

    /// The manager becomes `person`'s device, with what that device has saved about the game.
    private func become(_ person: Int) {
        guard person != me else { return }
        let defaults = UserDefaults.standard
        if let first = messages.first, let session = (try? JSONSerialization.jsonObject(with: first.data) as? [String: Any])?["sessionID"] as? String {
            let mine = defaults.dictionaryRepresentation().filter { $0.key.contains(session) }
            records[me] = mine
            mine.keys.forEach { defaults.removeObject(forKey: $0) }
            records[person]?.forEach { defaults.set($0.value, forKey: $0.key) }
        }
        me = person
        Harness.identity = person
        game.simSwitchDevice(to: person)
        CurrentTheme.shared.selectedName = Self.cardBack(person)
        game.extensionWidth = Options.width
        game.onTurnCompleted = { [unowned self] data, _ in
            messages.append(Message(sender: me, data: data))
            game.simSendSucceeded(data)
        }
        game.onJoinCompleted = { [unowned self] data, _ in messages.append(Message(sender: me, data: data)) }
    }

    private func open(_ person: Int) {
        become(person)
        let message = messages[messages.count - 1]
        game.loadState(from: message.data, isPlayersTurn: message.sender != person, localParticipantID: Self.id(person),
                       is1v1: people == 2, conversationID: Self.id(person).uuidString, isExplicitChange: true)
        if game.simLoadFailed { fail("the manager can't read message \(messages.count) of its own game: \(game.simSummary)") }
    }

    private func showEverything() {
        while game.simCommitNextStep() {}
        game.simQueueDidEmpty()
        Game.putAwayPanels()
    }

    /// The manager sends in a task of its own, so that the view has seen the move first.
    private func letItSend() { for _ in 0..<3 { Stage.pump(0.0005) } }

    /// Who acts next: nil once the game is over.
    private var next: Int? {
        if game.simIsGameOver { return nil }
        if game.simIsHeadToHead { return 1 - messages[messages.count - 1].sender }
        return game.simActors.compactMap { id in (0..<people).first { Self.id($0) == id } }.first
    }

    private var hasSeat: Bool { game.simIsHeadToHead || game.simSeats.contains(Self.id(me)) }

    // MARK: Pictures

    private func take(_ order: Int, _ label: String, seconds: Double = 1.2) {
        guard Options.wants(label) else { return }
        Stage.take(order, label, Game.table(), width: Options.width, height: Options.height, isTable: true, after: seconds)
    }

    private func takeBubble(_ order: Int, _ label: String) {
        guard Options.wants(label) else { return }
        let message = messages[messages.count - 1]
        let width = min(290, (Options.width * 0.72).rounded()) // about what Messages gives a bubble
        Stage.take(order, label, Game.bubble(message.data, isFromMe: message.sender == me, participant: Self.id(me)).fixedSize(horizontal: false, vertical: true),
                   width: width, height: nil, isTable: false, after: 0.8)
    }

    /// Takes the pictures asked for by someone who is `who` right now. True if one was taken.
    @discardableResult
    private func look(_ who: Picture.Who, _ wanted: inout Set<Int>) -> Bool {
        var took = false
        for index in wanted.sorted() {
            let picture = Game.pictures[index]
            guard picture.who == who, picture.when() else { continue }
            wanted.remove(index)
            guard Options.wants(picture.label) else { continue }
            took = true
            picture.taps()
            take(10 + index, picture.label, seconds: picture.seconds)
            picture.undo()
            if who == .playing { return true } // the view has moved the table on
        }
        return took
    }

    /// Plays one game from `seed`. The lobby, the ends and the bubbles every game has are taken in the first (`isFirst`).
    /// `wanted` holds the indices of the game's own pictures still to take.
    func play(seed: UInt64, isFirst: Bool, wanted: inout Set<Int>) {
        SimRandom.seed(seed)
        become(0)
        guard let invite = game.createNewGameState(seats: (0..<people).map(Self.id)) else { fail("no game can be made in a chat of \(people)") }
        messages.append(Message(sender: 0, data: invite))
        open(1)
        if isFirst, place == 0 || people == 2 { takeBubble(200 + 20 * place, "Bubble: invite\(chat)") }

        if !game.simIsHeadToHead {
            if isFirst, place == 0 {
                take(1, "Joining")
                open(0)
                take(2, "Lobby")
            }
            var person = 1
            while game.simActors == [SeatedLobby.unclaimedSeat], person < people {
                open(person)
                game.joinGame(shouldBroadcast: true)
                letItSend()
                if isFirst, place == 0, person == 1, game.simActors == [SeatedLobby.unclaimedSeat] { takeBubble(201, "Bubble: someone joined") }
                person += 1
            }
        }

        var bubbles = isFirst
        var turns = 0
        while turns < 4000, let actor = next {
            // Everyone else looks first, then the player the game is waiting on.
            let others = Set(wanted.map { Game.pictures[$0].who }).intersection([.waiting, .watching])
            if !others.isEmpty {
                for person in 0..<people where person != actor {
                    open(person)
                    showEverything()
                    look(hasSeat ? .waiting : .watching, &wanted)
                }
            }
            if bubbles, turns >= 14 {
                bubbles = false
                takeEveryonesBubble(actor: actor)
            }
            open(actor)
            let sent = messages.count
            play(&wanted)
            while messages.count == sent {
                look(.turn, &wanted)
                guard let tap = game.simAutoplay() else { fail("nobody can act: \(game.simSummary)") }
                if tap.hasPrefix("BUG") { print("note: \(tap)") }
                letItSend()
                play(&wanted)
            }
            turns += 1
        }
        guard game.simIsGameOver else { fail("the game is still going after \(turns) turns: \(game.simSummary)") }

        var won = !isFirst, lost = !isFirst, watched = !isFirst
        for person in 0..<people {
            open(person)
            showEverything()
            if !hasSeat {
                if !watched { watched = true; take(82 + 3 * place, "End: watching\(chat)"); takeBubble(212 + 20 * place, "Bubble: the end, watching\(chat)") }
            } else if game.simLocalPlayerWon {
                if !won { won = true; take(80 + 3 * place, "End: won\(chat)"); takeBubble(210 + 20 * place, "Bubble: won\(chat)") }
            } else if !lost { lost = true; take(81 + 3 * place, "End: lost\(chat)"); takeBubble(211 + 20 * place, "Bubble: lost\(chat)") }
            look(.over, &wanted)
        }
    }

    /// Shows the waiting steps one by one, or lets the view do it for a picture of the table while they play.
    private func play(_ wanted: inout Set<Int>) {
        while game.simPendingStepCount > 0 {
            Game.putAwayPanels()
            game.simQueueDidEmpty() // the half second a table waits before its first step has gone by
            if look(.playing, &wanted) { continue }
            _ = game.simCommitNextStep()
        }
        game.simQueueDidEmpty()
        Game.putAwayPanels()
    }

    /// The bubble as each kind of person sees it, and the notice for a move that was never sent.
    private func takeEveryonesBubble(actor: Int) {
        let sender = messages[messages.count - 1].sender
        open(actor)
        takeBubble(202 + 20 * place, "Bubble: your turn\(chat)")
        open(sender)
        showEverything()
        takeBubble(203 + 20 * place, "Bubble: waiting\(chat)")
        if place == 0 {
            game.simSendFailed(messages[messages.count - 1].data)
            take(70, "Move not sent")
            game.simSendSucceeded(messages[messages.count - 1].data)
        }
        for person in 0..<people where person != actor {
            open(person)
            guard !hasSeat else { continue }
            takeBubble(204 + 20 * place, "Bubble: watching\(chat)")
            break
        }
    }
}

@MainActor enum Shoot {
    /// Plays games from the seed until every picture has been taken, then the rules, then the contact sheet.
    static func everything<Game: GamePictures>(of _: Game.Type) {
        Stage.clear()
        for people in Game.chats {
            var wanted = Set(Game.pictures.indices.filter { (Game.pictures[$0].people ?? Game.chats[0]) == people })
            wanted = wanted.filter { Options.wants(Game.pictures[$0].label) }
            for attempt in 0..<40 {
                Chat<Game>(people: people).play(seed: Options.seed &+ UInt64(attempt) &* 1000, isFirst: attempt == 0, wanted: &wanted)
                if wanted.isEmpty { break }
            }
            for index in wanted.sorted() { print("NOT REACHED in 40 games: \(Game.pictures[index].label)") }
        }
        if Options.wants("Rules") {
            Stage.take(300, "Rules", Game.rules(), width: Options.width, height: Options.height, isTable: false, after: 0.4)
        }
        guard let sheet = Stage.contactSheet() else { fail("no picture was taken") }
        print("\(Stage.shots.count) pictures; sheet: \(sheet.path)")
    }
}

//
//  GameProtocols.swift
//  DeckedOut
//
//  What MessagesViewController asks of every game: its type, its payloads and its manager.
//  Foundation-only, so the table harness (docs/testing/table-harness) can build the real
//  managers against it outside the app.
//

import Foundation
import CoreGraphics

enum GameType: String, Codable, CaseIterable {
    // The raw value is what every message URL carries as its game type. Never change one once its game has shipped:
    // a build that doesn't know the value shows "New game! Update your app to play!".
    case ginRummy
    case crazy8s
    case golf
    // The plain names of the eight below are retired. Builds 3.8.0 and 3.9.0 were uploaded with an earlier version
    // of these games compiled in: hidden from the menu, but still answering to messages of the plain names, with a
    // payload and a lobby these games no longer use. Under the new names those builds ask for an update instead.
    case cribbage = "cribbage2"
    case spades = "spades2"
    case hearts = "hearts2"
    case euchre = "euchre2"
    case idiot = "idiot2"
    case scopa = "scopa2"
    case whot = "whot2"
    case yaniv = "yaniv2"
    case unknown

    /// The game a message of 4.1's rebuilt Gin Rummy, Crazy 8s or Golf is for. Those will be played by new managers and
    /// go out under these names, so that every version without them asks for an update instead of misreading them.
    /// This version doesn't have them: it only knows what to call them (`UpdateNoticeView`). Don't use the names for
    /// anything else, and don't let an unfinished rebuilt game answer to one in a build that ships (see above).
    static func rebuiltGame(named wireName: String) -> GameType? {
        switch wireName {
        case "ginRummy2": return .ginRummy
        case "crazy8s2": return .crazy8s
        case "golf2": return .golf
        default: return nil
        }
    }

    /// How many people a conversation needs before the game can be started in it. Texting yourself counts as two.
    var minimumChatSize: Int {
        switch self {
        case .spades, .hearts, .euchre: return 4 //four seats, no fewer
        default: return 2
        }
    }
}

// MARK: - Game State Protocols
protocol BasicGameState: Codable {
    var sessionID: UUID { get }
    var deck: [Card] { get }
    var discardPile: [Card] { get }
    var turnNumber: Int { get }
}

protocol V2GameState: BasicGameState {
    var seats: [UUID] { get }
    var hands: [[Card]] { get }
    var currentSeatIndex: Int { get }
}

// MARK: - Game Engine Protocols
protocol GameEngine: AnyObject {
    var onTurnCompleted: ((Data, GameType) -> Void)? { get set }
    var playerHand: [Card] { get }  // Used to check if a game is loaded
    var isGameOver: Bool { get }    // Used for setting iMessage captions
    var playerHasWon: Bool { get }  // Used for setting iMessage captions
    var discardPile: [Card] { get } // Used for setting iMessage summary text
    var is1v1: Bool { get }
    var extensionWidth: CGFloat { get set }

    func createNewGameState(seats: [UUID]) -> Data?
    func loadState(from data: Data, isPlayersTurn: Bool, localParticipantID: UUID, is1v1: Bool, conversationID: String, isExplicitChange: Bool)
    func saveMidTurnState(conversationID: String)
    func clearMidTurnState(conversationID: String)
}

protocol GroupChatCapable: GameEngine {
    static var unclaimedSeat: UUID { get }
    var isJoiningPhase: Bool { get }
    /// The lobby is open, and the local player has no seat in it yet.
    var needsToJoin: Bool { get }
    var onJoinCompleted: ((Data, GameType) -> Void)? { get set }
    var joinWasOverwritten: Bool { get }
    
    func joinGame(shouldBroadcast: Bool)
}

/// A game that keeps a move whose message never went out, and can send it again.
protocol MoveResending: AnyObject {
    var hasUndeliveredMove: Bool { get }
    /// Messages sent the move whose payload is `stateData`.
    func moveWasSent(_ stateData: Data)
    /// The send of `stateData` failed, or it was deleted from the input field unsent: nothing reached the conversation.
    func moveWasNotSent(_ stateData: Data)
    func resendLastMove()
    /// Likewise for a join: the seat is given back.
    func joinWasNotSent(_ stateData: Data)
}

/// A game whose manager can say which game it is holding (the payload's own session id).
protocol SessionHolding: AnyObject {
    var loadedSessionID: UUID? { get }
}

/// A game that words its own messages where the standard captions don't fit.
protocol MoveSummarizing: AnyObject {
    /// What the move just sent did, for the notification and the conversation list; nil for the standard caption.
    var lastMoveSummary: String? { get }
    /// The same for the message going out now, which may be an earlier move being sent again.
    var outgoingMoveSummary: String? { get }
    /// The caption of the message that ends the game, in the sender's words; nil for the standard ones.
    var gameOverCaption: String? { get }
}

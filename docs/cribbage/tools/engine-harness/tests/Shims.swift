import Foundation

// Stand-ins for the protocols declared in MessagesViewController.swift, so CribbageGameState.swift compiles outside the app.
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

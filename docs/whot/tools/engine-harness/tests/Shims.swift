import Foundation

// Stand-ins for the protocols declared in MessagesViewController.swift, so WhotGameState.swift compiles outside the app.
// `Card` itself is the real `Utility/CardDef.swift` (run.sh compiles it in) — `WhotV2GameState.deck`/`discardPile`/
// `hands` return `[Card]`/`[[Card]]` only to satisfy this protocol (SPEC §3.1); Whot's real deck never uses it.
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

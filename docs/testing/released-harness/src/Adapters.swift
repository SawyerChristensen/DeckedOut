import Foundation

// What the harness reads of each manager, the same for today's and for the released ones: run.sh compiles this file twice,
// the second time with every manager's name prefixed Old.

extension GinRummyManager: GinTable {
    var isDrawing: Bool { phase == .drawPhase }
    var isDiscarding: Bool { phase == .discardPhase }
    var isShowing: Bool { phase == .animationPhase || isAnimatingOpponentTurn }
    var hasEnded: Bool { phase == .gameEndPhase }
    var phaseName: String { "\(phase)" }
}

extension Crazy8sManager: Crazy8sTable {
    var isMyMove: Bool { phase == .mainPhase }
    var isShowing: Bool { phase == .animationPhase || isAnimatingOpponentTurn }
    var hasEnded: Bool { phase == .gameEndPhase }
    var phaseName: String { "\(phase)" }
    func takeCard() { _ = drawFromDeck() }
    func setVariant(_ name: String) { variant = Crazy8sVariant(rawValue: name)! }
    @MainActor func replay(motionSpeed: Double) async { await Crazy8sReplay(game: self, motionSpeed: motionSpeed).animateOpponentsTurn() }
}

extension GolfManager: GolfTable {
    var isDrawing: Bool { phase == .drawPhase }
    var isPlacing: Bool { phase == .placementPhase }
    var isShowing: Bool { phase == .animationPhase || isAnimatingOpponentTurn }
    var hasEnded: Bool { phase == .gameEndPhase }
    var phaseName: String { "\(phase)" }
}

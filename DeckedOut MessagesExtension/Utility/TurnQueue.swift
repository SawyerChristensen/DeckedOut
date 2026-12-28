//
//  TurnQueue.swift
//  DeckedOut
//
//  For Gin Rummy, Crazy 8s and Golf, whose cards only move in the game once their flight has landed: a move that arrives
//  while the one before it is still being shown waits here until that is over. Loaded at once, it had the first move's
//  last cards land on its own table, which left the turn stuck or the discard pile wrong. (The games built on
//  `TableSession` keep a queue of steps of their own.)
//

import Foundation

final class TurnQueue {
    private var opened = 0

    /// A bubble was tapped: the table is built afresh from it, and nothing that was waiting belongs on it.
    func clear() { opened += 1 }

    /// Runs `load` once `isShowingTurn` is false. Several moves can wait: the first one in starts being shown, and the
    /// next goes on waiting for that. After half a minute it loads anyway, as nothing is shown for that long.
    func wait(while isShowingTurn: @escaping () -> Bool, thenLoad load: @escaping () -> Void) {
        let opened = opened
        Task { @MainActor in
            var waits = 300
            while isShowingTurn(), waits > 0 {
                try? await Task.sleep(nanoseconds: 100_000_000) // 0.1s
                guard opened == self.opened else { return }
                waits -= 1
            }
            load()
        }
    }
}

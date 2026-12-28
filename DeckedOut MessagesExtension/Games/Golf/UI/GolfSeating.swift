//
//  GolfSeating.swift
//  DeckedOut
//
//  Where the other players sit on a table in two parts (`TableShape`), over the player's own cards: one between the deck
//  and the discard pile, more of them on both sides of the two piles and above them.
//

import SwiftUI

struct GolfSeating {
    /// Two rows of three cards, at full size.
    static let grid = CGSize(width: 91 * 3 + 24 * 2, height: 130 * 2 + 12)
    static let pileHeight: CGFloat = 130

    private(set) var scale: CGFloat = 0 // of their cards, against the player's own
    private(set) var onLeft = 0
    private(set) var above = 0
    private(set) var columns = 1        // on each side
    let pileGap: CGFloat                // between the deck and the discard pile
    var pilesWidth: CGFloat { 2 * 91 + pileGap + 70 }
    static let topPadding: CGFloat = 14
    /// How far down the seats above the piles come.
    var reach: CGFloat { above == 0 || pileGap > 100 ? 0 : Self.topPadding + Self.grid.height * scale }

    init(opponents: Int, width: CGFloat, height: CGFloat) {
        guard opponents > 1 else {
            scale = min(1, (height - 20) / Self.grid.height, (width - 2 * 91 - 120) / Self.grid.width)
            above = 1
            pileGap = Self.grid.width * scale + 50
            return
        }
        pileGap = 40
        let cell = CGSize(width: Self.grid.width + 60, height: Self.grid.height + 30) // a seat's cards, and what sets them apart from the next seat's
        for top in 0...opponents { // the arrangement with the largest cards
            let left = (opponents - top + 1) / 2
            for columns in 1...2 {
                let rows = (left + columns - 1) / columns
                var fits = min(0.8, width / (CGFloat(2 * columns * min(left, 1) + top) * cell.width))
                if left > 0 { fits = min(fits, (width - pilesWidth) / (CGFloat(2 * columns) * cell.width), height / (CGFloat(rows) * cell.height)) }
                if top > 0 { fits = min(fits, (height - Self.pileHeight - 40) / cell.height) }
                if fits > scale + 0.01 { (scale, onLeft, above, self.columns) = (fits, left, top, columns) }
            }
        }
    }

    /// The seats of one side in rows, from the top, given clockwise.
    func rows(of side: [Int], onLeft: Bool) -> [[Int]] {
        let fromTop = onLeft ? Array(side.reversed()) : side
        return stride(from: 0, to: fromTop.count, by: columns).map { Array(fromTop[$0..<min($0 + columns, fromTop.count)]) }
    }
}

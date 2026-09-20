//
//  SpadesGameView.swift
//  DeckedOut
//
//  Created by Sawyer Christensen on 9/20/26.
//

import SwiftUI

/// Placeholder until S5 builds the table: it only has to compile with the final init signature.
struct SpadesGameView: View {
    @EnvironmentObject var game: SpadesManager

    var body: some View {
        Text("Spades")
            .font(.system(.largeTitle, design: .serif, weight: .semibold))
            .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

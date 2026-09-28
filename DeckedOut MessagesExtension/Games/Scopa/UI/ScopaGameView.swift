//
//  ScopaGameView.swift
//  DeckedOut
//
//  Created by Sawyer Christensen on 9/28/26.
//

import SwiftUI

/// Placeholder until SC5 builds the table: it only has to compile with the final init signature.
struct ScopaGameView: View {
    @EnvironmentObject var game: ScopaManager

    var body: some View {
        Text("Scopa")
            .font(.system(.largeTitle, design: .serif, weight: .semibold))
            .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

//
//  WhotGameView.swift
//  DeckedOut
//
//  Created by Sawyer Christensen on 9/29/26.
//

import SwiftUI

/// Placeholder until W5 builds the table: it only has to compile with the final init signature.
struct WhotGameView: View {
    @EnvironmentObject var game: WhotManager

    var body: some View {
        Text("Whot")
            .font(.system(.largeTitle, design: .serif, weight: .semibold))
            .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

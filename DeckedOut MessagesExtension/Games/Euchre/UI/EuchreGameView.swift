//
//  EuchreGameView.swift
//  DeckedOut
//
//  Created by Sawyer Christensen on 9/20/26.
//

import SwiftUI

/// Placeholder until E5 builds the table: it only has to compile with the final init signature.
struct EuchreGameView: View {
    @EnvironmentObject var game: EuchreManager

    var body: some View {
        Text("Euchre")
            .font(.system(.largeTitle, design: .serif, weight: .semibold))
            .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

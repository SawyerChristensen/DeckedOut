//
//  IdiotGameView.swift
//  DeckedOut
//
//  Created by Sawyer Christensen on 9/20/26.
//

import SwiftUI

/// Placeholder until I5 builds the table: it only has to compile with the final init signature.
struct IdiotGameView: View {
    @EnvironmentObject var game: IdiotManager

    var body: some View {
        Text("Idiot")
            .font(.system(.largeTitle, design: .serif, weight: .semibold))
            .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

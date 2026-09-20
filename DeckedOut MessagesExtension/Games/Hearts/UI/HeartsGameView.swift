//
//  HeartsGameView.swift
//  DeckedOut
//
//  Created by Sawyer Christensen on 9/20/26.
//

import SwiftUI

/// Placeholder until H5 builds the table: it only has to compile with the final init signature.
struct HeartsGameView: View {
    @EnvironmentObject var game: HeartsManager

    var body: some View {
        Text("Hearts")
            .font(.system(.largeTitle, design: .serif, weight: .semibold))
            .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

//
//  YanivGameView.swift
//  DeckedOut
//
//  Created by Sawyer Christensen on 9/29/26.
//

import SwiftUI

/// Placeholder until Y5 builds the table: it only has to compile with the final init signature.
struct YanivGameView: View {
    @EnvironmentObject var game: YanivManager

    var body: some View {
        Text("Yaniv")
            .font(.system(.largeTitle, design: .serif, weight: .semibold))
            .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

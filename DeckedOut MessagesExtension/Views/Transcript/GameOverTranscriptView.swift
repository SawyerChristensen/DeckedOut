//
//  GameOverTranscriptView.swift
//  DeckedOut
//
//  Created by Sawyer Christensen on 4/25/26.
//

import SwiftUI

struct GameOverTranscriptView: View {
    let playerWon: Bool

    @Environment(\.displayScale) private var displayScale
    @Environment(\.isBubblePicture) private var isBubblePicture
    /// When the trophy's first glint comes: a second after the bubble comes up.
    @State private var glintsFrom: TimeInterval?

    var body: some View {
        if playerWon {
            // Polished gold with a glint on its lip now and then (`GoldTrophyGlint`; none with Reduce
            // Motion on), and no glow round it, which read too yellow beside the gold. The shadow
            // falls away from the light on the trophy's upper left; the glint, laid over it, casts none.
            GoldTrophy.image(size: 80, displayScale: displayScale)
                .shadow(color: .black.opacity(0.3), radius: 6, x: 3, y: 4)
                .overlay {
                    if let glintsFrom, !isBubblePicture {
                        GoldTrophyGlint(size: 80, start: glintsFrom)
                    }
                }
                .onAppear {
                    glintsFrom = Date.timeIntervalSinceReferenceDate + 1
                }
                .padding(.top, 10)
                .frame(height: 150)
        } else {
            Image(systemName: "xmark")
                .font(.system(size: 90))
                .fontWeight(.semibold)
                .foregroundStyle(LinearGradient(colors: [
                    Color(red: 1.0, green: 0.4, blue: 0.4),
                    Color(red: 1.0, green: 0.0, blue: 0.0)
                ],
                startPoint: .top,
                endPoint: .bottom
                ))
                .shadow(color: Color.lossRed, radius: 10)
                .shadow(color: .black.opacity(0.2), radius: 3, y: 6)
                .padding(.top, 10)
                .frame(height: 150)
        }
    }
}

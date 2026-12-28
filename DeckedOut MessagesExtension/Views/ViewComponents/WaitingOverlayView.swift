//
//  WaitingOverlayView.swift
//  DeckedOut
//
//  Created by Sawyer Christensen on 12/5/25.
//

import SwiftUI
import Combine

struct WaitingOverlayView: View {
    var joinedCount: Int? = nil
    var totalCount: Int? = nil
    var is1v1: Bool = true
    var verticalOffset: CGFloat = -10 //a game whose table has cards in the middle moves the pill to where it covers neither them nor the player's hand

    @Environment(\.tableShape) private var shape
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private var motionSpeed: Double { reduceMotion ? 0.66 : 1.0 } //animations should run at 2/3 speed when "Reduce Motion" is enabled
    @State private var isAnimating = false
    @State private var dotCount = 0

    let timer = Timer.publish(every: 0.5, on: .main, in: .common).autoconnect()
    
    private var waitingLabel: String { is1v1 ? String(localized: "Waiting for opponent") : String(localized: "Waiting for opponents") }

    var body: some View {
        ZStack {
            // The Dimmed Background
            Color.black
                .opacity(0.3)
                .ignoresSafeArea()

            // The Animated Text
            VStack(spacing: 15) {
                ZStack(alignment: .leading) {
                    Text(verbatim: "\(waitingLabel)...").opacity(0) // Sizing placeholder
                    Text(verbatim: "\(waitingLabel)\(String(repeating: ".", count: dotCount))") // verbatim: put into a localized string, the label would no longer tell the line it is Arabic or Hebrew, and the dots would come first
                }

                if let joined = joinedCount, let total = totalCount {
                    Text("Joined: \(joined) / \(total)")
                }
            }
            .environment(\.layoutDirection, .ofAppLanguage) // the dots grow at the end of the words
            .font(shape.isSideways ? .subheadline.weight(.semibold) : .headline) // the panel it stands in then is narrow
            .dynamicTypeSize(...DynamicTypeSize.accessibility1) // it lies over the table
            .foregroundColor(.white)
            .padding(.horizontal, shape.isSideways ? 14 : 25)
            .padding(.vertical, 15)
            .background(
                Rectangle()
                    .fill(Color(white: 0.15)) // basically 80% black
                    .shadow(radius: 10)
                    .cornerRadius(10)
                    .opacity(isAnimating ? 0.8 : 0.6)
            )
            .modifier(OnOpenFelt(verticalOffset: verticalOffset))
        }
        // This ensures the user cannot tap cards underneath while waiting
        .contentShape(Rectangle()) //<- this doesnt seem to do anything though
        .onAppear {
            withAnimation( //for the opacity pulse
                .easeInOut(duration: 1)
                .repeatForever(autoreverses: true)
                .speed(motionSpeed)
            ) {
                isAnimating = true
            }
        }
        .onReceive(timer) { _ in
            // Cycle dotCount from 0 to 3
            dotCount = (dotCount + 1) % 4
        }
    }
}

/// In the middle of the table, or on a split table between its scores and its buttons, off the cards.
private struct OnOpenFelt: ViewModifier {
    let verticalOffset: CGFloat
    @Environment(\.tableShape) private var shape

    func body(content: Content) -> some View {
        if let felt = shape.openFelt {
            content.position(x: felt.midX, y: felt.midY)
        } else {
            content.offset(y: verticalOffset)
        }
    }
}

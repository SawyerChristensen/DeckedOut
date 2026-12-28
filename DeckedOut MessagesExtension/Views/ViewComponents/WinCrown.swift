//
//  WinCrown.swift
//  DeckedOut
//

import SwiftUI

/// The glowing gold crown beside the menu's win count, and beside "How to Win" in the rules.
struct WinCrown: View {
    var body: some View {
        Image(systemName: "crown.fill")
            .foregroundStyle(LinearGradient(colors: [
                Color(red: 1.0, green: 1.0, blue: 0.33), // Bright Yellow at the top
                Color(red: 1.0, green: 0.7, blue: 0.3) // Orangish gold at the bottom
            ],
            startPoint: .top, // or topLeading
            endPoint: .bottom // & bottomTrailing
            ).shadow(.drop(color: .black.opacity(0.33), radius: 1.5, y: 1.5))) // the same as under the menu's win count
            .shadow(color: .orange, radius: 5)
    }
}

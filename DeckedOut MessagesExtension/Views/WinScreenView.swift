//
//  WinScreenView.swift
//  DeckedOut
//
//  Created by Sawyer Christensen on 12/5/25.
//

import SwiftUI
import StoreKit

struct WinScreenView: View {
    let playerHasWon: Bool
    let winMessage: String
    var detail: String? = nil //an optional smaller line under the message, e.g. Cribbage's "Skunk!"
    var lines: [String] = [] //optional rows under the message, e.g. Idiot's final placings
    var showsResultLine = true //false drops the "You won!"/"Your opponent won!" line for games whose loss isn't an opponent's win

    @Environment(\.requestReview) private var requestReview
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private var motionSpeed: Double { reduceMotion ? 0.66 : 1.0 } //animations should run at 2/3 speed when "Reduce Motion" is enabled
    @State private var animateIn = false
    @State private var dismissed = false
    @Environment(\.displayScale) private var displayScale
    /// When the trophy's first glint comes (`GoldTrophyGlint`): once the card has sprung in.
    @State private var glintsFrom: TimeInterval?
    /// How long the card's spring takes to bring it in, near enough.
    private static let landing: TimeInterval = 0.9
    /// The narrowest the card's contents get.
    private static let minimumWidth: CGFloat = 184

    var body: some View {
        if !dismissed {
            ZStack {
                // The dim covers the whole sheet, past the safe area and past the scale a small sheet's
                // table is drawn at: it's drawn far past all four edges, so they stay covered while the
                // page changes size, too. It takes no touches, so a clear layer over it does: a tap
                // anywhere off the card puts the card away.
                Color.black
                    .padding(-1000)
                    .opacity(animateIn ? 0.3 : 0.0)
                    .ignoresSafeArea()
                    .allowsHitTesting(false)
                Color.clear
                    .contentShape(Rectangle())
                    .ignoresSafeArea()
                    .onTapGesture { dismiss() }
                    // VoiceOver has the close button and the escape scrub instead.
                    .accessibilityHidden(true)

                VStack(spacing: 25) {
                    trophy
                        .scaleEffect(animateIn ? 1.0 : 0.5)
                        .accessibilityHidden(true) //the words under it say who won

                    VStack(spacing: 8) {
                        Text(winMessage)
                            .font(.system(size: 36, weight: .black))
                            .foregroundColor(.white)
                            .multilineTextAlignment(.center)
                            .minimumScaleFactor(0.5) //gives way to the lines under it, which say why

                        if let detail {
                            Text(detail)
                                .font(.title2.weight(.heavy))
                                .foregroundColor(.white)
                                .multilineTextAlignment(.center)
                                .lineLimit(1)
                                .minimumScaleFactor(0.6)
                        }

                        if !lines.isEmpty {
                            VStack(spacing: 2) {
                                ForEach(Array(lines.enumerated()), id: \.offset) { _, line in
                                    Text(line)
                                        .font(.subheadline.weight(.semibold))
                                        .foregroundColor(.white.opacity(0.9))
                                        .multilineTextAlignment(.center)
                                        .lineLimit(2) //a long seat name or a whole sentence wraps before it shrinks: the number is at its end
                                        .minimumScaleFactor(0.6)
                                }
                            }
                            .dynamicTypeSize(...DynamicTypeSize.accessibility1) //up to six rows, and the card has to fit the table
                            .padding(.top, 4)
                            .layoutPriority(1) //or a sentence among them shrinks to one tiny row instead of wrapping
                        }

                        if !showsResultLine {
                            EmptyView()
                        } else if playerHasWon {
                            Text("You won!")
                                .font(.headline)
                                .multilineTextAlignment(.center)
                                .foregroundColor(.white.opacity(0.9))
                        } else {
                            Text("Your opponent won!")
                                .font(.headline)
                                .multilineTextAlignment(.center)
                                .foregroundColor(.white.opacity(0.9))
                        }
                    }
                }
                // A short message ("Out!") still leaves the trophy clear of the close button.
                .frame(minWidth: Self.minimumWidth)
                // The result reads as one line, and the close button stays a control of its own.
                .accessibilityElement(children: .combine)
                // VoiceOver's own "close", the two-finger scrub, stands in for the tap off the card.
                .accessibilityAction(.escape) { dismiss() }
                .padding(.vertical, 40)
                .padding(.horizontal, 28) //the longest seat names have words that need the width
                .background(
                    RoundedRectangle(cornerRadius: 25)
                        .fill(.ultraThinMaterial)
                        .overlay(
                            RoundedRectangle(cornerRadius: 25)
                                .stroke(Color.white.opacity(0.2), lineWidth: 1)
                        )
                )
                // A plain way out, in the corner, for anyone who doesn't think to tap off the card.
                .overlay(alignment: .topTrailing) {
                    WinScreenCloseButton(action: dismiss)
                        .padding(16)
                }
                .padding(.horizontal, 16) //a long headline ("Right Opponent won!") wraps before the card reaches the sides of the screen
                .scaleEffect(animateIn ? 1.0 : 0.8)
                .opacity(animateIn ? 1.0 : 0.0)
                .clearOfCrease(in: .bottom)
            }
            .onAppear {
                withAnimation(.spring(response: 1, dampingFraction: 0.7).speed(motionSpeed)) {
                    animateIn = true
                }
                if playerHasWon { glintsFrom = Date.timeIntervalSinceReferenceDate + Self.landing / motionSpeed }
                // Every game won asks, the first one included. Nothing on the app's side can tell
                // whether the player has rated already; the system holds the sheet back on its own
                // (never more than three times a year, never in TestFlight), so asking on every win
                // costs nothing once it has been shown. (In step with PocketPoker.)
                if playerHasWon {
                    Task {
                        try? await Task.sleep(for: .seconds(1))
                        await MainActor.run { requestReview() }
                    }
                }
            }
            // VoiceOver stays on the card until it is put away: the table under it is dimmed and out of play.
            .accessibilityElement(children: .contain)
            .accessibilityAddTraits(.isModal)
            .environment(\.layoutDirection, .ofAppLanguage) // shown over a table, which is laid out left to right in every language; the result is read
            .preference(key: WinCardIsUpKey.self, value: true)
        }
    }

    /// Polished gold for a win, as in the bubble (`GameOverTranscriptView`), with a glint on its lip
    /// every few seconds; the same symbol in red for a loss.
    @ViewBuilder
    private var trophy: some View {
        if playerHasWon {
            GoldTrophy.image(size: 80, displayScale: displayScale)
                .shadow(color: .black.opacity(0.25), radius: 6, x: 3, y: 4)
                .overlay {
                    if let glintsFrom {
                        GoldTrophyGlint(size: 80, start: glintsFrom)
                    }
                }
        } else {
            Image(systemName: "trophy.fill")
                .font(.system(size: 80))
                .foregroundStyle(LinearGradient(colors: [
                    Color(red: 1.0, green: 0.4, blue: 0.4),
                    Color(red: 1.0, green: 0.0, blue: 0.0)
                ],
                startPoint: .top,
                endPoint: .bottom
                ))
                .shadow(color: Color.lossRed, radius: 10)
        }
    }

    private func dismiss() {
        withAnimation(.easeOut(duration: 0.3).speed(motionSpeed)) {
            dismissed = true
        }
    }
}

/// Set while a win card is up, for the table under it (`stepsBack(behindWinCard:)`). Gone once the card is closed.
struct WinCardIsUpKey: PreferenceKey {
    static let defaultValue = false
    static func reduce(value: inout Bool, nextValue: () -> Bool) { value = nextValue() || value }
}

extension View {
    /// Goes on a table's own things, between them and the felt. The card is centred over whatever the game has there,
    /// and cuts through names, scores and cards. While it is up they go soft and dim, so that no half of a number
    /// stands beside it; the card says all of it. They are back as soon as it is closed.
    func stepsBack(behindWinCard isUp: Bool) -> some View {
        modifier(StepsBackBehindWinCard(isUp: isUp))
    }

    /// Goes on the whole table, outside the overlay the win card is in.
    func tracksWinCard(_ isUp: Binding<Bool>) -> some View {
        onPreferenceChange(WinCardIsUpKey.self) { isUp.wrappedValue = $0 }
    }
}

private struct StepsBackBehindWinCard: ViewModifier {
    let isUp: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private var motionSpeed: Double { reduceMotion ? 0.66 : 1.0 } //animations should run at 2/3 speed when "Reduce Motion" is enabled

    func body(content: Content) -> some View {
        content
            .animation(.easeInOut(duration: 0.4).speed(motionSpeed)) { table in
                table
                    .blur(radius: isUp ? 9 : 0)
                    .opacity(isUp ? 0.55 : 1)
            }
    }
}

/// The card's close button: Apple's own, not a drawing of one. From iOS 26 the system close button
/// in Liquid Glass (`Button(role: .close)`, the X a sheet's toolbar shows); before that UIKit's
/// (`UIButton(type: .close)`), the grey disc with an X. Both bring their own X, size and "Close" in
/// every language. Both in their dark appearance whatever the phone's setting: the card is a dark
/// one with white type, and the light glass stands out on it as a bright white disc. (In step with
/// PocketPoker's `GameOverView`.)
private struct WinScreenCloseButton: View {
    let action: () -> Void

    var body: some View {
        Group {
            if #available(iOS 26.0, *) {
                // Outside a toolbar the role alone draws the word "Close"; the X is the toolbar's.
                Button(role: .close, action: action) {
                    Label {
                        Text("Close", comment: "VoiceOver accessibility label for the rules window close button")
                    } icon: {
                        Image(systemName: "xmark")
                    }
                    .labelStyle(.iconOnly)
                }
                .buttonStyle(.glass)
                .buttonBorderShape(.circle)
            } else {
                SystemCloseButton(action: action)
                    .fixedSize()
            }
        }
        .environment(\.colorScheme, .dark)
    }
}

/// UIKit's close button, for iOS 17 and 18.
struct SystemCloseButton: UIViewRepresentable {
    let action: () -> Void

    func makeUIView(context: Context) -> UIButton {
        let coordinator = context.coordinator
        let button = UIButton(type: .close, primaryAction: UIAction { _ in coordinator.action() })
        button.overrideUserInterfaceStyle = .dark
        return button
    }

    func updateUIView(_ button: UIButton, context: Context) {
        context.coordinator.action = action
    }

    func makeCoordinator() -> Coordinator { Coordinator(action: action) }

    final class Coordinator {
        var action: () -> Void
        init(action: @escaping () -> Void) { self.action = action }
    }
}

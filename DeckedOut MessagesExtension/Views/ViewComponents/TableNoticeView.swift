//
//  TableNoticeView.swift
//  DeckedOut
//
//  What every game built on `TableSession` says over its table when the game can't simply go on:
//   - the player's last move never reached the conversation: say so, and offer to send it again;
//   - the message came from a newer version of the app: ask for the update;
//   - the message couldn't be read at all.
//  One view, so the eight games say these things the same way. A game puts it over its table with
//  `.tableNotices(for: game)` and shows nothing else while `game.hasTableNotice` is true.
//

import SwiftUI

extension TableSession {
    /// One of the notices is up: the game shows no waiting pill, win screen or turn prompt under it.
    var hasTableNotice: Bool { hasUndeliveredMove || requiresUpdate || loadFailed }
}

struct TableNoticeView<Table: SeatedTable>: View {
    @ObservedObject var game: TableSession<Table>
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private var motionSpeed: Double { reduceMotion ? 0.66 : 1.0 } //animations should run at 2/3 speed when "Reduce Motion" is enabled

    var body: some View {
        ZStack {
            if game.requiresUpdate {
                notice {
                    Text("Update the app to keep playing", comment: "Notice over the table when a game message came from a newer version of the app")
                }
            } else if game.loadFailed {
                notice {
                    Text("Error loading match data.")
                }
            } else if game.hasUndeliveredMove {
                notice {
                    Text("Your move wasn't sent.", comment: "Notice over the table when the player's last move never reached the conversation")
                    Button {
                        game.resendLastMove()
                    } label: {
                        Text("Send Again", comment: "Button under the notice that the player's move wasn't sent: sends the same move again")
                            .font(.headline)
                            .lineLimit(1)
                            .minimumScaleFactor(0.6)
                            .foregroundStyle(.black)
                            .padding(.horizontal, 22)
                            .padding(.vertical, 10)
                            .background(Capsule().fill(.white))
                    }
                    .buttonStyle(.plain)
                    .accessibilityHint(Text("Sends your move again.", comment: "VoiceOver accessibility hint for the Send Again button"))
                }
            }
        }
        .animation(.easeInOut(duration: 0.5).speed(motionSpeed), value: game.hasTableNotice)
    }

    /// The dimmed table and the dark pill, as the waiting overlay draws them. The dim takes the taps, so nothing
    /// under a notice can be played.
    private func notice<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        ZStack {
            Color.black
                .opacity(0.3)
                .ignoresSafeArea()
                .contentShape(Rectangle())
                .accessibilityHidden(true)

            VStack(spacing: 14) {
                content()
            }
            .font(.headline)
            .dynamicTypeSize(...DynamicTypeSize.accessibility1) // larger than this it hides the table it is about, and long words break
            .foregroundColor(.white)
            .multilineTextAlignment(.center)
            .padding(.horizontal, 25)
            .padding(.vertical, 15)
            .background(
                RoundedRectangle(cornerRadius: 10)
                    .fill(Color(white: 0.15))
                    .opacity(0.8)
                    .shadow(radius: 10)
            )
            .padding(.horizontal, 20)
            .accessibilityElement(children: .contain)
            .accessibilityAddTraits(.isModal)
            .clearOfCrease(in: .bottom)
        }
        .transition(.opacity)
    }
}

extension View {
    /// Puts the shared notices over a table. Goes on the game view's outermost container, above its own overlays.
    func tableNotices<Table: SeatedTable>(for game: TableSession<Table>) -> some View {
        overlay { TableNoticeView(game: game) }
    }
}

/// What a game shows someone in the conversation who is following a table they have no seat at, in place of
/// the waiting pill: they aren't waiting on anyone, and nobody is waiting on them. Each game puts it where its
/// table has room for it: a watcher has no hand to play and no turn prompt, so usually there, never over cards.
struct WatchingBadge: View {
    var body: some View {
        Text("Watching", comment: "Label over the table for someone in the conversation who has no seat in this game and is following it")
            .font(.subheadline.weight(.semibold))
            .lineLimit(1)
            .fixedSize()
            .dynamicTypeSize(...DynamicTypeSize.accessibility1) // it stands in a gap between the table's own things
            .foregroundStyle(.white)
            .padding(.horizontal, 14)
            .padding(.vertical, 7)
            .background(Capsule().fill(Color(white: 0.15).opacity(0.8)))
            .accessibilityAddTraits(.isStaticText)
    }
}

/// A finished game's mark in its bubble, for whoever is looking. A seated player gets the trophy or the loss mark
/// (`GameOverTranscriptView`); someone who only watched neither won nor lost, and gets the flag.
struct SeatedGameOverMark: View {
    /// nil for someone in the conversation with no seat at the table.
    let playerWon: Bool?
    @Environment(\.isBubblePicture) private var isBubblePicture

    var body: some View {
        if let playerWon = playerWon ?? (isBubblePicture ? true : nil) { //the picture everyone gets has the winner's trophy, over the caption that says whose it is
            GameOverTranscriptView(playerWon: playerWon)
        } else {
            Image(systemName: "flag.checkered")
                .font(.system(size: 70, weight: .semibold))
                .foregroundStyle(.white.opacity(0.9))
                .shadow(color: .black.opacity(0.25), radius: 4, y: 4)
                .padding(.top, 10)
                .frame(height: 150)
                .accessibilityHidden(true) //the caption under it says the game is over
        }
    }
}

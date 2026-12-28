//
//  CribbageScoreBoardView.swift
//  DeckedOut
//
//  Created by Sawyer Christensen on 9/11/26.
//

import SwiftUI

/// The 121 board: one lane per team, the viewer's first (SPEC §5.4 + A20).
struct CribbageScoreBoardView: View {
    struct Lane: Identifiable, Equatable {
        let id: Int            // team index relative to the viewer: drives colour and glyph
        let label: String
        let score: Int
        let previousScore: Int // the back peg
        var hasWon = false     // the game is over and this lane won it
    }

    let lanes: [Lane]
    var result: String? = nil // who won, once the game is over: the crown on a lane, in words for VoiceOver

    static let laneHeight: CGFloat = 27 // at the default text size
    private static let tallestLane: CGFloat = 32
    private static let laneSpacing: CGFloat = 6
    private static let verticalPadding: CGFloat = 9

    /// What the board takes; the game view's layout sums count on it.
    static func height(lanes: Int, laneHeight: CGFloat) -> CGFloat {
        CGFloat(lanes) * min(laneHeight, tallestLane) + CGFloat(lanes - 1) * laneSpacing + verticalPadding * 2
    }

    @ScaledMetric(relativeTo: .caption) private var scaledLaneHeight = CribbageScoreBoardView.laneHeight
    private var laneHeight: CGFloat { min(scaledLaneHeight, Self.tallestLane) }

    var body: some View {
        let column = labelColumn
        return VStack(spacing: Self.laneSpacing) {
            ForEach(lanes) { lane in
                CribbageScoreLane(lane: lane, height: laneHeight, labelWidth: column.width, nameSize: column.nameSize)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, Self.verticalPadding)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(Color.black.opacity(0.28))
        )
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("Score", comment: "Cribbage VoiceOver label for the 121-point score board"))
        .accessibilityValue(Text(verbatim: (lanes.map { CribbageManager.labeled($0.label, $0.score.formatted()) } + (result.map { [$0] } ?? [])).joined(separator: ", ")))
        .accessibilityAddTraits(.updatesFrequently)
    }

    /// The label column is as wide as the longest lane name needs ("Left Opponent" and "Right Opponent" run long in
    /// many languages) beside its glyph, the place of the points it has just gained (or of the winner's crown) and a
    /// score of three digits, whatever its lane has now: the track starts in one place all game long. The longest names
    /// are drawn smaller to leave the track its share of the board, and then all of them are.
    private var labelColumn: (width: CGFloat, nameSize: CGFloat) {
        func width(_ text: String, _ size: CGFloat, _ weight: UIFont.Weight) -> CGFloat {
            (text as NSString).size(withAttributes: [.font: UIFont.systemFont(ofSize: size, weight: weight)]).width
        }
        let fullSize = laneHeight * 0.62
        let name = lanes.map { width($0.label, fullSize, .semibold) }.max() ?? 0
        let score = width(CribbageTable.winningScore.formatted(), laneHeight * CribbageScoreLane.scoreShare, .heavy)
        let rest = score + laneHeight * 1.8 + CribbageScoreLane.spacing * 4 + 4 //the glyph and the gain
        let share = 80 + laneHeight * 5 //215 at the default text size; larger text has more of the board, and the track less
        let limit = max(share, min(name * 0.8 + rest, 245)) //a name that would shrink further than this takes some of the track instead
        return (min(name + rest, limit), fullSize * min(1, (limit - rest) / max(name, 1)))
    }
}

private struct CribbageScoreLane: View {
    let lane: CribbageScoreBoardView.Lane
    let height: CGFloat
    let labelWidth: CGFloat
    let nameSize: CGFloat

    static let scoreShare: CGFloat = 0.82 // the score's size against the lane's height, which grows with the text setting
    static let spacing: CGFloat = 4

    @Environment(\.tableShape) private var shape
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private var motionSpeed: Double { reduceMotion ? 0.66 : 1.0 } //animations should run at 2/3 speed when "Reduce Motion" is enabled
    @State private var gain: Int? = nil
    @State private var gainToken = 0

    private var color: Color { CribbageSeatStyle.color(forRelativeTeam: lane.id) }
    private var glyph: String { CribbageSeatStyle.glyph(forRelativeTeam: lane.id) }

    var body: some View {
        // Beside a sideways table the board is too narrow for both on one line, and has the height for two.
        let layout = shape.isSideways ? AnyLayout(VStackLayout(spacing: 0)) : AnyLayout(HStackLayout(spacing: 8))
        return layout {
            HStack(spacing: Self.spacing) {
                Image(systemName: glyph)
                    .font(.system(size: height * 0.5, weight: .bold))
                    .foregroundStyle(color)
                Text(verbatim: lane.label)
                    .font(.system(size: nameSize, weight: .semibold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.7) //measured to fit: only for a font drawn wider than it was measured
                Spacer(minLength: 2)
                ZStack(alignment: .trailing) {
                    gainText(20).hidden() //keeps the place of the widest gain, two digits
                    if lane.hasWon { //says who won to everyone at the table, a watcher included, in the board's own terms
                        Image(systemName: "crown.fill")
                            .font(.system(size: height * 0.5, weight: .bold))
                            .foregroundStyle(Color.winYellow)
                    } else if let gain { //in the lane it belongs to, beside the score it has gone into
                        gainText(gain)
                            .foregroundStyle(color)
                            .shadow(color: .black.opacity(0.6), radius: 1)
                            .transition(.opacity)
                    }
                }
                Text(verbatim: lane.score.formatted())
                    .font(.system(size: height * Self.scoreShare, weight: .heavy, design: .rounded))
                    .monospacedDigit()
                    .contentTransition(.numericText(value: Double(lane.score)))
                    .fixedSize() //the name makes way for the score, never the other way round
            }
            .foregroundStyle(.white)
            .frame(width: shape.isSideways ? nil : labelWidth, height: height)

            track
        }
        .onChange(of: lane.score) { oldScore, newScore in
            guard newScore > oldScore else { gain = nil; return }
            gainToken += 1
            let token = gainToken
            withAnimation(.easeOut(duration: 0.2).speed(motionSpeed)) {
                gain = newScore - oldScore
            }
            Task { @MainActor in
                try? await Task.sleep(nanoseconds: UInt64(1_300_000_000.0 / motionSpeed))
                if token == gainToken {
                    withAnimation(.easeIn(duration: 0.3).speed(motionSpeed)) { gain = nil }
                }
            }
        }
    }

    private func gainText(_ points: Int) -> some View {
        Text(verbatim: points.formatted(.number.sign(strategy: .always())))
            .font(.system(size: height * 0.6, weight: .heavy, design: .rounded))
            .fixedSize()
    }

    /// A bar that fills up to the score, with the newest points brighter than the rest so even a 1-point gain stays visible,
    /// and the seat's glyph as the peg at its end. The marks are at 30, at the two skunk lines (61 and 91) and at the finish.
    private var track: some View {
        GeometryReader { geo in
            let inset = height * 0.4
            let usable = max(geo.size.width - inset * 2, 1)
            let midY = geo.size.height / 2
            let barHeight = height * 0.36
            let x: (Int) -> CGFloat = { inset + usable * CGFloat($0) / CGFloat(CribbageTable.winningScore) }

            ZStack(alignment: .topLeading) {
                Capsule()
                    .fill(Color.white.opacity(0.16))
                    .frame(width: usable + barHeight, height: barHeight)
                    .position(x: geo.size.width / 2, y: midY)

                bar(from: 0, to: lane.score, x: x, height: barHeight)
                    .fill(color.opacity(0.45))
                bar(from: lane.previousScore, to: lane.score, x: x, height: barHeight)
                    .fill(color)

                ForEach([30, 61, 91], id: \.self) { mark in
                    Capsule()
                        .fill(Color.white.opacity(0.5))
                        .frame(width: 1.5, height: height * 0.6)
                        .position(x: x(mark), y: midY)
                }

                Image(systemName: "flag.checkered")
                    .font(.system(size: height * 0.5, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.85))
                    .position(x: x(CribbageTable.winningScore), y: midY)

                Image(systemName: glyph)
                    .font(.system(size: height * 0.7, weight: .bold))
                    .foregroundStyle(color)
                    .shadow(color: .black.opacity(0.6), radius: 1.5)
                    .position(x: x(lane.score), y: midY)
            }
            .animation(.spring(response: 0.6, dampingFraction: 0.8).speed(motionSpeed), value: lane.score)
        }
        .frame(height: height)
    }

    /// A stretch of the track between two scores, rounded at its ends.
    private func bar(from start: Int, to end: Int, x: (Int) -> CGFloat, height barHeight: CGFloat) -> CribbageTrackBar {
        CribbageTrackBar(start: x(start), end: x(max(start, end)), height: barHeight)
    }
}

/// Part of a score track, from one place on it to another, along its middle.
private struct CribbageTrackBar: Shape {
    var start: CGFloat
    var end: CGFloat
    let height: CGFloat

    var animatableData: AnimatablePair<CGFloat, CGFloat> {
        get { AnimatablePair(start, end) }
        set { (start, end) = (newValue.first, newValue.second) }
    }

    func path(in rect: CGRect) -> Path {
        guard end > start else { return Path() }
        return Path(roundedRect: CGRect(x: start - height / 2, y: rect.midY - height / 2, width: end - start + height, height: height), cornerRadius: height / 2)
    }
}

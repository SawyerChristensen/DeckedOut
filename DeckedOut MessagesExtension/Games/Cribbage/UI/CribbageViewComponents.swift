//
//  CribbageViewComponents.swift
//  DeckedOut
//
//  Created by Sawyer Christensen on 9/11/26.
//

import SwiftUI

/// The coordinate space every table's anchors and flying cards are measured in (SPEC A16). Never `.global`,
/// which would put every flight off by the extension's safe-area and header insets, and is in the screen's
/// points rather than the table's: on a table scaled down to fit (`MessagesViewController.layoutFittedView`)
/// a flight measured there falls short.
enum CribbageSpace {
    static let name = "cribTable"
}

/// Where a card is drawn: its visual centre, rotation and height, in the `cribTable` space.
struct CribbageCardAnchor: Equatable {
    var center: CGPoint
    var angle: Angle = .zero
    var height: CGFloat
}

enum CribbageAnchorSlot: Hashable {
    case playerCard(Int)                 // keyed by card.id, so sorting never retargets a flight
    case seatSlot(seat: Int, index: Int) // a face-down fan's slot
    case seatHand(Int)                   // the middle of a seat's hand, for callouts
    case deck, starter, pileNext, pileCenter, crib
}

extension View {
    /// Reports this view's centre, shifted by a visual offset its layout frame doesn't include, in the `cribTable` space.
    func reportsCribbageAnchor(offset: CGSize = .zero, angle: Angle = .zero, height: CGFloat, _ report: @escaping (CribbageCardAnchor) -> Void) -> some View {
        background(
            GeometryReader { geo in
                let frame = geo.frame(in: .named(CribbageSpace.name))
                let anchor = CribbageCardAnchor(center: CGPoint(x: frame.midX + offset.width, y: frame.midY + offset.height), angle: angle, height: height)
                Color.clear
                    .onAppear { report(anchor) }
                    .onChange(of: anchor) { _, newAnchor in report(newAnchor) }
            }
        )
    }
}

/// A card travelling between two anchors in the top overlay layer.
struct CribbageFlyingCard: Identifiable {
    let id: Int
    let card: Card
    let backName: String? // nil = the local player's own deck
    var center: CGPoint
    var angle: Angle
    var height: CGFloat
    var flip: Double      // 0 face up, 180 face down
}

/// A floating score or "Go" label.
struct CribbageCallout: Identifiable {
    let id: Int
    let lines: [String]
    let anchor: CGPoint
    var hasRisen: Bool = false
}

/// Newly dealt cards grow into place one after another instead of popping in.
struct CribbageDealEntrance: ViewModifier {
    let index: Int
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private var motionSpeed: Double { reduceMotion ? 0.66 : 1.0 } //animations should run at 2/3 speed when "Reduce Motion" is enabled
    @State private var hasEntered = false

    func body(content: Content) -> some View {
        content
            .scaleEffect(hasEntered ? 1 : 0.6)
            .opacity(hasEntered ? 1 : 0)
            .onAppear {
                withAnimation(.spring(response: 0.45, dampingFraction: 0.75).delay(Double(index) * 0.06).speed(motionSpeed)) {
                    hasEntered = true
                }
            }
    }
}

/// Each team's colour and peg glyph, counted clockwise from the viewer's team. The glyphs keep seats apart without
/// colour, and the colours stay distinct in grayscale against the felt (SPEC A19).
enum CribbageSeatStyle {
    static func color(forRelativeTeam team: Int) -> Color {
        switch team {
        case 0:  return Color(red: 0.9, green: 0.24, blue: 0.2)  // dark-ish red
        case 1:  return Color(red: 0.45, green: 0.72, blue: 1.0) // light blue
        default: return Color(red: 0.98, green: 0.82, blue: 0.32) // gold
        }
    }

    static func glyph(forRelativeTeam team: Int) -> String {
        switch team {
        case 0:  return "circle.fill"
        case 1:  return "square.fill"
        default: return "triangle.fill"
        }
    }
}

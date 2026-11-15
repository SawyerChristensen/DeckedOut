//
//  FeltBackgroundView.swift
//  DeckedOut
//
//  Created by Sawyer Christensen on 5/27/26.
//

import SwiftUI

/// Shared felt background used across all game views, transcripts, menus, and overlays.
///
/// PocketPoker's cloth (`feltTile`, a copy of PocketPokerKit's), tiled: a tile can be laid over a
/// space of any size and its weave stays the same size, so the felt covers the whole sheet, card
/// or bubble it's in, edge to edge. It used to be a photograph framed to `UIScreen.main.bounds`,
/// which fell short wherever the space wasn't the screen's: on an iPhone Duo's outer screen the
/// sheet is wider than that frame, and white showed down its right side. (In step with
/// PocketPoker, 2026-11-15.)
struct FeltBackgroundView: View {
    var body: some View {
        ZStack {
            ScreenCover(fill: .felt)
            // The felt photograph took taps, so a gesture on a screen also fired on its bare felt.
            // The cover only paints; this keeps that.
            Color.clear.contentShape(Rectangle())
        }
        .ignoresSafeArea()
        .accessibilityHidden(true)
    }
}

/// Paints the whole of the screen it's in — the space Messages gives the extension, a transcript
/// bubble — however the view it's placed in sits inside it: past the safe area, past a scale, from
/// the screen's top left. SwiftUI only lets a background reclaim the safe-area insets of the view
/// it's attached to, and an iPad's screen laid out at the design size and scaled down (see
/// `MessagesViewController.layoutFittedView`) is bigger, in its own points, than the card.
///
/// It doesn't take touches: put something that does above it where they matter.
struct ScreenCover: UIViewRepresentable {
    enum Fill: Equatable {
        /// The felt tile.
        case felt
        case color(UIColor)
    }

    let fill: Fill

    func makeUIView(context: Context) -> ScreenCoverView { ScreenCoverView() }

    func updateUIView(_ view: ScreenCoverView, context: Context) {
        view.fill = fill
    }
}

final class ScreenCoverView: UIView {
    var fill: ScreenCover.Fill = .felt {
        didSet { if fill != oldValue { paint() } }
    }

    /// What's painted: the screen's bounds, wherever that puts it relative to this view.
    private let cover = CALayer()

    /// The tile at PocketPoker's weave (0.4 points a pixel), as a colour a layer is filled with on
    /// the render server, so a layer of any size costs one tile. Decoded once. (`Bundle.kit` is the
    /// extension's own bundle here; see `KitBundle.swift`.)
    private static let felt: CGColor? = {
        guard let tile = UIImage(named: "feltTile", in: .kit, with: nil)?.preparingForDisplay()?.cgImage
        else { return nil }
        return UIColor(patternImage: UIImage(cgImage: tile, scale: 1 / 0.4, orientation: .up)).cgColor
    }()

    override init(frame: CGRect) {
        super.init(frame: frame)
        isUserInteractionEnabled = false
        backgroundColor = .clear
        clipsToBounds = false
        layer.addSublayer(cover)
        paint()
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    private func paint() {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        switch fill {
        case .felt: cover.backgroundColor = Self.felt
        case .color(let color): cover.backgroundColor = color.cgColor
        }
        CATransaction.commit()
    }

    /// The view of the controller this is shown by — the hosting controller's — which is the space
    /// the screen fills.
    private var screen: UIView? {
        var view = superview
        while let candidate = view {
            if candidate.next is UIViewController { return candidate }
            view = candidate.superview
        }
        return nil
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        setNeedsLayout()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let frame = screen.map { convert($0.bounds, from: $0) } ?? bounds
        guard cover.frame != frame else { return }
        // Layers of one's own animate every change by default; this one moves with the view.
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        cover.frame = frame
        CATransaction.commit()
    }
}

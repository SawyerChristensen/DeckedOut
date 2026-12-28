//
//  FeltBackgroundView.swift
//  DeckedOut
//
//  Created by Sawyer Christensen on 5/27/26.
//

import SwiftUI

/// The felt under every screen here, as the screen's background: game views, transcripts, the menu.
///
/// It paints nothing. The felt is the page's own colour (`PageFelt`), and this is the bare felt a
/// player can touch: a gesture on a screen fires on the empty table around its cards too.
struct FeltBackgroundView: View {
    var body: some View {
        Color.clear
            .contentShape(Rectangle())
            .ignoresSafeArea()
            .accessibilityHidden(true)
    }
}

/// The felt itself: the colour of the page Messages gives the extension — the sheet, an iPad's card,
/// a transcript bubble — with every screen laid on it clear (`MessagesViewController.presentView`).
///
/// Being the page, it can't come away from it. Messages resizes the page inside its own animation
/// while SwiftUI lays the screen out again in its own time, sometimes in the middle of that
/// animation, so a felt that's a view on the page has to chase it, and each one that did fell behind
/// somewhere, showing the white underneath:
/// - a photograph sized to the phone's screen fell short of an iPhone Duo's, and of any screen drawn
///   scaled down to fit;
/// - a layer laid over the page's bounds got to the new size at once, ahead of the sheet, and left
///   white below it on the way down to compact;
/// - a view that followed every move of the views around it came down late when a new game shrank
///   the page by itself, and left white across the top.
///
/// In step with PocketPoker.
enum PageFelt {
    static func lay(on page: UIView) {
        // On the layer rather than as the view's colour: the render server fills it from the one
        // tile, at any size. The view's own colour goes, so UIKit never paints it back over this.
        page.backgroundColor = nil
        page.layer.backgroundColor = cloth
    }

    /// PocketPoker's cloth (`feltTile`, a copy of PocketPokerKit's) at its weave (0.4 points a pixel), as a colour. Decoded once.
    private static let cloth: CGColor? = {
        guard let tile = UIImage(named: "feltTile", in: .kit, with: nil)?.preparingForDisplay()?.cgImage
        else { return nil }
        return UIColor(patternImage: UIImage(cgImage: tile, scale: 1 / 0.4, orientation: .up)).cgColor
    }()
}

/// The same felt behind a sheet, which is a page of its own. UIKit lays it there too: SwiftUI takes a pattern colour for
/// a clear one, and a phone's sheet came out grey.
struct SheetFelt: UIViewRepresentable {
    func makeUIView(context: Context) -> UIView {
        let view = UIView()
        PageFelt.lay(on: view)
        return view
    }

    func updateUIView(_ view: UIView, context: Context) {}
}

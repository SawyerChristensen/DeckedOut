import SwiftUI
import UIKit

/// `run.sh notice`: the update notice (Views/UpdateNoticeView.swift), its bubble and its screen, for each game it can be about.
@MainActor enum Notices {
    /// The menu's card for a game. The menu isn't compiled here, so it is put together from the same layers (`GameLogoCard`).
    private static func card(_ art: String, _ title: String) -> UIImage? {
        let layers = ["blankCard", art, title].compactMap { UIImage(named: $0) }
        guard layers.count == 3 else { fail("no art called \(art) or \(title)") }
        return UIGraphicsImageRenderer(size: layers[0].size).image { _ in layers.forEach { $0.draw(in: CGRect(origin: .zero, size: layers[0].size)) } }
    }

    static func everything() {
        Stage.clear()
        let games: [(label: String, name: String?, card: UIImage?)] = [
            ("Gin Rummy", String(localized: "Gin Rummy"), card("ginRummyArt", "ginRummyTitleText")),
            ("Crazy 8s", String(localized: "Crazy 8s"), card("crazy8sSpiderArt", "crazy8sTitleText")),
            ("Golf", String(localized: "Golf"), card("golfArt", "golfTitleText")),
            ("A game not known", nil, nil),
        ]
        for (index, game) in games.enumerated() {
            Stage.take(index, "Screen, \(game.label)", UpdateNoticeView(gameName: game.name, gameCard: game.card, isFullScreen: true),
                       width: Options.width, height: Options.height, isTable: true, after: 0.3)
            Stage.take(100 + index, "Bubble, \(game.label)", UpdateNoticeView(gameName: game.name, gameCard: game.card).fixedSize(horizontal: false, vertical: true),
                       width: min(290, (Options.width * 0.72).rounded()), height: nil, isTable: false, after: 0.3)
        }
        guard let sheet = Stage.contactSheet() else { fail("no picture was taken") }
        print("\(Stage.shots.count) pictures; sheet: \(sheet.path)")
    }
}

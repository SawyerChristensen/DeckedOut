//
//  DeckTheme.swift
//  DeckedOut
//
//  Created by Sawyer Christensen on 5/18/26.
//

import SwiftUI
#if canImport(PocketPokerKit)
import PocketPokerKit
#endif

struct DeckTheme: Identifiable {
    let id = UUID()
    var title: String
    /// The emoji that ends the theme's name in the Messages menu's theme picker (`Tarot` + `🔮`), or `nil`
    /// for a name shown on its own. Kept out of the translations, which hold the name alone, so every
    /// language has it and the title's animations (the fox, the crystal ball, the rainbow, the spider's
    /// web) can always find it.
    var emoji: String? = nil
    var logoCard: String
    /// Suffix appended to default card-front asset names to look up this theme's custom fronts
    /// (e.g. `"Enchanted"` turns `aceClubs` into `aceClubsEnchanted`). `nil` uses the default fronts.
    /// Note: a theme can set this to swap in only *some* custom fronts (e.g. American Flag themes just
    /// the jokers) — so this is NOT a reliable signal for whether the whole deck is themed. Use
    /// `isFullDeck` for that.
    var fronts: String? = nil
    /// Whether this theme provides custom artwork for *every* card front (a "Full Deck"), as opposed to
    /// just a themed card back (and possibly a few themed fronts like the jokers). Drives the store's
    /// "Card Back" vs "Full Deck" label.
    var isFullDeck: Bool = false
    /// Whether this deck has painted fronts to shrink its cards to. Every deck does now; one without would
    /// always deal its cards enlarged — drawn (`CardFace`), the rank as big as the corner will hold, in
    /// its own suits — and the switch at the end of a hand's button row is disabled while it's equipped
    /// (`CurrentTheme.canSwitchFronts`).
    var hasPaintedFronts: Bool = true
    /// Whether this deck deals its cards enlarged until the player shrinks them, whatever their text size.
    /// For one whose painted fronts have no rank and suit in the corner, the only part of a card showing
    /// when it's tucked behind the next one in a hand (`CurrentTheme.drawsFronts(at:)`). Its preview in the
    /// theme picker opens on the painted fronts all the same.
    var startsEnlarged: Bool = false
    /// App Store Connect non-consumable IAP product ID. `nil` means this theme is free.
    var productID: String?
    /// Games won (whole games, any kind) required to unlock this theme. `nil` means no win gate.
    var requiredWins: Int? = nil
    /// Never sold on its own: no App Store product, no price in chips, and not part of the master
    /// unlock. It comes with PocketPoker's starter pack, onto the wallet's themes, and is listed only
    /// once the player has it (`available`), in either app. The product ID is there for ownership.
    var isPackExclusive: Bool = false
    /// ISO 3166-1 alpha-2 country code this theme is region-gated to (e.g. `"US"`). `nil` means the
    /// theme is shown everywhere. Flag themes are only visible when the device region OR the App Store
    /// storefront matches, so players generally only see the flag of the country they're tied to.
    var regionCode: String? = nil
    var rulesColor: Color //accent color used in Rules view
    var textColor: Color = .white //color used for text in
    /// How the letters on this back's letter cards blend with the art under them (`LetterCardImage`).
    /// Prism's add their light to the back's, so the beam brightens a letter where it crosses it.
    var textBlendMode: BlendMode = .normal
    /// Color of the subtle glow behind the card letters, used to help them stand out from the card
    /// back. `nil` falls back to `textColor` so the glow matches the letters by default.
    var outlineColor: Color? = nil
}

extension DeckTheme {
    /// Master list of available themes. Anything that needs to know about all themes
    /// (the menu wheel, the selection's color lookup, etc.) reads from here.
    static let all: [DeckTheme] = [
        DeckTheme(title: "Classic Blue",
                  logoCard: "cardBackBlue",
                  productID: nil, //included
                  //requiredWins: 2,
                  rulesColor: Color(red: 0, green: 84/255, blue: 166/255)),

        DeckTheme(title: "Classic Purple",
                  logoCard: "cardBackPurple",
                  productID: nil, //included
                  //requiredWins: 1,
                  rulesColor: Color(red: 100/255, green: 0, blue: 200/255)),

        DeckTheme(title: "Classic Red",
                  logoCard: "cardBackRed",
                  productID: nil, //included
                  rulesColor: Color.salmonRed),
        
        // MARK: Gradient Series
        DeckTheme(title: "Sunset", emoji: "🌅",
                  logoCard: "cardBackSunset",
                  //productID: "Sawyer.DeckedOut.Theme.SunsetGradient",
                  requiredWins: 1,
                  rulesColor: Color(red: 255/255, green: 155/255, blue: 150/255)),
        
        DeckTheme(title: "Ocean", emoji: "🌊",
                  logoCard: "cardBackOcean",
                  //productID: "Sawyer.DeckedOut.Theme.OceanGradient",
                  requiredWins: 2,
                  rulesColor: Color(red: 35/255, green: 170/255, blue: 235/255)),
        
        // MARK: Starter Pack
        DeckTheme(title: "Beginner's Luck", emoji: "🍀", /// with PocketPoker's starter pack only
                  logoCard: "cardBackBeginnersLuck",
                  fronts: "BeginnersLuck", // only the jokers are themed; every other front falls back to default
                  productID: "Sawyer.DeckedOut.Theme.BeginnersLuck",
                  isPackExclusive: true,
                  rulesColor: Color(red: 100/255, green: 166/255, blue: 73/255), //clover green
                  outlineColor: Color(red: 20/255, green: 70/255, blue: 35/255)), //deep green

        // MARK: Custom Series
        DeckTheme(title: "Koi", emoji: "🎏", /// $1
                  logoCard: "cardBackKoi",
                  fronts: "Koi", // only the jokers are themed; every other front falls back to default
                  productID: "Sawyer.DeckedOut.Theme.Koi",
                  rulesColor: Color(red: 100/255, green: 200/255, blue: 200/255), //blue
                  textColor: Color(red: 251/255, green: 250/255, blue: 204/255)), //orangeish red

        DeckTheme(title: "Spiderweb", emoji: "🕸️", /// $1
                  logoCard: "cardBackWeb",
                  fronts: "Web", // only the jokers & ace of spades are themed; every other front falls back to default
                  productID: "Sawyer.DeckedOut.Theme.Web",
                  rulesColor: Color(red: 0.10, green: 0.10, blue: 0.10)),
        
        // Held back for now: uncomment to list it again. Its art, foil, names, StoreKit
        // product and in-app purchase all stay in place.
        //DeckTheme(title: "Hilma", emoji: "☀️", /// $1
        //          logoCard: "cardBackHilma",
        //          productID: "Sawyer.DeckedOut.Theme.Hilma",
        //          rulesColor: Color(red: 222/255, green: 168/255, blue: 70/255), //the sun's gold leaf
        //          outlineColor: Color(red: 28/255, green: 38/255, blue: 92/255)), //navy, so the white letters stand off the pyramid's pale steps

        DeckTheme(title: "Prism", emoji: "🌈", /// $1
                  logoCard: "cardBackPrism",
                  fronts: "Prism", // only the jokers are themed; every other front falls back to default
                  productID: "Sawyer.DeckedOut.Theme.Prism",
                  rulesColor: Color(red: 134/255, green: 211/255, blue: 245/255), //the beam's light blue as it enters the prism
                  textColor: Color(red: 159/255, green: 213/255, blue: 244/255), //#9FD5F4, the prism's glow
                  textBlendMode: .plusLighter), //lit up where the beam crosses the letter

        // Held back for now: uncomment to list it again. Its art, foil, names, StoreKit
        // product and in-app purchase all stay in place.
        //DeckTheme(title: "The Test", emoji: "🌀", /// $1
        //          logoCard: "cardBackTheTest",
        //          productID: "Sawyer.DeckedOut.Theme.TheTest",
        //          rulesColor: Color(red: 255/255, green: 70/255, blue: 150/255), //the collage's hot pink
        //          outlineColor: Color(red: 0, green: 0, blue: 0)), //black, so the white letters stand off the collage

        // MARK: Country Series
        DeckTheme(title: "American Flag", emoji: "🇺🇸", /// $1
                  logoCard: "cardBackAmerica",
                  fronts: "America", // only the jokers & ace of spades is themed; every other front falls back to default
                  productID: "Sawyer.DeckedOut.Theme.AmericanFlag",
                  regionCode: "US",
                  rulesColor: Color(red: 179/255, green: 25/255, blue: 66/255), //red
                  outlineColor: Color(red: 179/255, green: 25/255, blue: 66/255)), //red
        
        DeckTheme(title: "Australian Flag", emoji: "🇦🇺", /// $1
                  logoCard: "cardBackAustralia",
                  productID: "Sawyer.DeckedOut.Theme.AustralianFlag",
                  regionCode: "AU",
                  rulesColor: Color(red: 1/255, green: 33/255, blue: 105/255), //union jack blue
                  textColor: Color(red: 1/255, green: 33/255, blue: 105/255), //union jack blue
                  outlineColor: Color(red: 255/255, green: 255/255, blue: 255/255)), //white

        DeckTheme(title: "Austrian Flag", emoji: "🇦🇹", /// $1
                  logoCard: "cardBackAustria",
                  productID: "Sawyer.DeckedOut.Theme.AustrianFlag",
                  regionCode: "AT",
                  rulesColor: Color(red: 200/255, green: 16/255, blue: 46/255), //red
                  textColor: Color(red: 255/255, green: 255/255, blue: 255/255), //white
                  outlineColor: Color(red: 200/255, green: 16/255, blue: 46/255)), //red

        DeckTheme(title: "Belgian Flag", emoji: "🇧🇪", /// $1
                  logoCard: "cardBackBelgium",
                  productID: "Sawyer.DeckedOut.Theme.BelgianFlag",
                  regionCode: "BE",
                  rulesColor: Color(red: 239/255, green: 51/255, blue: 64/255), //red
                  textColor: Color(red: 0, green: 0, blue: 0)), //black, on the yellow middle like France's and Italy's

        DeckTheme(title: "Brazilian Flag", emoji: "🇧🇷", /// $1
                  logoCard: "cardBackBrazil",
                  productID: "Sawyer.DeckedOut.Theme.BrazilianFlag",
                  regionCode: "BR",
                  rulesColor: Color(red: 0, green: 148/255, blue: 64/255), //green
                  textColor: Color(red: 1, green: 1, blue: 1)),
        
        DeckTheme(title: "British Flag", emoji: "🇬🇧", /// $1
                  logoCard: "cardBackUK",
                  productID: "Sawyer.DeckedOut.Theme.BritishFlag",
                  regionCode: "GB",
                  rulesColor: Color(red: 1/255, green: 33/255, blue: 105/255), //blue
                  textColor: Color(red: 200/255, green: 16/255, blue: 46/255), //red
                  outlineColor: Color(red: 255/255, green: 255/255, blue: 255/255)), //white
        
        DeckTheme(title: "Canadian Flag", emoji: "🇨🇦", /// $1
                  logoCard: "cardBackCanada",
                  productID: "Sawyer.DeckedOut.Theme.CanadianFlag",
                  regionCode: "CA",
                  rulesColor: Color(red: 235/255, green: 45/255, blue: 55/255)),

        DeckTheme(title: "Danish Flag", emoji: "🇩🇰", /// $1
                  logoCard: "cardBackDenmark",
                  productID: "Sawyer.DeckedOut.Theme.DanishFlag",
                  regionCode: "DK",
                  rulesColor: Color(red: 200/255, green: 16/255, blue: 46/255), //red
                  textColor: Color(red: 255/255, green: 255/255, blue: 255/255), //white
                  outlineColor: Color(red: 200/255, green: 16/255, blue: 46/255)), //red

        DeckTheme(title: "Dutch Flag", emoji: "🇳🇱", /// $1
                  logoCard: "cardBackNetherlands",
                  productID: "Sawyer.DeckedOut.Theme.DutchFlag",
                  regionCode: "NL",
                  rulesColor: Color(red: 173/255, green: 29/255, blue: 37/255), //Dutch red
                  textColor: Color(red: 0/255, green: 0/255, blue: 0/255)), //black
                  //glowColor: Color(red: 174/255, green: 28/255, blue: 40/255)), //Color(red: 33/255, green: 70/255, blue: 139/255)), //blue

        DeckTheme(title: "Finnish Flag", emoji: "🇫🇮", /// $1
                  logoCard: "cardBackFinland",
                  productID: "Sawyer.DeckedOut.Theme.FinnishFlag",
                  regionCode: "FI",
                  rulesColor: Color(red: 0/255, green: 47/255, blue: 108/255), //blue
                  textColor: Color(red: 0/255, green: 47/255, blue: 108/255), //blue
                  outlineColor: Color(red: 255/255, green: 255/255, blue: 255/255)), //white

        DeckTheme(title: "French Flag", emoji: "🇫🇷", /// $1
                  logoCard: "cardBackFrance",
                  productID: "Sawyer.DeckedOut.Theme.FrenchFlag",
                  regionCode: "FR",
                  rulesColor: Color(red: 0/255, green: 38/255, blue: 84/255),
                  textColor: Color(red: 0/255, green: 0/255, blue: 0/255)),
        
        DeckTheme(title: "German Flag", emoji: "🇩🇪", /// $1
                  logoCard: "cardBackGermany",
                  productID: "Sawyer.DeckedOut.Theme.GermanFlag",
                  regionCode: "DE",
                  rulesColor: Color(red: 0, green: 0, blue: 0),
                  textColor: Color(red: 255/255, green: 206/255, blue: 13/255)), //yellow
        
        DeckTheme(title: "Indian Flag", emoji: "🇮🇳", /// $1
                  logoCard: "cardBackIndia",
                  productID: "Sawyer.DeckedOut.Theme.IndianFlag",
                  regionCode: "IN",
                  rulesColor: Color(red: 255/255, green: 103/255, blue: 31/255), //orange
                  textColor: Color(red: 255/255, green: 255/255, blue: 255/255), //white
                  outlineColor: Color(red: 6/255, green: 3/255, blue: 141/255)), //navy

        DeckTheme(title: "Indonesian Flag", emoji: "🇮🇩", /// $1
                  logoCard: "cardBackIndonesia",
                  productID: "Sawyer.DeckedOut.Theme.IndonesianFlag",
                  regionCode: "ID",
                  rulesColor: Color(red: 255/255, green: 0/255, blue: 0/255), //red
                  textColor: Color(red: 255/255, green: 255/255, blue: 255/255), //white
                  outlineColor: Color(red: 255/255, green: 0/255, blue: 0/255)), //red

        DeckTheme(title: "Irish Flag", emoji: "🇮🇪", /// $1
                  logoCard: "cardBackIreland",
                  productID: "Sawyer.DeckedOut.Theme.IrishFlag",
                  regionCode: "IE",
                  rulesColor: Color(red: 22/255, green: 155/255, blue: 98/255), //green
                  textColor: Color(red: 0, green: 0, blue: 0)), //black

        DeckTheme(title: "Italian Flag", emoji: "🇮🇹", /// $1
                  logoCard: "cardBackItaly",
                  productID: "Sawyer.DeckedOut.Theme.ItalianFlag",
                  regionCode: "IT",
                  rulesColor: Color(red: 0/255, green: 146/255, blue: 70/255),
                  textColor: Color(red: 0, green: 0, blue: 0)),
        
        DeckTheme(title: "Japanese Flag", emoji: "🇯🇵", /// $1
                  logoCard: "cardBackJapan",
                  productID: "Sawyer.DeckedOut.Theme.JapaneseFlag",
                  regionCode: "JP",
                  rulesColor: Color(red: 188/255, green: 0/255, blue: 45/255), //red
                  textColor: Color(red: 255/255, green: 255/255, blue: 255/255)),
                  //glowColor: Color(red: 255/255, green: 255/255, blue: 255/255)), //red
        
        DeckTheme(title: "Korean Flag", emoji: "🇰🇷", /// $1
                  logoCard: "cardBackKorea",
                  productID: "Sawyer.DeckedOut.Theme.KoreanFlag",
                  regionCode: "KR",
                  rulesColor: Color(red: 1, green: 1, blue: 1)),
        
        DeckTheme(title: "Mexican Flag", emoji: "🇲🇽", /// $1
                  logoCard: "cardBackMexico",
                  productID: "Sawyer.DeckedOut.Theme.MexicanFlag",
                  regionCode: "MX",
                  rulesColor: Color(red: 4/255, green: 105/255, blue: 72/255), //green
                  textColor: Color(red: 144/255, green: 71/255, blue: 32/255)), //white
                  //glowColor: Color(red: 213/255, green: 168/255, blue: 105/255)), //brown

        DeckTheme(title: "Norwegian Flag", emoji: "🇳🇴", /// $1
                  logoCard: "cardBackNorway",
                  productID: "Sawyer.DeckedOut.Theme.NorwegianFlag",
                  regionCode: "NO",
                  rulesColor: Color(red: 186/255, green: 12/255, blue: 47/255), //red
                  textColor: Color(red: 0/255, green: 32/255, blue: 91/255), //blue
                  outlineColor: Color(red: 255/255, green: 255/255, blue: 255/255)), //white
        
        DeckTheme(title: "Polish Flag", emoji: "🇵🇱", /// $1
                  logoCard: "cardBackPoland",
                  productID: "Sawyer.DeckedOut.Theme.PolishFlag",
                  regionCode: "PL",
                  rulesColor: Color(red: 220/255, green: 20/255, blue: 60/255), //red
                  textColor: Color(red: 255/255, green: 255/255, blue: 255/255), //black
                  outlineColor: Color(red: 220/255, green: 20/255, blue: 60/255)), //red
        
        DeckTheme(title: "Portuguese Flag", emoji: "🇵🇹", /// $1
                  logoCard: "cardBackPortugal",
                  productID: "Sawyer.DeckedOut.Theme.PortugueseFlag",
                  regionCode: "PT",
                  rulesColor: Color(red: 0/255, green: 0/255, blue: 255/255), //red
                  textColor: Color(red: 255/255, green: 255/255, blue: 0/255)), //yellow
                  //outlineColor: Color(red: 218/255, green: 41/255, blue: 28/255)), //red

        DeckTheme(title: "Russian Flag", emoji: "🇷🇺", /// $1
                  logoCard: "cardBackRussia",
                  productID: "Sawyer.DeckedOut.Theme.RussianFlag",
                  regionCode: "RU",
                  rulesColor: Color(red: 0/255, green: 56/255, blue: 164/255)),
        
        DeckTheme(title: "Spanish Flag", emoji: "🇪🇸", /// $1
                  logoCard: "cardBackSpain",
                  productID: "Sawyer.DeckedOut.Theme.SpanishFlag",
                  regionCode: "ES",
                  rulesColor: Color(red: 173/255, green: 21/255, blue: 25/255), //red
                  textColor: Color(red: 255/255, green: 196/255, blue: 0/255), //white
                  outlineColor: Color(red: 173/255, green: 21/255, blue: 25/255)), //red

        DeckTheme(title: "Swedish Flag", emoji: "🇸🇪", /// $1
                  logoCard: "cardBackSweden",
                  productID: "Sawyer.DeckedOut.Theme.SwedishFlag",
                  regionCode: "SE",
                  rulesColor: Color(red: 0/255, green: 82/255, blue: 147/255), //blue
                  textColor: Color(red: 254/255, green: 203/255, blue: 0/255), //yellow
                  outlineColor: Color(red: 0/255, green: 82/255, blue: 147/255)), //blue
        
        DeckTheme(title: "Swiss Flag", emoji: "🇨🇭", /// $1
                  logoCard: "cardBackSwitzerland",
                  productID: "Sawyer.DeckedOut.Theme.SwissFlag",
                  regionCode: "CH",
                  rulesColor: Color(red: 255/255, green: 0/255, blue: 0/255), //red
                  textColor: Color(red: 255/255, green: 255/255, blue: 255/255), //white
                  outlineColor: Color(red: 255/255, green: 0/255, blue: 0/255)), //red
        
        DeckTheme(title: "Taiwanese Flag", emoji: "🇹🇼", /// $1
                  logoCard: "cardBackTaiwan",
                  productID: "Sawyer.DeckedOut.Theme.TaiwaneseFlag",
                  regionCode: "TW",
                  rulesColor: Color(red: 254/255, green: 0/255, blue: 0/255), //red
                  textColor: Color(red: 255/255, green: 255/255, blue: 255/255), //white
                  outlineColor: Color(red: 254/255, green: 0/255, blue: 0/255)), //red

        DeckTheme(title: "Thai Flag", emoji: "🇹🇭", /// $1
                  logoCard: "cardBackThailand",
                  productID: "Sawyer.DeckedOut.Theme.ThaiFlag",
                  regionCode: "TH",
                  rulesColor: Color(red: 45/255, green: 42/255, blue: 74/255), //blue
                  textColor: Color(red: 255/255, green: 255/255, blue: 255/255), //white
                  outlineColor: Color(red: 45/255, green: 42/255, blue: 74/255)), //blue

        DeckTheme(title: "Turkish Flag", emoji: "🇹🇷", /// $1
                  logoCard: "cardBackTurkey",
                  productID: "Sawyer.DeckedOut.Theme.TurkishFlag",
                  regionCode: "TR",
                  rulesColor: Color(red: 227/255, green: 10/255, blue: 23/255), //red
                  textColor: Color(red: 255/255, green: 255/255, blue: 255/255), //white
                  outlineColor: Color(red: 227/255, green: 10/255, blue: 23/255)), //red

        DeckTheme(title: "Ukrainian Flag", emoji: "🇺🇦", /// $1
                  logoCard: "cardBackUkraine",
                  productID: "Sawyer.DeckedOut.Theme.UkrainianFlag",
                  regionCode: "UA",
                  rulesColor: Color(red: 0/255, green: 87/255, blue: 183/255), //blue
                  textColor: Color(red: 255/255, green: 215/255, blue: 0/255), //yellow
                  outlineColor: Color(red: 0/255, green: 87/255, blue: 183/255)), //blue

        DeckTheme(title: "Vietnamese Flag", emoji: "🇻🇳", /// $1
                  logoCard: "cardBackVietnam",
                  productID: "Sawyer.DeckedOut.Theme.VietnameseFlag",
                  regionCode: "VN",
                  rulesColor: Color(red: 218/255, green: 37/255, blue: 29/255), //red
                  textColor: Color(red: 255/255, green: 255/255, blue: 0/255), //yellow
                  outlineColor: Color(red: 218/255, green: 37/255, blue: 29/255)), //red

        // MARK: Full Deck Series
        DeckTheme(title: "Tarot", emoji: "🔮", /// $2.99, the same as Enchanted
                  logoCard: "cardBackTarot",
                  // The Rider-Waite-Smith minor arcana (`aceClubsTarot`, …): wands are clubs, pentacles
                  // diamonds, cups hearts and swords spades, with the pages as jacks. Their numerals are
                  // at the top center and their titles along the bottom, both covered in a fanned hand, so
                  // it starts enlarged, dealing the tarot suits (`CardFace.Style.tarot`).
                  fronts: "Tarot",
                  isFullDeck: true,
                  startsEnlarged: true,
                  productID: "Sawyer.DeckedOut.Theme.Tarot",
                  rulesColor: Color(red: 255/255, green: 230/255, blue: 117/255), //the angel's gold cups
                  textColor: Color(red: 0, green: 0, blue: 0), //black, like the art's ink
                  outlineColor: Color(red: 255/255, green: 255/255, blue: 255/255)), //white, so the letters stand off the robe's black folds

        DeckTheme(title: "Enchanted", emoji: "🦊", /// $2.99
                  logoCard: "cardBackEnchanted",
                  fronts: "Enchanted",
                  isFullDeck: true,
                  productID: "Sawyer.DeckedOut.Theme.RedFoxEnchanted",
                  rulesColor: Color(red: 121/255, green: 202/255, blue: 242/255), //light blue
                  textColor: Color(red: 255/255, green: 255/255, blue: 255/255)), //white
    ]

    
    // MARK: - Region Availability Check
    
    /// Maps the ISO 3166-1 *alpha-3* codes reported by the App Store storefront to the *alpha-2* codes
    /// used by `regionCode` (and by `Locale.region`). Only needs to cover the countries that have flag
    /// themes — when adding a new flag theme, add its alpha-3 → alpha-2 entry here too.
    private static let storefrontAlpha3ToAlpha2: [String: String] = [
        "USA": "US", "AUS": "AU", "AUT": "AT", "BEL": "BE", "BRA": "BR", "GBR": "GB", "CAN": "CA",
        "DNK": "DK", "NLD": "NL", "FIN": "FI", "FRA": "FR", "DEU": "DE", "IND": "IN", "IDN": "ID",
        "IRL": "IE", "ITA": "IT", "JPN": "JP", "KOR": "KR", "MEX": "MX", "NOR": "NO",
        "POL": "PL", "PRT": "PT", "RUS": "RU", "ESP": "ES", "SWE": "SE", "CHE": "CH", "TWN": "TW",
        "THA": "TH", "TUR": "TR", "UKR": "UA", "VNM": "VN",
    ]

    /// Themes available to show in the menu. Region-gated themes (the country flags) are included when
    /// their `regionCode` matches EITHER the device's current region OR the App Store storefront's
    /// country — so players see the flag of the country they're tied to — OR when the player already
    /// owns that flag, so a flag purchased abroad never disappears when they travel out of that region.
    /// A player whose region and storefront differ sees both countries' flags: they may well be
    /// multinational and want both (the user's call, 2026-10-13), so don't narrow this to one signal.
    /// A pack-exclusive theme (`isPackExclusive`) is included once the player owns it. Other themes are
    /// always included.
    ///
    /// Main-actor isolated because it reads `StoreManager` state; it's only ever read from the menu UI,
    /// which already runs on the main actor.
    ///
    /// Worked out once for each change to what it depends on and kept: the menu reads it many times in
    /// every update of its body, and working it out — a string split for each out-of-region flag — was
    /// a third of the main thread's time in the theme picker (Instruments, 2026-11-29).
    @MainActor
    static var available: [DeckTheme] {
        let deviceRegion = Locale.current.region?.identifier
        let revision = StoreManager.shared.themeAvailabilityRevision
        if let cached = availableCache, cached.revision == revision, cached.deviceRegion == deviceRegion {
            return cached.themes
        }
        let themes = computeAvailable(deviceRegion: deviceRegion)
        availableCache = (revision, deviceRegion, themes)
        return themes
    }

    @MainActor private static var availableCache: (revision: Int, deviceRegion: String?, themes: [DeckTheme])?

    @MainActor
    private static func computeAvailable(deviceRegion: String?) -> [DeckTheme] {
        let store = StoreManager.shared
        let storeRegion = store.storefrontCountryCode.flatMap { storefrontAlpha3ToAlpha2[$0] }
        return all.filter { theme in
            // A pack's own back is listed once the player has it, and never before.
            if theme.isPackExclusive { return store.directlyOwns(theme.productID) }
            guard let region = theme.regionCode else { return true }
            if region == deviceRegion || region == storeRegion { return true }
            // Only a flag purchased directly follows the player out of its region. Master unlock
            // does NOT reveal out-of-region flags — those reappear when the player's region matches.
            return store.directlyOwns(theme.productID)
        }
    }

    /// Find a theme by its `logoCard` asset name. Returns nil if there is no match.
    static func theme(forLogoCard name: String) -> DeckTheme? {
        return all.first(where: { $0.logoCard == name })
    }

    /// The themes nobody can buy on their own (`isPackExclusive`), by product ID.
    static let packExclusiveProductIDs = Set(all.filter(\.isPackExclusive).compactMap(\.productID))
}

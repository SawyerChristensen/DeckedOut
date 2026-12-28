//
//  IdiotText.swift
//  DeckedOut
//
//  Created by Sawyer Christensen on 9/25/26.
//

import SwiftUI

/// The player-facing side of the rule variants. Everything follows the variant in the payload, not the reader's region,
/// so a Swedish-created Vändtia game reads "Vändtia" on every device (as `Crazy8sVariant.displayName` does).
extension IdiotVariant {
    var displayName: String {
        switch self {
        case .idiot:   return String(localized: "Idiot", comment: "Idiot VoiceOver/Voice Control name of the game (stays untranslated)")
        case .vandtia: return String(localized: "Vändtia", comment: "Game title for the Swedish Vändtia variant of Idiot (a proper name, kept as is)")
        }
    }

    /// The invite hand's word pages, one glyph per card (see `DeckInviteChant`'s header for the rules). Idiot shares
    /// `DeckInviteChant`. Vändtia, like the proper-name Crazy 8s variants, keeps an English lead except for Swedish
    /// readers, and is spelled without its umlaut because the deck fonts are ASCII-only.
    var titleWords: [String] {
        switch self {
        case .idiot:
            return DeckInviteChant.words(for: .idiot)
        case .vandtia:
            let language = Locale.Language(identifier: Locale.preferredLanguages.first ?? "en").languageCode?.identifier
            if language == "sv" { return ["SPELA", " MED ", " VAND", " TIA "] } // 5, 5, 5, 5: "Spela med Vändtia", split 4,3
            return ["LETS", "PLAY", "VAND", "TIA!"]                              // 4, 4, 4, 4: seven cards are wider than the bubble
        }
    }

    /// Message captions. Idiot keeps its own sentences; Vändtia drops its name into the "%@" sentences the Crazy 8s
    /// variants already translate.
    var inviteCaption: String {
        switch self {
        case .idiot:   return String(localized: "Let's Play Idiot!", comment: "Idiot invite caption/summary")
        case .vandtia: return String(localized: "Let's Play \(displayName)!", comment: "Idiot invite caption/summary for a regional variant, %@ is the variant name (Vändtia)")
        }
    }

    var turnCaption: String {
        switch self {
        case .idiot:   return String(localized: "Your turn in Idiot!", comment: "Idiot template message caption")
        case .vandtia: return String(localized: "Your turn in \(displayName)!", comment: "Idiot template message caption for a regional variant, %@ is the variant name (Vändtia)")
        }
    }

    var joinCaption: String {
        switch self {
        case .idiot:   return String(localized: "Joined Idiot!", comment: "Idiot join caption/summary")
        case .vandtia: return String(localized: "Joined \(displayName)!", comment: "Idiot join caption/summary for a regional variant, %@ is the variant name (Vändtia)")
        }
    }

    /// The game-over caption. The seat whose play ends the game always went out itself, so the message that ends
    /// a game is always sent by a winner; the "You won" form is there for the template of any other.
    func gameOverCaption(senderWon: Bool) -> String {
        switch self {
        case .idiot:
            return senderWon
                ? String(localized: "I won in Idiot!", comment: "Idiot template win caption/summary")
                : String(localized: "You won in Idiot!", comment: "Idiot template win caption/summary")
        case .vandtia:
            return senderWon
                ? String(localized: "I won in \(displayName)!", comment: "Idiot template win caption/summary for a regional variant, %@ is the variant name (Vändtia)")
                : String(localized: "You won in \(displayName)!", comment: "Idiot template win caption/summary for a regional variant, the other player won. %@ is the variant name (Vändtia)")
        }
    }

    /// The win screen's message on the device of the seat left holding cards. Only Idiot names that seat after the game.
    var lastPlaceMessage: String {
        switch self {
        case .idiot:   return String(localized: "You're the Idiot!", comment: "Idiot win screen message when the local player finished last and is the Idiot")
        case .vandtia: return String(localized: "You finished last!", comment: "Vändtia (Swedish Idiot) win screen message when the local player is the last one left holding cards")
        }
    }
}

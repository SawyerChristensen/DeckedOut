//
//  DeckInviteChant.swift
//  DeckedOut
//
//  The word "pages" the invite transcript hand flips between, one glyph per card
//  (see `GolfTranscriptInviteHand`, `GinTranscriptInviteHand`, `CribbageTranscriptInviteHand`,
//  and the `.crazy8s` case of `Crazy8sVariant.titleWords`). Shared by every game's invite hand so the
//  "let's play …" chant is localized in one place.
//
//  Two hard constraints shape every entry below.
//
//  1. ONE GLYPH PER CARD, AND THE FAN IS AS WIDE AS THE LONGEST PAGE.
//     `getChar` pads a short page's tail with spaces and `LetterCardImage` draws a
//     space as a blank card face, so a three-character page next to a six-character
//     one reads as a mostly-empty hand that never fills in. Every page of a given
//     game's chant is therefore kept within one character of every other page.
//     `lead` is two pages of "let's play"; the game name that follows is picked to
//     land within one of the lead. Most leads are 5 glyphs (see constraint 2 for
//     why), so the 4-letter names GOLF / GIN! are written " GOLF" / " GIN!" — the
//     leading space centres the word in the 5-wide fan ([_][G][O][L][F]) instead of
//     letting it sit left-aligned with the blank trailing ([G][O][L][F][_]).
//     The three 4,4 leads (en, da, tr) take the bare "GOLF" / "GIN!" for a flush
//     4-card fan.
//
//  2. THE DECK FONTS ARE ASCII-ONLY.
//     Letter cards render in the active card back's display font, and the default
//     back (`cardBackRed`) uses Holtzschue, whose cmap is A–Z / a–z / 0–9 only — no
//     accents, and no punctuation beyond the "!" drawn for our copy of the font.
//     Kingthings Widow (Web) is likewise unaccented ASCII. So the
//     Latin-script chants are written WITHOUT diacritics: "SPIEL MIT" not "SPIEL"
//     with an umlaut, "TOCA JUGAR" not "¡A JUGAR!". A page that needs a diacritic
//     silently falls back to the system serif on those decks and breaks the
//     typeface mid-word. "!" is safe on every deck; "?" and "'" are not.
//
//  Each card renders a single `Character` from `Array(word)`, so a page also has to
//  be a script with no separate combining marks. Devanagari (hi) and Vietnamese
//  (vi) both need marks that constraint 2 rules out, Thai (th) would put a leading
//  vowel on a card of its own, and Arabic's (ar) letters join up, so those locales are
//  left out of `forms` and fall back to the English chant. Hebrew (he) has its own,
//  dealt from the right (`direction(of:)`).
//

import SwiftUI

enum DeckInviteChantGame {
    case golf, gin, crazy8s, cribbage, spades, hearts, euchre, idiot, scopa, whot, yaniv
}

enum DeckInviteChant {

    /// One glyph per card; the fan is as wide as the longest page and shorter pages
    /// trail off into blank cards (`GolfTranscriptInviteHand.charCount`).
    static func words(for game: DeckInviteChantGame) -> [String] {
        let form = forms[localeKey] ?? english

        switch game {
        case .golf:    return form.lead + form.golf
        case .gin:     return form.lead + form.gin
        case .crazy8s: return form.lead + form.crazy8s
        case .cribbage: return form.lead + form.cribbage
        case .spades:  return form.lead + form.spades
        case .hearts:  return form.lead + form.hearts
        case .euchre:  return form.lead + form.euchre
        case .idiot:   return form.lead + form.idiot
        case .scopa:   return form.lead + form.scopa
        case .whot:    return form.lead + form.whot
        case .yaniv:   return form.lead + form.yaniv
        }
    }

    /// The way a hand of these letters is dealt: from the right for Hebrew's, from the left for any
    /// other. By the letters and not the screen, which runs right to left in Arabic too, where the chant
    /// is in English.
    static func direction(of words: [String]) -> LayoutDirection {
        let isHebrew = words.contains { $0.unicodeScalars.contains { (0x05D0...0x05EA).contains($0.value) } }
        return isHebrew ? .rightToLeft : .leftToRight
    }

    /// The key into `forms`: the bare language subtag, except for Chinese, which is
    /// keyed by script because the two write the chant differently.
    ///
    /// Resolved through `Locale.Language` rather than `hasPrefix` on the raw tag —
    /// prefix matching quietly mis-keys neighbouring codes (a `fil-PH` device has a
    /// tag starting "fi", and would otherwise have been served the Finnish chant).
    private static var localeKey: String {
        let preferred = Locale.preferredLanguages.first ?? "en"
        let language = Locale.Language(identifier: preferred)
        guard let code = language.languageCode?.identifier else { return "en" }
        guard code == "zh" else { return code }

        // "zh-TW" and a bare "zh" carry no script subtag; maximalIdentifier fills in
        // the one CLDR infers for the region ("zh-TW" → "zh-Hant-TW").
        let script = Locale.Language(identifier: language.maximalIdentifier).script?.identifier
        return "zh-\(script ?? "Hans")"
    }

    /// "Your turn", for the viewer's own hand to spell on its backs (`CribbageTranscriptPlayerHand`): pages like the
    /// chant's and under the same two constraints, but every one is for exactly four cards.
    static var yourTurn: [String] { turnPages[localeKey] ?? ["YOUR", "TURN"] }

    private static let turnPages: [String: [String]] = [
        "de": [" DU ", "BIST", "DRAN"],
        "nl": [" AAN", " ZET"],          // "Aan zet" — to move
        "da": [" DIN", " TUR"],
        "nb": [" DIN", " TUR"],
        "nn": [" DIN", " TUR"],
        "sv": [" DIN", " TUR"],
        "fi": [" VUO", "ROSI"],          // "Vuorosi" split at a syllable
        "es": [" TE ", "TOCA"],
        "pt": [" SUA", " VEZ"],
        "fr": [" TON", "TOUR"],
        "it": ["A TE"],                  // "(Tocca) a te"
        "pl": ["TWOJ", "RUCH"],          // "Twój ruch" — your move
        "tr": [" SEN", "OYNA"],          // "Sen oyna" — you play; "sıra sende" won't split
        "ms": ["GILI", " RAN", "ANDA"],  // "Giliran" split at a syllable
        "id": ["GILI", " RAN", "KAMU"],
        "ru": [" ВАШ", " ХОД"],
        "ja": [" あなた", " の番 "],
        "ko": [" 당신의", " 차례 "],
        "zh-Hant": ["輪到你了"],
        "zh-Hans": ["轮到你了"],
        "he": ["תורך"],
    ]

    private struct ChantForm {
        let lead: [String]              // the "let's play" pages, ahead of the game name
        var golf    = [" GOLF"]         // 5-wide leads centre the 4-letter name; 4,4 leads override with ["GOLF"]
        var gin     = [" GIN!"]
        var crazy8s = ["CRAZY", "EIGHT"] // two equal spellings of "Crazy 8s"; localized names override
        var cribbage = [" CRIB", " BAGE"] // 8 letters won't fit one page, so "CRIBBAGE" splits 4,4; declared last so the calls below still compile
        var spades  = ["SPADES"]        // one 6-wide page is within one of a 5-wide lead; 4,4 leads and the non-Latin locales below override it
        var hearts  = ["HEARTS"]        // one 6-wide page is within one of a 5-wide lead; 4,4 leads and the non-Latin locales below override it
        var euchre  = ["EUCHRE"]        // one 6-wide page is within one of a 5-wide lead; 4,4 leads and ja/ko/zh below override it
        var idiot   = ["IDIOT"]         // 5 wide fits the 5-wide leads; 4,4 leads and the non-Latin locales below override it
        var scopa   = ["SCOPA"]         // 5 wide fits the 5-wide leads; 4,4 leads and the non-Latin locales below override it (SC8 sizes each)
        var whot    = [" WHOT"]         // 4-letter name centred in a 5-wide fan; 4,4 leads below take the bare 4-wide form, non-Latin locales sized below (ru/ja/ko/zh)
        var yaniv   = ["YANIV"]         // 5 wide, matches the common Latin lead width; non-Latin locales sized below (ru/ja/ko/zh)
    }

    private static let english = ChantForm(lead: ["LETS", "PLAY"], golf: ["GOLF"], gin: ["GIN!"], cribbage: ["CRIB", "BAGE"], spades: [" SPA", "DES!"], hearts: [" HEA", "RTS!"], euchre: [" EUC", "HRE!"], idiot: [" IDI", "OT!!"], scopa: [" SCO", "PA!!"], whot: ["WHOT"], yaniv: [" YAN", "IV!!"])

    // Latin-script leads are two pages of 4–5 unaccented characters. Several read as
    // the local idiom for "join in / play along" rather than a literal "let's play",
    // since those are the phrasings that land in that window without a diacritic —
    // and they carry no "!", which would be punctuation mid-phrase.
    //
    // A lead word shorter than the fan is padded with spaces on BOTH sides so it sits
    // centred rather than left-aligned — `getChar` only ever pads the tail, so " MED "
    // is the difference between [_][M][E][D][_] and [M][E][D][_][_]. Danish and Nynorsk are
    // the 4-wide leads here, hence " MED" (one side only) — it centres in their own fans.
    private static let forms: [String: ChantForm] = [
        "en": english,
        "de": ChantForm(lead: ["SPIEL", " MIT "], spades: [" PIK "], hearts: [" HERZ"]), // "Spiel mit" — join in (avoids FÜRS); Pik centred
        "nl": ChantForm(lead: ["SPEEL", " MEE "], spades: ["SCHOP", " PEN "], hearts: ["HARTEN"]), // "Speel mee" — join in; "Schoppen" split 5,3
        "da": ChantForm(lead: ["SPIL",  " MED"], golf: ["GOLF"], gin: ["GIN!"],
                        crazy8s: ["OLSEN"], cribbage: ["CRIB", "BAGE"],
                        spades: ["SPAR"], hearts: ["HJER", " TER"],        // Danish plays Crazy 8s as "Olsen"; 4-wide lead; "Hjerter" split 4,4
                        euchre: [" EUC", "HRE!"], idiot: [" IDI", "OT!!"], scopa: [" SCO", "PA!!"], whot: ["WHOT"], yaniv: [" YAN", "IV!!"]), // 4-wide lead: "EUCHRE!" split 4,4; "IDIOT!!" the same
        "nb": ChantForm(lead: ["SPILL", " MED "], spades: [" SPAR"], hearts: ["HJER", " TER"]), // "Spill med" — join in
        "nn": ChantForm(lead: ["SPEL",  " MED"], golf: ["GOLF"], gin: ["GIN!"], cribbage: ["CRIB", "BAGE"],
                        spades: ["SPAR"], hearts: ["HJAR", " TER"],        // Nynorsk "Spel med"; 4-wide lead like Danish; "Hjarter" split 4,4
                        euchre: [" EUC", "HRE!"], idiot: [" IDI", "OT!!"], scopa: [" SCO", "PA!!"], whot: ["WHOT"], yaniv: [" YAN", "IV!!"]),
        "sv": ChantForm(lead: ["SPELA", " MED "], crazy8s: ["VAND", "ATTA"], spades: ["SPADER"], hearts: ["HJAR", " TER"]), // "Vändåtta" ("vänd" + "åtta"), unaccented, split 4,4
        "fi": ChantForm(lead: ["PELAA", " NYT "], spades: [" PATA"], hearts: ["HERTTA"]), // "Pelaa nyt" — play now
        "es": ChantForm(lead: ["TOCA",  "JUGAR"], crazy8s: ["OCHOS", "LOCOS"], spades: ["PICAS"], hearts: ["CORA", "ZONES"]), // "Ochos Locos"; "Corazones" split 4,5
        "pt": ChantForm(lead: ["VAMOS", "JOGAR"], spades: [" ESPA", " DAS "], hearts: ["COPAS"]), // "Vamos jogar"; "Oito Maluco" (4,6) won't split even, keep CRAZY/EIGHT; "Espadas" split 4,3, each centred in the 5-wide fan
        "fr": ChantForm(lead: ["ALLEZ", "JOUEZ"], spades: ["PIQUE"], hearts: ["COEURS"]), // "Allez, jouez"; "8 américain" needs an accent, keep CRAZY/EIGHT
        "it": ChantForm(lead: ["FORZA", "GIOCA"], crazy8s: ["OTTO"], spades: ["PICCHE"], hearts: ["CUORI"]), // "Otto Americano" → "OTTO" (4)
        "pl": ChantForm(lead: ["GRAMY", "RAZEM"], spades: [" PIK "], hearts: ["KIERKI"]), // "Gramy razem" — we play together
        "tr": ChantForm(lead: ["HADI",  "OYNA"], golf: ["GOLF"], gin: ["GIN!"], cribbage: ["CRIB", "BAGE"],
                        spades: [" SPA", "DES!"], hearts: ["KUPA"],          // "Hadi oyna"; "Çılgın 8'li" won't split, keep CRAZY/EIGHT; 4,4 lead
                        euchre: [" EUC", "HRE!"], idiot: [" IDI", "OT!!"], scopa: [" SCO", "PA!!"], whot: ["WHOT"], yaniv: [" YAN", "IV!!"]),
        "ms": ChantForm(lead: ["MARI",  "MAIN"], golf: ["GOLF"], gin: ["GIN!"], cribbage: ["CRIB", "BAGE"],
                        spades: [" SPA", "DES!"], hearts: [" HEA", "RTS!"],
                        euchre: [" EUC", "HRE!"], idiot: [" IDI", "OT!!"], scopa: [" SCO", "PA!!"], whot: ["WHOT"], yaniv: [" YAN", "IV!!"]), // "Mari main" — come and play; the games keep their English names; 4,4 lead
        "id": ChantForm(lead: ["MARI",  "MAIN"], golf: ["GOLF"], gin: ["GIN!"], cribbage: ["CRIB", "BAGE"],
                        spades: [" SPA", "DES!"], hearts: [" HEA", "RTS!"],
                        euchre: [" EUC", "HRE!"], idiot: [" IDI", "OT!!"], scopa: [" SCO", "PA!!"], whot: ["WHOT"], yaniv: [" YAN", "IV!!"]), // Indonesian too; "AYO" would leave a 3-card page

        // Non-Latin scripts. No unaccented-ASCII constraint to satisfy, but they do
        // fall back to the system serif on the decks whose display font is Latin-only
        // — the same tradeoff these locales already shipped with.
        "ru": ChantForm(lead: ["ДАВАЙ", "ИГРАЙ"],
                        golf: ["ГОЛЬФ"], gin: ["ДЖИН"], crazy8s: ["ВОСЬ", "МЁРКИ"], // "Восьмёрки" split 4,5
                        cribbage: [" КРИБ", " БИДЖ"],                              // "Криббидж" split 4,4, centred in the 5-wide fan
                        spades: [" ПИКИ"], hearts: ["ЧЕРВЫ"], euchre: [" ЮКЕР"], idiot: ["ИДИОТ"], scopa: ["СКОПА"], whot: [" ВОТ "], yaniv: [" ЯНИВ"]),  // "Скопа" transliterated, 5 wide; "Вот" (phonetic, W→V as in "Ватт") centred in the 5-wide fan; "Янив" transliterated, 4 wide, centred with a leading space
        "ja": ChantForm(lead: ["みんなで", "あそぼう"],
                        golf: ["ゴルフ"], gin: ["ジンラミー"], crazy8s: ["クレイジー", " エイト"], // " エイト" centres in the 5-wide fan
                        cribbage: ["クリベッジ"], spades: ["スペード"], hearts: ["ハート"], euchre: ["ユーカー"], idiot: ["イディ", "オット"], scopa: ["スコーパ"], whot: ["ウォット"], yaniv: ["ヤニヴ"]),  // "イディオット" split 3,3; "スコーパ" transliterated, 4 wide; "ウォット" transliterated, 4 wide; "ヤニヴ" transliterated, 3 wide (within 1 of the 4-wide lead)
        "ko": ChantForm(lead: ["같이", "즐겨요"],
                        golf: ["골프"], gin: ["진러미"], crazy8s: ["크레", "이지8"],  // "크레이지 8" split to hold the fan at 3
                        cribbage: ["크리", "비지"],                                  // "크리비지" split 2,2
                        spades: ["스페", "이드"], hearts: ["하트"], euchre: ["유커"], idiot: ["이디엇"], scopa: ["스코파"], whot: ["워트"], yaniv: ["야니브"]),  // "스페이드" split 2,2; "이디엇"/"스코파" fit the 2,3 lead; "워트" transliterated, 2 wide; "야니브" transliterated, 3 wide
        "zh-Hant": ChantForm(lead: ["讓我們", "一起玩"],
                             golf: ["高爾夫"], gin: ["金拉米"], crazy8s: ["瘋狂8"], cribbage: ["克里比奇"], spades: [" 黑桃"], hearts: [" 紅心"], euchre: ["尤克牌"], idiot: [" 傻瓜"], scopa: ["斯科帕"], whot: [" 沃特"], yaniv: ["亞尼夫"]),  // "斯科帕" transliterated, 3 wide; "沃特" transliterated, centred in the 3-wide fan; "亞尼夫" transliterated, 3 wide
        "zh-Hans": ChantForm(lead: ["让我们", "一起玩"],
                             golf: ["高尔夫"], gin: ["金拉米"], crazy8s: ["疯狂8"], cribbage: ["克里比奇"], spades: [" 黑桃"], hearts: [" 红桃"], euchre: ["尤克牌"], idiot: [" 傻瓜"], scopa: ["斯科帕"], whot: [" 沃特"], yaniv: ["亚尼夫"]),  // "亚尼夫" transliterated, 3 wide
        // "Bo'u nesachek" — come on, let's play. Spelled first letter first, as a word is typed; the hand
        // puts that one on the right (`direction(of:)`). Gin goes by "rummy" and Cribbage without its
        // geresh, which would each stand on a card alone.
        "he": ChantForm(lead: ["בואו", "נשחק"],
                        golf: ["גולף"], gin: ["רמי!"], crazy8s: ["שמונה", "משוגע"], cribbage: ["קריבג"], spades: ["ספיי", "דס!"], hearts: ["לבבות"], euchre: ["יוקר"], idiot: ["אידי", "וט!!"], scopa: ["סקופה"], whot: ["ווט!"], yaniv: ["יניב"]),
    ]
}

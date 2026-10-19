"""Builds ar12b_entries.json (AR12b: Golf/Gin Rummy/Crazy 8s gameplay UI and VoiceOver
keys) for add_language.py.

32 keys found by rebuilding into build/agent-dd and classifying every *.stringsdata
named GolfGameView/GolfPlayerHandView/GinGameView/Crazy8sGameView/SuitSelectionOverlay
against --list-missing's output. Deliberately excludes the shared RulesView chrome and
rules-page body text (AR13/AR12c's scope) and the flag/theme-name/emoji stragglers noted
in AR12's own task text.
"""
import json

E = {
    # "Deck" is this game family's own name for the face-down draw stack (distinct key
    # text from Idiot/Scopa's "Draw pile"/"Stock", but the same real-world object). Reused
    # verbatim, matching AR9's own precedent of reusing "كومة السحب" for Scopa's "Stock"
    # rather than coining a third term (French does the same thing, reusing "Pioche" for
    # all three keys across these games).
    "Deck": "كومة السحب",
    "the deck": "كومة السحب",
    "Draw from the deck": "السحب من كومة السحب",
    "Draw from deck": "السحب من كومة السحب",
    "Draw from the discard pile": "السحب من كومة الرمي",
    "Draw from discard pile": "السحب من كومة الرمي",
    "the discard pile": "كومة الرمي",
    "Empty discard pile.": "كومة الرمي فارغة.",
    # VoiceOver hint sentences describing a button's effect use the established masculine
    # 3rd-person-verb shape from every prior game's hints (e.g. Whot's "يسحب من السوق."),
    # not 2nd-person imperative.
    "Draws a card.": "يسحب بطاقة.",
    "Draws a card into your hand.": "يسحب بطاقة إلى يدك.",
    # Gin Rummy knock vocabulary. Coins a fresh root (ط-ر-ق, "to knock/tap") — no prior
    # catalog precedent, matching AR12a's own note that AR12b would reuse this root for
    # the in-game knock button/VoiceOver text. "Call knock" reuses the "نداء" (call) shape
    # AR11 established for Yaniv's "نداء Yaniv" rather than coining a second "call" word;
    # "Declare knock" uses a distinct "إعلان" (announce/declare) root so the two Voice
    # Control synonyms for the same action aren't identical strings. The two VoiceOver
    # hint sentences keep the English source's own grammar: "Declare a knock, then
    # discard..." is imperative (matching de's own imperative "Sage ein Klopfen an..."),
    # "Knock is activated..." is declarative-then-imperative (matching de's "Klopfen ist
    # aktiviert. Lege eine Karte ab...").
    "Knock": "الطرق",
    "Call knock": "نداء الطرق",
    "Declare knock": "إعلان الطرق",
    "Declare a knock, then discard to end the round.": "أعلن طرقًا، ثم اطرح بطاقة لإنهاء الجولة.",
    "Knock is activated. Discard a card to knock.": "تم تفعيل الطرق. اطرح بطاقة للطرق.",
    # Crazy 8s suit-selection/variant text. "Suit" reuses "نوع" ("type/kind"), the word
    # already established for the same concept in Hearts' already-merged rules sentence
    # ("اتبع نوع البطاقة..."). "Choose a Suit" is imperative, matching de's own imperative
    # "Wähle eine Farbe". "Out!" (the Crazy 8s win exclamation) is a short first-person
    # "I'm out" exclamation, matching the family of short wins like ru "Всё!"/de "Aus!"
    # rather than a literal "Finished".
    "Active suit: %@.": "النوع النشط: %@.",
    "Choose a Suit": "اختر نوعًا",
    "Top card: %@ of %@.": "البطاقة العلوية: %@ من %@.",
    "Selected:\n%@ %@": "محدد:\n%@ %@",
    "Out!": "خرجت!",
    # Golf grid accessibility labels. "عمود"/"صف" (column/row) have no prior catalog
    # precedent (first game needing a 2D-grid accessibility template); bare forms stay
    # indefinite, "the X column Y row" forms take the definite article on both nouns to
    # distinguish them from the bare forms, since Arabic has no separate "the" word to
    # insert the way de/fr do (den/die vs plain, la vs plain). Ordinal words ("first"/
    # "second"/"third") are bare masculine ordinal adjectives agreeing with the masculine
    # عمود/صف nouns, kept in front of the noun (not the grammatically default
    # noun-then-adjective order) to match the fixed template word order every other
    # language's own ordinal-word keys already use (e.g. de "%1$@ Spalte %2$@ Reihe").
    "Column %lld row %lld": "عمود %lld صف %lld",
    "Row %lld column %lld": "صف %lld عمود %lld",
    "Face-down card, row %lld column %lld": "بطاقة مقلوبة، صف %lld عمود %lld",
    "%@ column %@ row": "%@ عمود %@ صف",
    "%@ row %@ column": "%@ صف %@ عمود",
    "the %@ column %@ row": "%@ العمود %@ الصف",
    "the %@ row %@ column": "%@ الصف %@ العمود",
    "%@ of %@, row %lld column %lld": "%@ من %@، صف %lld عمود %lld",
    "first": "أول",
    "second": "ثاني",
    "third": "ثالث",
    # Golf's own win-screen message, shared key text with Cribbage's but this one is
    # tagged "Win screen message for Golf" specifically and was still missing ar. "You"
    # reuses the already-merged "أنت"; "Best" has no prior precedent, coined "الأفضل".
    "You: %lld\nBest: %lld": "أنت: %lld\nالأفضل: %lld",
}

json.dump(E, open(__file__.replace("_build.py", "_entries.json"), "w", encoding="utf-8"), ensure_ascii=False, indent=2)
print(len(E), "keys")

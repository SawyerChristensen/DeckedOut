"""Builds ar10_entries.json (AR10: Whot batch) for add_language.py.

31 keys found by rebuilding into build/agent-dd and classifying every *.stringsdata named
Whot*.swift against `--list-missing`'s output (20 keys, all confirmed Whot-specific by their
own catalog comments, not shared with any other game), plus the 5 manual MVC captions and
the 6 RulesView.swift Whot-specific keys (title + "Can't Play?" page title + the 4 page
descriptions) found by hand against `--list-missing`'s full output, same ad hoc-but-documented
method AR4-AR9 used. "The Deal"/"Special Cards"/"How to Win" page titles are shared with other
games' rules pages and already merged (Special Cards from Idiot's own AR8 batch); only "Can't
Play?" is new here, matching AR8/AR9's "shared titles stay for AR13" precedent (not applicable
this time, since the only shared titles already have `ar`).
"""
import json

E = {
    # Manual MVC captions (Modern Standard Arabic, no native-speaker review, same standing
    # caveat as every prior batch). "Whot" stays an untranslated Latin loanword in every
    # language already in the catalog per its own comment ("the game name is not translated"),
    # matching AR9's "Scopa" precedent rather than AR4a/AR7/AR8's transliteration approach
    # (Cribbage/Euchre/Idiot).
    "Let's Play Whot!": "لنلعب Whot!",
    "Your turn in Whot!": "دورك في Whot!",
    "I won in Whot!": "فزت في Whot!",
    "You won in Whot!": "لقد فزت في Whot!",
    "Joined Whot!": "انضم إلى Whot!",
    # Voice Control labels, same "لعبة"/"لعبة ورق"/"دعوة" shape as every other game's labels,
    # with the bare game name kept Latin per the above. "Whot!" is the win-screen headline,
    # also untranslated per its own comment.
    "Whot": "Whot",
    "Whot game": "لعبة Whot",
    "Whot card game": "لعبة ورق Whot",
    "Whot Invite": "دعوة Whot",
    "Whot Game Invite": "دعوة لعبة Whot",
    "Whot!": "Whot!",
    # Gameplay UI/VoiceOver. The 5 shape-suit names are plain geometry nouns translated for
    # meaning (دائرة/مثلث/صليب/مربع/نجمة), matching every other language's approach (de Kreuz,
    # fr Croix, es Cruz, it Croce all render "Cross" as their literal word for the shape too,
    # despite it doubling as the word for a religious cross — followed that same precedent
    # rather than special-casing it). "%@ %lld" (card name, e.g. "Circle 4") needs no
    # reordering, same as every other language's plain-juxtaposition choice (W8a). "Market"
    # (Whot's own name for the stock/draw pile) is translated literally (السوق) since, per
    # W8b's own note, Whot is the only game that calls it a market — nothing to collide with.
    # "Draw"/"Draw a card" reuse the draw-verb root (سحب) already established by Idiot's
    # "Draw pile" -> "كومة السحب" (AR8); the Voice Control label "Draw" uses the masdar
    # (verbal-noun) form per AR3b's established VC-label convention, while the mode-bar button
    # imperatives ("Draw %lld"/"Draw a card") use the imperative, matching Scopa's "Take the
    # %lld" -> "خذ الـ%lld" (AR9) shape. "Name a shape"/"Names this shape as the next card to
    # match." reuse the imperative/third-person-verb hint pattern from Euchre's "Makes this
    # suit trump." (AR7).
    "%@ %lld": "%@ %lld",
    "Cards left: %lld": "البطاقات المتبقية: %lld",
    "Circle": "دائرة",
    "Cross": "صليب",
    "Draw": "سحب",
    "Draw %lld": "اسحب %lld",
    "Draw a card": "اسحب بطاقة",
    "Draws from the market.": "يسحب من السوق.",
    "Empty": "فارغة",
    "Name a shape": "سمِّ شكلاً",
    "Names this shape as the next card to match.": "يجعل هذا الشكل مطلوبًا في البطاقة التالية.",
    "Square": "مربع",
    "Star": "نجمة",
    "Triangle": "مثلث",
    # Rules page. Title shape matches every other game's "قواعد <name>" (AR4a/AR7/AR8/AR9),
    # with the name kept Latin per the above. "Can't Play?" is a new rhetorical-question title
    # (لا يمكنك اللعب؟), distinct from the VoiceOver hint sentence elsewhere, same distinction
    # Whot's own W8c batch drew in English. Page bodies reuse established vocabulary: "دائرة/
    # مثلث/صليب/مربع/نجمة" for the shapes, "السوق" for market, "سحب" for draw; "pick-two"/
    # "pick-three" are kept as literal English game jargon, matching W8c's own precedent for
    # the same two terms (parallel to how Euchre kept "euchred" untranslated).
    "Whot Rules": "قواعد Whot",
    "Can't Play?": "لا يمكنك اللعب؟",
    "Everyone gets 6 cards from a 54-card Whot deck: five shapes — circles, triangles, crosses, squares and stars — plus five wild Whot cards. Match the shape or the number of the last card played, or play a Whot card on anything.":
        "يحصل كل لاعب على 6 بطاقات من مجموعة Whot المكوّنة من 54 بطاقة: خمسة أشكال — دوائر ومثلثات وصلبان ومربعات ونجوم — بالإضافة إلى خمس بطاقات Whot البرية. طابق شكل أو رقم آخر بطاقة لُعبت، أو العب بطاقة Whot على أي بطاقة.",
    "1 holds your turn for another go. 2 makes the next player pick up two cards (or play another 2). 5 does the same with three cards. 8 skips the next player — a Star 8 skips two. 14 makes everyone else pick up a card. A Whot card lets you name the next shape.":
        "تتيح لك بطاقة 1 اللعب مرة أخرى في دورك. تجعل بطاقة 2 اللاعب التالي يسحب بطاقتين (أو يلعب بطاقة 2 أخرى). تفعل بطاقة 5 الشيء نفسه بثلاث بطاقات. تُخطي بطاقة 8 اللاعب التالي — وتُخطي بطاقة 8 على شكل نجمة لاعبين اثنين. تجعل بطاقة 14 كل اللاعبين الآخرين يسحبون بطاقة واحدة. تتيح لك بطاقة Whot تسمية الشكل التالي.",
    "If you have no legal card, draw one from the market. If you owe a pick-two or pick-three, draw that many instead — unless you can play another matching card to pass it on.":
        "إذا لم يكن لديك بطاقة قانونية، اسحب واحدة من السوق. وإذا كان عليك سحب pick-two أو pick-three، فاسحب ذلك العدد بدلاً منها — إلا إذا كان بإمكانك لعب بطاقة مطابقة أخرى لتمريرها.",
    "The first player to play their last card wins.": "يفوز أول لاعب يلعب بطاقته الأخيرة.",
}

json.dump(E, open(__file__.replace("_build.py", "_entries.json"), "w", encoding="utf-8"), ensure_ascii=False, indent=2)
print(len(E), "keys")

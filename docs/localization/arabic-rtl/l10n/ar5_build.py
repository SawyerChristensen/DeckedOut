"""Builds ar5_entries.json (AR5: Spades batch) for add_language.py.

35 keys found by rebuilding into build/agent-dd and classifying every *.stringsdata named
Spades*.swift against `--list-missing`'s output (24 keys), plus the 5 manual MVC captions
and the 6 RulesView.swift Spades keys no extractor catches (checked by hand against
`--list-missing`'s full output), same ad hoc-but-documented method AR3/AR4 used. Two keys
that matched "Spades" textually but belong to Hearts (its rules page mentions "the Queen of
Spades") were excluded -- those are Hearts' AR6 batch, not this one.
"""
import json

E = {
    # Manual MVC captions (Modern Standard Arabic, no native-speaker review, same standing
    # caveat as every prior batch). "Spades" reuses the already-merged suit-word game name
    # (AR3b's "البستوني"), matching the Cribbage caption shape exactly
    # ("Let's Play Cribbage!" -> "لنلعب كريبيج!").
    "Let's Play Spades!": "لنلعب البستوني!",
    "Your turn in Spades!": "دورك في البستوني!",
    "I won in Spades!": "فزت في البستوني!",
    "You won in Spades!": "لقد فزت في البستوني!",
    "Joined Spades!": "انضم إلى البستوني!",
    # Voice Control labels, same shape as Cribbage's ("Cribbage game" -> "لعبة كريبيج").
    "Spades game": "لعبة البستوني",
    "Spades card game": "لعبة ورق البستوني",
    "Spades Invite": "دعوة البستوني",
    "Spades Game Invite": "دعوة لعبة البستوني",
    # Bidding vocabulary. First game needing "trick"/"bid" in Arabic -- coined "أخذة"
    # (literally "a take", the standard term in Arabic trick-taking games like Tarneeb/Trix)
    # for trick, and "مزايدة" (bidding/a bid) for bid, matching the project's practice of
    # reusing real card-game vocabulary per language (S8a's own precedent: bid = each
    # language's bridge/whist term, trick = each language's "a take" word, e.g. de
    # Stich/fr Pli/ru Взятка). "Nil" -> "صفر" (zero), matching de Null/fr Nul rather than
    # transliterating like ja/ko did.
    "Bid": "المزايدة",
    "Bid %lld": "مزايدة %lld",
    "Nil": "صفر",
    "Confirm bid": "تأكيد المزايدة",
    "Confirms your bid.": "يؤكد مزايدتك.",
    "Current trick": "الأخذة الحالية",
    "No cards played": "لا توجد بطاقات ملعوبة",
    "%lld/%lld": "%1$lld/%2$lld",
    "%@ + Nil": "%@ + صفر",
    # Hand-results lines. "Made"/"Set" mirror de Gebot erfüllt/Verfehlt and fr Annonce
    # réussie/Chute with a matching نجاح/فشل ("success"/"failure") verb pair; "bags"
    # (sandbags/overtricks) has no Arabic card-game precedent to crib from (first game
    # needing it), rendered as "زوائد" (surpluses/excess), the same "overtricks" framing
    # every other language's S8b batch used instead of a literal "bag". Arabic comma "،"
    # used inside these joined phrases, matching the catalog's existing convention (seen in
    # the already-merged "Can't play, the count would go over 31").
    "Made %lld, %@": "نجاح مزايدة %1$lld، %2$@",
    "Set, %@": "فشل المزايدة، %@",
    "+%lld bags": "+%lld زوائد",
    "Bags: %lld": "الزوائد: %lld",
    "Bags reset, %@": "تصفير الزوائد، %@",
    "Nil made, %@": "نجاح الصفر، %@",
    "Nil broken, %@": "فشل الصفر، %@",
    "Bid %lld · Took %lld": "مزايدة %1$lld · أخذات %2$lld",
    # Shared score-line keys (also used by Euchre/Hearts win screens and Euchre transcripts).
    # "%lld to %lld" reuses AR4b's "مقابل" ("for"/"versus", already established for
    # Cribbage's pegging callouts) for the plain "N to M" score shape; "Your Team"/
    # "Opponents" reuse AR3c's already-merged "فريقك"/"الخصوم".
    "%lld to %lld": "%1$lld مقابل %2$lld",
    "Team %lld %lld · Team %lld %lld": "فريق %1$lld %2$lld · فريق %3$lld %4$lld",
    "Your Team %lld · Opponents %lld": "فريقك %1$lld · الخصوم %2$lld",
    # Rules page. Title shape matches every other game's "<name> Rules"
    # (كريبيج/بستوني...); "Bidding" page title reuses "المزايدة" from the Bid button above.
    "Spades Rules": "قواعد البستوني",
    "Bidding": "المزايدة",
    "Each of the 4 players is dealt 13 cards. You and the player across from you are partners.":
        "يحصل كل من اللاعبين الأربعة على 13 بطاقة. أنت واللاعب الجالس أمامك شريكان.",
    "Each player bids how many tricks they'll take, or bids Nil to try for zero. Your team's bid is the sum of you and your partner's numbered bids.":
        "يزايد كل لاعب بعدد الأخذات التي سيحققها، أو يعلن الصفر في محاولة لعدم أخذ أي أخذة. مزايدة فريقك هي مجموع مزايدتك ومزايدة شريكك.",
    "Follow the suit that was led if you can. Highest card of that suit wins the trick, unless a spade was played, then the highest spade wins. Spades can't be led until one has been played.":
        "اتبع نوع البطاقة التي بدأت بها الأخذة إن استطعت. تفوز أعلى بطاقة من ذلك النوع بالأخذة، إلا إذا لُعبت بطاقة بستوني فتفوز أعلى بطاقة بستوني. لا يمكن البدء ببطاقة بستوني قبل أن تُلعب واحدة.",
    "Make your bid for 10 points per trick bid, plus 1 for every extra trick. Miss your bid and lose 10 points per trick bid. Making Nil is worth 100 points; breaking it costs 100. First team to 500 wins!":
        "حقّق مزايدتك لتحصل على 10 نقاط عن كل أخذة أعلنتها، بالإضافة إلى نقطة واحدة عن كل أخذة زائدة. إذا لم تحقق مزايدتك تخسر 10 نقاط عن كل أخذة أعلنتها. يمنحك تحقيق الصفر 100 نقطة، ويكلفك فشله 100 نقطة. أول فريق يصل إلى 500 نقطة يفوز!",
}

json.dump(E, open(__file__.replace("_build.py", "_entries.json"), "w", encoding="utf-8"), ensure_ascii=False, indent=2)
print(len(E), "keys")

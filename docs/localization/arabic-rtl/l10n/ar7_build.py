"""Builds ar7_entries.json (AR7: Euchre batch) for add_language.py.

42 keys found by rebuilding into build/agent-dd and classifying every *.stringsdata named
Euchre*.swift against `--list-missing`'s output (31 keys), plus the 5 manual MVC captions and
the 6 RulesView.swift Euchre keys (title + "Choosing Trump" page title + 4 page descriptions)
found by hand against `--list-missing`'s full output, same ad hoc-but-documented method
AR4/AR5/AR6 used.
"""
import json

E = {
    # Manual MVC captions (Modern Standard Arabic, no native-speaker review, same standing
    # caveat as every prior batch). Unlike Spades/Hearts (which reused their suit word as the
    # game name), Euchre has no suit of its own, so it's transliterated as a loanword "يوكر"
    # (Yukir), matching AR4a's "Cribbage" -> "كريبيج" transliteration precedent rather than
    # Spades/Hearts' suit-word reuse.
    "Let's Play Euchre!": "لنلعب يوكر!",
    "Your turn in Euchre!": "دورك في يوكر!",
    "I won in Euchre!": "فزت في يوكر!",
    "You won in Euchre!": "لقد فزت في يوكر!",
    "Joined Euchre!": "انضم إلى يوكر!",
    # Voice Control labels, same shape as Spades/Hearts' ("Hearts game" -> "لعبة الكبة").
    "Euchre": "يوكر",
    "Euchre game": "لعبة يوكر",
    "Euchre card game": "لعبة ورق يوكر",
    "Euchre Invite": "دعوة يوكر",
    "Euchre Game Invite": "دعوة لعبة يوكر",
    # Trump/bidding vocabulary, first game needing a standalone Arabic word for "trump": reused
    # "الحكم" (literally "the ruling/arbiter"), the real term used for trump suit in popular
    # Arabic trick-taking games (Baloot, Trix) rather than a literal "طرمب" transliteration.
    # "euchre.pass" reuses Cribbage's already-merged "Go" -> "مرور" (AR4b), the project's
    # established decline/skip word, kept apart from Hearts' "تمرير" (hand cards over, a
    # different meaning) per this key's own comment.
    "euchre.pass": "مرور",
    "Order up": "الأخذ",
    "Order up %@": "الأخذ: %@",
    "Order it up": "يأخذها الموزّع",
    "Name %@": "تسمية %@ كحكم",
    "Makes this suit trump.": "تجعل هذا النوع هو الحكم.",
    "Trump %@": "الحكم: %@",
    "Trump %@, alone": "الحكم: %@، منفردًا",
    "Go alone": "اللعب منفردًا",
    "Alone": "منفرد",
    "Applies to your next call.": "ينطبق على قرارك التالي.",
    # Up-card / dealer discard. "Up-card" = "البطاقة المكشوفة" (the revealed card), matching
    # German/Spanish's descriptive phrasing over a bare loanword. "Discard"/"discarding" reuse
    # Idiot's already-merged "Discard pile" -> "كومة الرمي" and "Discarded %@ of %@" -> "طرح..."
    # verb root (طرح), the project's established discard vocabulary.
    "Up-card": "البطاقة المكشوفة",
    "Turned down": "مقلوبة",
    "Choose a card to discard": "اختر بطاقة لطرحها",
    "Discard": "طرح",
    "Discards the selected card.": "يطرح البطاقة المحددة.",
    "Confirm discard": "تأكيد الطرح",
    "Dealer is discarding…": "الموزّع يطرح…",
    # Hand-results headlines. No Arabic card-game idiom for any of these (same gap every other
    # language's E8b batch hit), so translated for meaning: "Euchred!" as a plain failure
    # exclamation (matching es "¡Fracasó!"/ru "Провал!"), "March!"/"Alone march!" literally
    # name "all five tricks" using AR5's already-merged "أخذة" (trick) plural, "Made it" as a
    # plain success word (matching de "Geschafft"/tr "Başardı"), "Everyone passed" using
    # euchre.pass's "مرور" root as a Form II verb (مرّر), the common Arabic card-table verb for
    # passing a turn.
    "Euchred!": "فشل!",
    "March!": "كل الأخذات الخمس!",
    "Alone march!": "منفردًا: كل الأخذات الخمس!",
    "Made it": "نجح",
    "Everyone passed": "مرّر الجميع",
    "Tricks: %lld": "الأخذات: %lld",
    "%lld of %lld": "%1$lld من %2$lld",
    "No": "لا",
    # Rules page. Title shape matches every other game's "<name> Rules" (قواعد يوكر, with the
    # transliterated name); "Choosing Trump" is a definite verbal-noun phrase (اختيار الحكم),
    # matching Spades' "Bidding" -> "المزايدة" / Hearts' "Passing" -> "التمرير" page-title shape.
    # Page bodies reuse already-merged vocabulary: "Ace" -> "الآس" (AR3b), "Jack" -> "الولد"
    # (AR3b/AR4a), "trick" -> "أخذة"/"أخذات" (AR5). "Bower" has no Arabic card-game equivalent
    # (first game needing it) so it's transliterated "باور" like every other language's rules
    # text (fr/de/es/ru/ja/zh all keep "bower" as a loanword too). "'euchred'" inside the
    # win-condition page stays the literal quoted English word, matching fr/es/ru/hi's precedent
    # (not de's translate-plus-loanword hybrid).
    "Euchre Rules": "قواعد يوكر",
    "Choosing Trump": "اختيار الحكم",
    "Four players in two teams play with a 24-card deck (9 through Ace). Each player gets 5 cards and one card is turned face up.":
        "يلعب أربعة لاعبين في فريقين بمجموعة أوراق مكوّنة من 24 ورقة (من 9 إلى الآس). يحصل كل لاعب على 5 بطاقات، وتُكشف بطاقة واحدة لتظهر وجهها للأعلى.",
    "Each player may order up the turned card's suit as trump or pass. If all pass, they may name a different suit. You can go alone without your partner for extra points.":
        "يمكن لكل لاعب أن يطلب جعل نوع البطاقة المكشوفة هو الحكم، أو أن يمرّ. وإذا مرّ الجميع، يمكنهم تسمية نوع آخر حكمًا. يمكنك اللعب منفردًا دون شريكك لتحصل على نقاط إضافية.",
    "Follow suit if you can. Trump beats everything, and the Jack of trump (the right bower) and the other Jack of the same color (the left bower) are the two highest trump.":
        "اتبع نوع البطاقة التي بدأت بها الأخذة إن استطعت. يفوز الحكم على كل شيء، وولد الحكم (الباور الأيمن) والولد الآخر من نفس اللون (الباور الأيسر) هما أعلى بطاقتين في الحكم.",
    "The team that picks trump needs 3 of the 5 tricks: 1 point, or 2 for all 5. If they fall short they're 'euchred' and the other team gets 2. First to 10 points wins!":
        "الفريق الذي يختار الحكم يحتاج إلى 3 من الأخذات الخمس: نقطة واحدة، أو نقطتان لأخذ الخمس جميعًا. وإذا قصّر، يُعتبر 'euchred' ويحصل الفريق الآخر على نقطتين. أول فريق يصل إلى 10 نقاط يفوز!",
}

json.dump(E, open(__file__.replace("_build.py", "_entries.json"), "w", encoding="utf-8"), ensure_ascii=False, indent=2)
print(len(E), "keys")

"""Builds ar8_entries.json (AR8: Idiot batch) for add_language.py.

34 keys found by rebuilding into build/agent-dd and classifying every *.stringsdata named
Idiot*.swift against `--list-missing`'s output (22 keys), plus the 5 manual MVC captions and
the 7 RulesView.swift Idiot keys (title + "Special Cards"/"How to Lose" page titles + 4 page
descriptions) found by hand against `--list-missing`'s full output, same ad hoc-but-documented
method AR4-AR7 used. "The Deal"/"How to Win" page titles are shared with other games and were
already left for AR13 by every prior batch (AR4a merged "The Play" as cross-game, but not
these two) — not re-opened here, staying consistent with that precedent.
"""
import json

E = {
    # Manual MVC captions (Modern Standard Arabic, no native-speaker review, same standing
    # caveat as every prior batch). "Idiot" has no natural Arabic card-game term (unlike
    # Spades/Hearts' suit-word reuse), so it's transliterated as a loanword "إيديوت", matching
    # AR4a's "Cribbage" -> "كريبيج" / AR7's "Euchre" -> "يوكر" precedent.
    "Let's Play Idiot!": "لنلعب إيديوت!",
    "Your turn in Idiot!": "دورك في إيديوت!",
    "I won in Idiot!": "فزت في إيديوت!",
    "You won in Idiot!": "لقد فزت في إيديوت!",
    "Joined Idiot!": "انضم إلى إيديوت!",
    # Voice Control labels, same shape as Euchre's ("Euchre game" -> "لعبة يوكر").
    "Idiot": "إيديوت",
    "Idiot game": "لعبة إيديوت",
    "Idiot card game": "لعبة ورق إيديوت",
    "Idiot Invite": "دعوة إيديوت",
    "Idiot Game Invite": "دعوة لعبة إيديوت",
    # Gameplay UI/VoiceOver. "Face-down"/"turned over" reuses Euchre's already-merged "Turned
    # down" -> "مقلوبة"; "Draw pile" parallels the already-merged "Discard pile" -> "كومة الرمي"
    # by swapping the verb root (سحب = draw, in place of رمي = discard). Button/VC text keeps
    # the project's established masdar-noun style ("Play" -> "لعب", "Discard" -> "طرح"); hint
    # sentences keep the established 3rd-person-masculine-verb shape ("Discards the selected
    # card." -> "يطرح البطاقة المحددة."), and "raised" reuses Spades/Scopa's already-merged
    # "Plays the raised card." -> "...المرفوعة." adjective.
    "%lld or higher": "%lld أو أعلى",
    "Any card": "أي بطاقة",
    "Done": "تم",
    "Draw pile": "كومة السحب",
    "Ends your swap turn.": "ينهي دور التبديل الخاص بك.",
    "Face-down cards": "البطاقات المقلوبة",
    "Pick up": "الالتقاط",
    "Pick up the pile": "التقاط الكومة",
    "Pile %lld · Draw %lld": "الكومة %1$lld · السحب %2$lld",
    "Place %lld": "المركز %lld",
    "Play %lld cards": "لعب %lld بطاقات",
    "Plays the raised cards.": "يلعب البطاقات المرفوعة.",
    "Ready": "جاهز",
    "Swap cards, then Ready": "بدّل البطاقات ثم اضغط جاهز",
    "Tap a face-down card": "انقر على بطاقة مقلوبة",
    # Win-screen messages. "You made it out!" (escaped elimination) uses a plain escape verb,
    # mirroring de's literal "entkommen" choice (not "raus", which reads as eliminated) noted in
    # I8b; "You're the Idiot!" uses the transliterated game name as the insult/label, same shape
    # as every other "<X>: the loser" line in this catalog.
    "You made it out!": "لقد نجوت!",
    "You're the Idiot!": "أنت الإيديوت!",
    # Rules page. Title shape matches every other game's "<name> Rules" (قواعد إيديوت, with the
    # transliterated name). "Special Cards"/"How to Lose" are plain descriptive page titles with
    # no prior catalog precedent to reuse. Page bodies coin "resets"/"burns" the pile fresh (first
    # game needing shedding-game pile mechanics in Arabic): "تعيد ... إلى الصفر" (resets to zero)
    # for the 2, "تحرق" (burns, literal) for the 10 and four-of-a-kind, matching the project's
    # established approach of translating meaning over inventing a loanword. Reuses "مقلوبة"
    # (face-down, from Euchre's "Turned down") and "رتبة" (rank, from the already-merged "Sorted
    # by rank" -> "مرتبة حسب الرتبة").
    "Idiot Rules": "قواعد إيديوت",
    "Special Cards": "بطاقات خاصة",
    "How to Lose": "كيف تخسر",
    "Everyone gets 3 face-down cards, 3 face-up cards, and 3 cards in hand. Before play, you may swap your hand cards with your face-up cards.":
        "يحصل كل لاعب على 3 بطاقات مقلوبة، و3 بطاقات مكشوفة، و3 بطاقات في اليد. قبل بدء اللعب، يمكنك تبديل بطاقات يدك مع بطاقاتك المكشوفة.",
    "Play one or more cards of the same rank that are equal to or higher than the top of the pile. If you can't, pick up the whole pile. Keep 3 cards in hand while there are cards left to draw.":
        "العب بطاقة واحدة أو أكثر من نفس الرتبة تساوي أو تزيد عن أعلى بطاقة في الكومة. إذا تعذر ذلك، التقط الكومة بأكملها. احتفظ بثلاث بطاقات في يدك ما دام هناك بطاقات متبقية للسحب.",
    "A 2 resets the pile and can be played on anything. A 10 burns the pile and lets you go again. Four of a kind in a row also burns it.":
        "تعيد بطاقة الـ2 الكومة إلى الصفر ويمكن لعبها على أي بطاقة. تحرق بطاقة الـ10 الكومة وتمنحك دورًا إضافيًا. أربع بطاقات من نفس الرتبة متتالية تحرق الكومة أيضًا.",
    "When your hand is gone, play your face-up cards, then your face-down cards blind. The last player with cards is the Idiot!":
        "عندما تنتهي بطاقات يدك، العب بطاقاتك المكشوفة، ثم بطاقاتك المقلوبة دون أن تراها. آخر لاعب يحتفظ ببطاقات هو الإيديوت!",
}

json.dump(E, open(__file__.replace("_build.py", "_entries.json"), "w", encoding="utf-8"), ensure_ascii=False, indent=2)
print(len(E), "keys")

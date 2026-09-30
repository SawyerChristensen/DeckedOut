"""Builds ar6_entries.json (AR6: Hearts batch) for add_language.py.

31 keys found by rebuilding into build/agent-dd and classifying every *.stringsdata named
Hearts*.swift against `--list-missing`'s output (20 keys), plus the 5 manual MVC captions and
the 6 RulesView.swift Hearts keys (title + "Passing" page title + 4 page descriptions) found by
hand against `--list-missing`'s full output, same ad hoc-but-documented method AR4/AR5 used.
"""
import json

E = {
    # Manual MVC captions (Modern Standard Arabic, no native-speaker review, same standing
    # caveat as every prior batch). "Hearts" reuses the already-merged suit-word game name
    # (AR3b's "الكبة"), matching the Cribbage/Spades caption shape exactly.
    "Let's Play Hearts!": "لنلعب الكبة!",
    "Your turn in Hearts!": "دورك في الكبة!",
    "I won in Hearts!": "فزت في الكبة!",
    "You won in Hearts!": "لقد فزت في الكبة!",
    "Joined Hearts!": "انضم إلى الكبة!",
    # Voice Control labels, same shape as Spades' ("Spades game" -> "لعبة البستوني").
    "Hearts game": "لعبة الكبة",
    "Hearts card game": "لعبة ورق الكبة",
    "Hearts Invite": "دعوة الكبة",
    "Hearts Game Invite": "دعوة لعبة الكبة",
    # Passing vocabulary. "Pass" (the button that confirms 3 picked cards, also its own Voice
    # Control label) uses the masdar/verbal-noun form "تمرير", matching AR3b's established
    # masdar-style Voice Control convention (e.g. "بدء اللعبة"). "Waiting to pass…" reuses
    # AR3c's "في انتظار %@…" root phrase but with no seat argument, since this is shown to
    # everyone while passing is still open, not to one specific seat.
    "Pass 3 cards left": "مرر 3 بطاقات لليسار",
    "Pass 3 cards right": "مرر 3 بطاقات لليمين",
    "Pass 3 cards across": "مرر 3 بطاقات للمقابل",
    "Pass": "تمرير",
    "Confirm pass": "تأكيد التمرير",
    "Passes the selected cards.": "يمرر البطاقات المحددة.",
    "%lld of 3 selected": "%lld من 3 محددة",
    "Waiting to pass…": "في انتظار التمرير…",
    "Selected to pass": "محددة للتمرير",
    "Received in the pass": "مستلمة في التمرير",
    # Hand-results and score-line keys. "Shot the moon" has no Arabic card-game idiom (same
    # gap every other language's H8b batch hit), rendered as a plain "%@ fired the moon!"
    # verb-subject-object sentence (Arabic default word order), mirroring de's literal
    # "hat den Mond geschossen"/ru's "выстрел в Луну" rather than ja's transliteration.
    # "Low" (the lowest total at the table) is "الأدنى" ("the lowest"), matching the existing
    # "Total: %lld" -> "الإجمالي: %lld" colon-label shape for "Points this hand: %lld".
    # "%lld points" uses the singular tamyiz form "نقطة" already established in the merged
    # Spades rules text ("100 نقطة").
    "%@ shot the moon!": "أطلق %@ القمر!",
    "Everyone else +26": "جميع الآخرين +26",
    "Points this hand: %lld": "نقاط هذه اليد: %lld",
    "%lld points": "%lld نقطة",
    "Low %lld": "الأدنى %lld",
    "You %lld · Low %lld": "أنت %lld · الأدنى %lld",
    # Rules page. Title shape matches every other game's "<name> Rules" (قواعد الكبة); "Passing"
    # page title is the definite verbal noun "التمرير", matching Spades' "Bidding" ->
    # "المزايدة" shape. Page bodies reuse already-merged vocabulary: "Clubs" -> "السبيتي"
    # (AR3b), "Queen"/"Spades" -> "الملكة"/"البستوني" (AR3b/AR3c), and the "follow suit" /
    # "highest card wins the trick" phrasing already merged for Spades in AR5.
    "Hearts Rules": "قواعد الكبة",
    "Passing": "التمرير",
    "Each of the 4 players is dealt 13 cards. Everyone plays for themselves — the goal is to take as few points as possible.":
        "يحصل كل من اللاعبين الأربعة على 13 بطاقة. يلعب كل لاعب لنفسه — والهدف هو جمع أقل عدد ممكن من النقاط.",
    "Pick 3 cards to pass to another player. You pass left, then right, then across, and then hold and keep your hand.":
        "اختر 3 بطاقات لتمريرها إلى لاعب آخر. مرر لليسار، ثم لليمين، ثم للمقابل، ثم احتفظ بيدك دون تمرير.",
    "The 2 of clubs leads. Follow the suit led if you can; the highest card of that suit wins the trick. Hearts can't be led until one has been played.":
        "تبدأ الجولة الأولى ببطاقة 2 من السبيتي. اتبع نوع البطاقة التي بدأت بها الأخذة إن استطعت؛ تفوز أعلى بطاقة من ذلك النوع بالأخذة. لا يمكن البدء ببطاقة كبة قبل أن تُلعب واحدة.",
    "Every heart is 1 point and the Queen of Spades is 13. Take all of them and you 'shoot the moon': you score 0 and everyone else gets 26. When someone reaches 100, the lowest score wins!":
        "كل بطاقة كبة تساوي نقطة واحدة، وملكة البستوني تساوي 13 نقطة. إذا أخذتها جميعًا فقد 'أطلقت القمر': تسجّل 0 ويحصل كل الآخرين على 26 نقطة. وعندما يصل أحدهم إلى 100 نقطة، يفوز صاحب أقل نتيجة!",
}

json.dump(E, open(__file__.replace("_build.py", "_entries.json"), "w", encoding="utf-8"), ensure_ascii=False, indent=2)
print(len(E), "keys")

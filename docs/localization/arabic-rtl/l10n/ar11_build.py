"""Builds ar11_entries.json (AR11: Yaniv batch) for add_language.py.

29 keys found by rebuilding into build/agent-dd and classifying every *.stringsdata named
Yaniv*.swift against `--list-missing`'s output (18 keys, all confirmed Yaniv-specific — the
shared vocabulary it reuses, e.g. "Stock"/"Selected"/"Waiting for %@…"/"Score", already had `ar`
from earlier batches), plus the 5 manual MVC captions and the 6 `RulesView.swift` Yaniv-specific
keys (title + the "Calling Yaniv" page title + all 4 page descriptions — unlike every prior
per-game batch, none of Yaniv's rules-page titles are shared with another game's rules, so all 4
bodies were still missing) found by hand against `--list-missing`'s full output, same ad hoc
method AR4-AR10 used.
"""
import json

E = {
    # Manual MVC captions (Modern Standard Arabic, no native-speaker review, same standing
    # caveat as every prior batch). "Yaniv" stays an untranslated Latin loanword in every
    # language already in the catalog (per Yaniv's own Y8a precedent: kept in Latin script
    # even inside non-Latin scripts), matching AR9/AR10's "Scopa"/"Whot" treatment.
    "Let's Play Yaniv!": "لنلعب Yaniv!",
    "Your turn in Yaniv!": "دورك في Yaniv!",
    "I won in Yaniv!": "فزت في Yaniv!",
    "You won in Yaniv!": "لقد فزت في Yaniv!",
    "Joined Yaniv!": "انضم إلى Yaniv!",
    # Voice Control labels, same "لعبة"/"لعبة ورق"/"دعوة" shape as every other game's labels
    # (AR9/AR10), with the bare game name kept Latin per the above. "Yaniv!" is the call/
    # win-screen headline — kept untranslated too, matching Y8b's own precedent that both call
    # words ("Yaniv!"/"Asaf") stay loanwords in every language since they're actually shouted
    # in play, not just a game name.
    "Yaniv": "Yaniv",
    "Yaniv game": "لعبة Yaniv",
    "Yaniv card game": "لعبة ورق Yaniv",
    "Yaniv Invite": "دعوة Yaniv",
    "Yaniv Game Invite": "دعوة لعبة Yaniv",
    "Yaniv!": "Yaniv!",
    # Gameplay UI/VoiceOver. "+30 Asaf"/"Asaf" stays literal in every language already in the
    # catalog (checked de/fr/ru/ja/hi/tr before translating) — kept as-is here too. "Call
    # Yaniv" (Voice Control label) uses the masdar/verbal-noun form "نداء Yaniv" ("the calling
    # of Yaniv"), matching AR3b's established masdar-style VC convention and reused again for
    # the rules-page title below. "Eliminated"/"يستبعدك" (page 4) share the same ب-ع-د
    # (exclude) root for internal consistency — first game needing elimination vocabulary, no
    # prior catalog precedent. "Joker" is the common Arabic card-game loanword (جوكر, as used
    # in Trix/Conquian), matching every other language's own loanword choice (de/fr/tr keep
    # "Joker" too). "Round %lld" reuses "الجولة" already established by Scopa's "Round %lld ·
    # First to %lld" (AR9); "Score: %lld" reuses "النتيجة" already established at AR3c's bare
    # "Score" key. "Take %@" is the same imperative shape as Scopa's "Take the %lld" -> "خذ
    # الـ%lld" (AR9). "Pick cards to discard"/"Hand: %lld" reuse "طرح" (discard, from the
    # already-merged "Choose a card to discard" -> "اختر بطاقة لطرحها") and "يد" (hand, from
    # the already-merged "Your Hand" -> "يدك") respectively — "Hand: %lld" shows on any seat's
    # plate, not just the viewer's own, so it's the neutral "اليد" rather than a possessive.
    # "Not a valid combo" coins "تركيبة" (combination) fresh — first game needing multi-card
    # combo vocabulary, no prior catalog precedent (same gap Y8b's own notes flagged for every
    # other language).
    "+30 Asaf": "+30 Asaf",
    "Call Yaniv": "نداء Yaniv",
    "Calls Yaniv, ending the round.": "يُنادي بـYaniv، فينهي الجولة.",
    "Eliminated": "مستبعد",
    "Hand: %lld": "اليد: %lld",
    "Joker": "جوكر",
    "Not a valid combo": "تركيبة غير صالحة",
    "Pick cards to discard": "اختر بطاقات لطرحها",
    "Round %lld": "الجولة %lld",
    "Score: %lld": "النتيجة: %lld",
    "Take %@": "خذ %@",
    "The game has ended": "انتهت اللعبة",
    # Rules page. "Yaniv Rules" matches every other game's "قواعد <name>" shape (AR4a/AR7/
    # AR8/AR9/AR10), name kept Latin. "Calling Yaniv" reuses the "Call Yaniv" masdar phrase
    # above, matching how Euchre's "Choosing Trump" -> "اختيار الحكم" and Hearts' "Passing" ->
    # "التمرير" are both masdar-form page titles (AR5/AR6/AR7). Page bodies reuse established
    # vocabulary: "آس" for Ace (AR3b), "تتابع" for a run of consecutive cards (Cribbage's
    # "Run", AR4b), "نوع" for suit (Hearts' "Follow the suit", AR6), "طرح"/"طرحها" for discard
    # (as above), "يدك"/"إجمالي" for hand total, and the "مستبعد"-rooted "يستبعدك" for
    # elimination (page 4), tying the rules text to the in-game "Eliminated" badge above.
    "Yaniv Rules": "قواعد Yaniv",
    "Calling Yaniv": "نداء Yaniv",
    "Everyone gets 5 cards from a 54-card deck (a standard deck plus 2 jokers). Aces count 1, face cards count 10, jokers count 0 — keep your hand's total low.":
        "يحصل كل لاعب على 5 بطاقات من مجموعة من 54 بطاقة (مجموعة قياسية مع إضافة 2 جوكر). الآس يساوي 1، وبطاقات الصور تساوي 10، والجوكر يساوي 0 — حافظ على انخفاض إجمالي يدك.",
    "Discard a single card, a group of matching cards, or a run of consecutive cards in one suit — jokers count as any card you need — then draw one card from the deck or take the first or last card the previous player just discarded.":
        "اطرح بطاقة واحدة، أو مجموعة من البطاقات المتطابقة، أو تتابعًا من بطاقات متتالية من نوع واحد — ويُحسب الجوكر كأي بطاقة تحتاجها — ثم اسحب بطاقة واحدة من المجموعة أو خذ أول أو آخر بطاقة طرحها اللاعب السابق.",
    "Once your hand totals 5 points or less, you may call Yaniv instead of taking a turn. If nobody else has an equal or lower total, you score 0 and everyone else scores their hand. If someone ties or beats you, you score your hand plus a 30-point penalty instead.":
        "عندما يصل إجمالي يدك إلى 5 نقاط أو أقل، يمكنك أن تنادي بـYaniv بدلاً من أخذ دورك. إذا لم يكن لدى أي لاعب آخر إجمالي مساوٍ أو أقل، تسجّل 0 ويسجّل كل الآخرين إجمالي يدهم. وإذا تساوى معك أحدهم أو تخطّاك، تسجّل إجمالي يدك بالإضافة إلى 30 نقطة جزائية.",
    "Scores add up across rounds. Landing on exactly 100 or 200 cuts your score in half; going over 200 eliminates you. The last player left wins.":
        "تتجمّع النقاط عبر الجولات. الوصول إلى 100 أو 200 بالضبط يقسم نتيجتك إلى النصف؛ وتجاوز 200 يستبعدك من اللعب. يفوز آخر لاعب يتبقى.",
}

json.dump(E, open(__file__.replace("_build.py", "_entries.json"), "w", encoding="utf-8"), ensure_ascii=False, indent=2)
print(len(E), "keys")

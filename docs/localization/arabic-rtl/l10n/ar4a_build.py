"""Builds ar4a_entries.json (AR4a: Cribbage batch, part 1) for add_language.py.

AR4 (batch 2 — Cribbage, 76 keys missing `ar`) split into AR4a (seat/crib/hand-label,
discard-hint, sort/UI, rules & manual caption keys, 46 keys) / AR4b (pegging-callout,
show-breakdown, VoiceOver-announcement and message-summary keys, 30 keys) since the
full batch is over the ~15-60 per-task guideline. Found by classifying build/agent-dd's
*.stringsdata for every file named Cribbage*.swift (same ad hoc method AR3a-c used),
plus the 8 manual MVC/RulesView captions no extractor catches (Cribbage Rules, Let's
Play Cribbage!, Your turn/I won/You won/Joined Cribbage!, The Play, The Show).
"""
import json

E = {
    # Crib (the dealer's bonus hand) — kept as a short loanword "الكريب", matching
    # the project's established preference (AR3b) for real Arabic card-game loanwords
    # over literal translation.
    "Crib": "الكريب",
    "Your Crib": "كريبك",
    "Opponent's Crib": "كريب الخصم",
    "Left Opponent's Crib": "كريب الخصم الأيسر",
    "Right Opponent's Crib": "كريب الخصم الأيمن",
    "Partner's Crib": "كريب الشريك",
    "Player %lld's Crib": "كريب اللاعب %lld",
    "Your Hand": "يدك",
    "Opponent's Hand": "يد الخصم",
    "Left Opponent's Hand": "يد الخصم الأيسر",
    "Right Opponent's Hand": "يد الخصم الأيمن",
    "Partner's Hand": "يد الشريك",
    "Player %lld's Hand": "يد اللاعب %lld",
    "Choose 1 card for the dealer's crib": "اختر بطاقة واحدة لكريب الموزّع",
    "Choose 1 card for your crib": "اختر بطاقة واحدة لكريبك",
    "Choose 1 card for your partner's crib": "اختر بطاقة واحدة لكريب شريكك",
    "Choose 2 cards for your crib": "اختر بطاقتين لكريبك",
    "Choose 2 cards for your opponent's crib": "اختر بطاقتين لكريب خصمك",
    "Discard to crib": "الرمي إلى الكريب",
    "Send to crib": "الإرسال إلى الكريب",
    "Sort": "فرز",
    "Sort cards": "فرز البطاقات",
    "Sort hand": "فرز اليد",
    "Sorted by rank": "مرتبة حسب الرتبة",
    "Sorted by suit and rank": "مرتبة حسب النوع والرتبة",
    "Dealt order": "ترتيب التوزيع",
    "Rank": "الرتبة",
    "Suit/Rank": "النوع/الرتبة",
    "Cycles between the original order, sorted by suit and rank, and sorted by rank.":
        "يتنقل بين الترتيب الأصلي، والترتيب حسب النوع والرتبة، والترتيب حسب الرتبة.",
    # No equivalent idiom in Arabic (same gap the T7d English batch found in every other
    # language): rendered as a plain escalating pair, matching that batch's approach.
    "Skunk!": "فوز ساحق!",
    "Double skunk!": "كسح تام!",
    "Starter": "البادئة",
    "No points": "بدون نقاط",
    # Game name transliterated (no established Arabic word for "Cribbage"), matching
    # every other loanword game term chosen so far (بوكر/بريدج-style transliteration).
    "Cribbage": "كريبيج",
    "Cribbage game": "لعبة كريبيج",
    "Cribbage card game": "لعبة ورق كريبيج",
    "Cribbage Invite": "دعوة كريبيج",
    "Cribbage Game Invite": "دعوة لعبة كريبيج",
    "Cribbage Rules": "قواعد كريبيج",
    "Let's Play Cribbage!": "لنلعب كريبيج!",
    "Your turn in Cribbage!": "دورك في كريبيج!",
    "I won in Cribbage!": "فزت في كريبيج!",
    "You won in Cribbage!": "لقد فزت في كريبيج!",
    "Joined Cribbage!": "انضم إلى كريبيج!",
    "The Play": "مرحلة اللعب",
    # "The Show" (Cribbage's counting/reveal phase) rendered as "revealing the cards"
    # rather than reusing the pegging "count" word (العد), to avoid the same
    # count-vs-show collision the English T7e batch had to dodge in it/pt.
    "The Show": "كشف الأوراق",
}

json.dump(E, open(__file__.replace("_build.py", "_entries.json"), "w", encoding="utf-8"), ensure_ascii=False, indent=2)
print(len(E), "keys")

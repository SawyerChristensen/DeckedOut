"""Builds ar9_entries.json (AR9: Scopa batch) for add_language.py.

29 keys found by rebuilding into build/agent-dd and classifying every *.stringsdata named
Scopa*.swift against `--list-missing`'s output (19 keys), plus the 5 manual MVC captions and
the 5 RulesView.swift Scopa-specific keys (title + the 4 page descriptions) found by hand
against `--list-missing`'s full output, same ad hoc-but-documented method AR4-AR8 used.
"Scoring"/"The Deal" page titles are shared with other games' rules pages (Golf/Idiot etc.)
and are left for AR13, matching AR8's "The Deal"/"How to Win" precedent.
"""
import json

E = {
    # Manual MVC captions (Modern Standard Arabic, no native-speaker review, same standing
    # caveat as every prior batch). "Scopa" itself stays an untranslated Latin loanword in
    # EVERY language already in the catalog, including non-Latin scripts (ru/ja/hi all keep
    # literally "Scopa") per its own catalog comment ("stays untranslated") — unlike
    # Cribbage/Euchre/Idiot, which got transliterated into Arabic script. Followed that
    # precedent instead of AR4a/AR7/AR8's transliteration approach.
    "Let's Play Scopa!": "لنلعب Scopa!",
    "Your turn in Scopa!": "دورك في Scopa!",
    "I won in Scopa!": "فزت في Scopa!",
    "You won in Scopa!": "لقد فزت في Scopa!",
    "Joined Scopa!": "انضم إلى Scopa!",
    # Voice Control labels, same "لعبة"/"لعبة ورق"/"دعوة" shape as every other game's labels,
    # with the bare game name kept Latin per the above.
    "Scopa": "Scopa",
    "Scopa game": "لعبة Scopa",
    "Scopa card game": "لعبة ورق Scopa",
    "Scopa Invite": "دعوة Scopa",
    "Scopa Game Invite": "دعوة لعبة Scopa",
    # Gameplay UI/VoiceOver. "Coins" reuses the already-merged "Diamonds" suit word
    # الديناري (AR3b) rather than a literal "coins" translation: Arabic's own suit name is
    # itself a loanword of Italian "denari" (coins), so this is the closest possible match to
    # how it/de/fr/ru render "Coins" as their own Diamonds-suit word. "Seven of coins" follows
    # AR3c's established "%@ of %@" -> "%@ من %@" shape. "Stock" reuses Idiot's already-merged
    # "Draw pile" -> "كومة السحب" (AR8) verbatim, since both describe the same face-down
    # draw pile. "Take"/"capture" hints share one root (أخذ, take/capture) across all four
    # capture-related keys for internal consistency. "Primiera" has no Arabic card-game
    # precedent (first game needing it); every Latin-script language kept it as-is (already
    # Latin) while ru/ja/hi transliterated into their own script — followed the
    # non-Latin-script precedent and transliterated: بريميرا.
    "Captured: %lld": "المأخوذ: %lld",
    "Cards": "البطاقات",
    "Coins": "الديناري",
    "No capture — it stays on the table": "لا أخذ — تبقى البطاقة على الطاولة",
    "Pick a card": "اختر بطاقة",
    "Primiera": "بريميرا",
    "Round %lld · First to %lld": "الجولة %1$lld · الهدف %2$lld",
    "Scopa!": "Scopa!",
    "Scopas": "Scopa",
    "Scopas: %lld": "Scopa: %lld",
    "Seven of coins": "سبعة من الديناري",
    "Stock": "كومة السحب",
    "Take cards that add up to %lld": "خذ بطاقات مجموعها %lld",
    "Take the %lld": "خذ الـ%lld",
    # Rules page. Title shape matches every other game's "قواعد <name>" (AR4a/AR7/AR8), with
    # the name kept Latin per the above. Page bodies reuse established vocabulary: "جمع"/"أخذ"
    # (take/capture) from the gameplay hints above, "الديناري" for coins/diamonds, "بريميرا"
    # for primiera, and "scopa" kept as a lowercase Latin loanword mid-sentence (matching hi's
    # own choice to keep "scopa"/"primiera" as bare loanwords embedded in its script rather
    # than coining a native term, rather than it's "Settebello" nickname route for the 7).
    "Scopa Rules": "قواعد Scopa",
    "Everyone gets 3 cards and 4 cards go face-up on the table. Cards are dealt again, 3 at a time, until the deck runs out. Aces are 1, and the jack, queen and king are 8, 9 and 10.":
        "يحصل كل لاعب على 3 بطاقات، وتوضع 4 بطاقات مكشوفة على الطاولة. يُعاد التوزيع، 3 بطاقات في كل مرة، حتى تنتهي الورق. الآس يساوي 1، والولد والملكة والملك يساوون 8 و9 و10.",
    "Play one card. If a table card has the same value, you must take it. Otherwise you may take any cards that add up to your card's value. If you can't take anything, your card stays on the table.":
        "العب بطاقة واحدة. إذا كانت بطاقة على الطاولة بنفس القيمة، يجب أن تأخذها. وإلا يمكنك أخذ أي بطاقات يبلغ مجموعها قيمة بطاقتك. إذا تعذر عليك أخذ أي شيء، تبقى بطاقتك على الطاولة.",
    "Taking every card on the table is a scopa and scores 1 point, except on the last play of the round. Whoever captured last takes the leftover cards.":
        "أخذ جميع البطاقات من الطاولة يُسمى scopa ويُسجل نقطة واحدة، إلا في آخر لعبة من الجولة. من أخذ آخرًا يحصل على البطاقات المتبقية.",
    "After each round score 1 point each for the most cards, the most diamonds (coins), the 7 of diamonds, and the best primiera (highest cards across all four suits), plus each scopa. First to 11 wins. With 4 players you play in teams of two.":
        "بعد كل جولة تُمنح نقطة لكل من: أكثر البطاقات، أكثر الديناري، سبعة الديناري، وأفضل بريميرا (أعلى البطاقات في الأنواع الأربعة)، بالإضافة إلى نقطة لكل scopa. أول من يصل إلى 11 يفوز. مع 4 لاعبين تُلعب في فرق ثنائية.",
}

json.dump(E, open(__file__.replace("_build.py", "_entries.json"), "w", encoding="utf-8"), ensure_ascii=False, indent=2)
print(len(E), "keys")

"""Builds ar4b_entries.json (AR4b: Cribbage batch, part 2) for add_language.py.

AR4 (batch 2 -- Cribbage, 76 keys missing `ar`) split into AR4a (seat/crib/hand-label,
discard-hint, sort/UI, rules & manual caption keys, 46 keys, already merged) and AR4b
(pegging-callout, show-breakdown, VoiceOver-announcement and message-summary keys, this
batch, 30 keys). Found the same way AR4a did: rebuilding into build/agent-dd, then
classifying every *.stringsdata named Cribbage*.swift, keeping the keys AR4a didn't cover
(matches --list-missing exactly: 30 keys, confirming AR4's own 46+30=76 split).
"""
import json

E = {
    # Pegging callouts (Modern Standard Arabic, no native-speaker review, same standing
    # caveat as every prior batch). "مقابل" ("for"/"in exchange for", the word used in
    # Arabic sports-score notation like "3 مقابل 1") mirrors the English "<event> for
    # <points>" callout shape across every one of these, rather than spelling out
    # "points" (which the English source doesn't say either).
    "15 for 2": "15 مقابل 2",
    "31 for 2": "31 مقابل 2",
    # "Pair"/"3 of a kind"/"4 of a kind" as Arabic poker terms (ثلاثية/رباعية), matching
    # T7c's own precedent of reusing each language's real poker term for these ranks.
    "Pair for 2": "زوج مقابل 2",
    "3 of a kind for 6": "ثلاثية مقابل 6",
    "4 of a kind for 12": "رباعية مقابل 12",
    # "Run" -> تتابع (sequence), reused below in the show breakdown's "Runs: %lld" too.
    "Run of %lld for %lld": "تتابع من %lld مقابل %lld",
    # "Go" has no Arabic card-game equivalent to crib from (first game here to need it);
    # rendered as مرور ("a pass/passing"), matching the project's stated approach of
    # translating the meaning rather than transliterating unfamiliar jargon.
    "Go": "مرور",
    "Go for 1": "مرور مقابل 1",
    # "His heels" has no Arabic idiom either (same gap AR4a's Skunk!/Double skunk! hit),
    # so it's rendered functionally as "starter's jack, for 2" -- self-contained, reusing
    # AR4a's already-merged "Starter" (البادئة) and AR3b's "Jack" (الولد).
    "His heels for 2": "ولد البادئة مقابل 2",
    "Last card for 1": "آخر بطاقة مقابل 1",
    # Show-panel breakdown lines. "Flush" stays the Arabic poker-scene loanword (فلاش,
    # e.g. "فلاش رويال"), matching T7c's "loanword where the poker scene borrows it"
    # option. "Nobs" similarly has no equivalent -- rendered functionally as "the
    # matching jack", same approach English's own precedent used ("matching Jack").
    # "Fifteens" is a coined collective label (الخمسة عشرات) with no prior Arabic
    # cribbage precedent to confirm against, parallel to Finnish "15:t"/Russian
    # "Пятнадцатки" being flagged as original coinages in the English batch's own notes.
    "Fifteens: %lld": "الخمسة عشرات: %lld",
    "Pairs: %lld": "الأزواج: %lld",
    "Runs: %lld": "التتابعات: %lld",
    "Flush: %lld": "الفلاش: %lld",
    "Nobs: %lld": "الولد المطابق: %lld",
    "Total: %lld": "الإجمالي: %lld",
    # VoiceOver announcements and message summaries. Reuse AR4a's "Crib"/"crib" loanword
    # (الكريب) and AR3c's "%@ of %@" -> "%@ من %@" card-name join pattern.
    "%@ discarded to the crib.": "%@ رمى بطاقات إلى الكريب.",
    "You discarded to the crib.": "لقد رميت البطاقات إلى الكريب.",
    "Discarded to the crib": "رمي البطاقات إلى الكريب",
    "Played %@ of %@": "لعب %@ من %@",
    "%@ played %@. Count %lld.": "%@ لعب %@. العدّ %lld.",
    "You played %@. Count %lld.": "لقد لعبت %@. العدّ %lld.",
    "Count %lld.": "العدّ %lld.",
    "Count %lld. Last card: %@.": "العدّ %lld. آخر بطاقة: %@.",
    "Can't play, the count would go over 31": "لا يمكن اللعب، سيتجاوز العدّ 31",
    "Starter: %@.": "البادئة: %@.",
    "New hand: %@": "يد جديدة: %@",
    "Scored %lld in the show": "سجّل %lld في كشف الأوراق",
    "Plays the raised card.": "يلعب البطاقة المرفوعة.",
    "Puts the selected cards in the crib.": "يضع البطاقات المحددة في الكريب.",
}

json.dump(E, open(__file__.replace("_build.py", "_entries.json"), "w", encoding="utf-8"), ensure_ascii=False, indent=2)
print(len(E), "keys")

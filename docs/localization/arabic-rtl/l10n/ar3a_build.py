"""Builds ar3a_entries.json (AR3a: MainMenuView.swift keys) for add_language.py.

Batch 1 (shared/menu/general UI) split into AR3a (main menu proper) / AR3b (menu
carousel + shared join/waiting/card vocab) / AR3c (cross-game vocabulary shared by
3+ games) since the full batch-1 key set (~100 keys) is much larger than the
~15-60 per-task guideline. Excludes the 3 emoji keys ('shouldTranslate': false in
the catalog, so every language skips them, not just ar).
"""
import json

E = {
    "%@ - Card Back": "%@ - ظهر الورقة",
    "%@ - Full Deck": "%@ - المجموعة الكاملة",
    "%@ win count: %lld": "عدد انتصارات %@: %lld",
    "%lld": "%lld",
    "%lld cards": "%lld بطاقة",
    "%lld of %@": "%lld من %@",
    "%lld Wins": "%lld فوز",
    "Attaches the game to your message so you can send it.": "يُرفق اللعبة برسالتك حتى تتمكن من إرسالها.",
    "Back": "رجوع",
    "Back to main menu": "العودة إلى القائمة الرئيسية",
    "Create Game": "إنشاء لعبة",
    "Deck of cards": "مجموعة أوراق اللعب",
    "Drag the cards left or right": "اسحب الأوراق يمينًا أو يسارًا",
    "Hand Size:": "عدد الأوراق:",
    "Joker card": "ورقة الجوكر",
    "Left Arrow": "السهم الأيسر",
    "New": "جديد",
    "New Game": "لعبة جديدة",
    "Owned": "مملوك",
    "Restore Purchases": "استعادة المشتريات",
    "Select": "اختيار",
    "Selected game: %@": "اللعبة المختارة: %@",
    "Selected theme: %@": "السمة المختارة: %@",
    "Start Game": "بدء اللعبة",
    "Tap a card to select a game": "اضغط على ورقة لاختيار لعبة",
    "Themes": "السمات",
    "Win a game": "الفوز بلعبة واحدة",
    "Win two games": "الفوز بلعبتين",
}

json.dump(E, open(__file__.replace("_build.py", "_entries.json"), "w", encoding="utf-8"), ensure_ascii=False, indent=2)
print(len(E), "keys")

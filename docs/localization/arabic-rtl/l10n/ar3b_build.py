"""Builds ar3b_entries.json (AR3b: MenuCardWheel.swift + shared join/waiting/card-vocab keys) for
add_language.py.

Batch 1 (shared/menu/general UI) split into AR3a (main menu proper) / AR3b (menu carousel + shared
join/waiting/card vocab) / AR3c (cross-game vocabulary shared by 3+ games) since the full batch-1
key set (~100 keys) is much larger than the ~15-60 per-task guideline. Sources: MenuCardWheel.swift,
CardDef.swift, JoinGameView.swift, WaitingOverlayView.swift, CaptionTextView.swift,
MessagesViewController.swift's generic (non-per-game) captions, plus Dismiss/Exit/You won!/Your
opponent won! (found via classifying build/agent-dd's *.stringsdata by source file, the same ad hoc
method AR3a's notes describe).
"""
import json

E = {
    "%@ Card": "بطاقة %@",
    "%@%@": "%@%@",
    "%@...": "%@...",
    "%lld / %lld": "%lld / %lld",
    "...": "...",
    "Ace": "الآس",
    "Another player joined at the same time you did. Please try again.": "انضم لاعب آخر في نفس الوقت الذي انضممت فيه. يُرجى المحاولة مرة أخرى.",
    "Clubs": "السبيتي",
    "Current Game": "اللعبة الحالية",
    "Diamonds": "الديناري",
    "Discarded %@ of %@": "طرح %@ من %@",
    "Dismiss": "إغلاق",
    "Equip %@": "تجهيز %@",
    "Equip Theme": "تجهيز السمة",
    "Error loading match data.": "خطأ في تحميل بيانات المباراة.",
    "Exit": "خروج",
    "Game Selection Carousel": "كاروسيل اختيار اللعبة",
    "Hearts": "الكبة",
    "I won in %@!": "فزت في %@!",
    "Jack": "الولد",
    "Join Game": "انضم إلى اللعبة",
    "Joined %@!": "انضم إلى %@!",
    "Joined: %lld / %lld": "المنضمون: %lld / %lld",
    "Joining…": "جارٍ الانضمام…",
    "King": "الملك",
    "Let's Play %@!": "هيا نلعب %@!",
    "New game! \nUpdate your app to play!": "لعبة جديدة!\nحدّث تطبيقك للعب!",
    "Open %@": "فتح %@",
    "Open Game": "فتح اللعبة",
    "Open submenu": "فتح القائمة الفرعية",
    "Play %@": "لعب %@",
    "Play Game": "لعب اللعبة",
    "Queen": "الملكة",
    "Select %@": "اختيار %@",
    "Select Game": "اختيار اللعبة",
    "Select Theme": "اختيار السمة",
    "Spades": "البستوني",
    "Swipe up or down to change game. Double tap to open the %@ menu.": "مرر لأعلى أو لأسفل لتغيير اللعبة. انقر نقرًا مزدوجًا لفتح قائمة %@.",
    "Theme Selection Carousel": "كاروسيل اختيار السمة",
    "Waiting for opponent": "في انتظار الخصم",
    "Waiting for opponents": "في انتظار الخصوم",
    "You won!": "لقد فزت!",
    "Your opponent won!": "فاز خصمك!",
    "Your turn in %@!": "دورك في %@!",
}

json.dump(E, open(__file__.replace("_build.py", "_entries.json"), "w", encoding="utf-8"), ensure_ascii=False, indent=2)
print(len(E), "keys")

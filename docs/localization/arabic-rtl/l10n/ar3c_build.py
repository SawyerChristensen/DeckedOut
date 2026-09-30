"""Builds ar3c_entries.json (AR3c: cross-game shared vocabulary) for add_language.py.

The last third of batch 1 (shared/menu/general UI). Unlike AR3a/AR3b (whose keys come from one or
two source files each), these ~31 keys were found by classifying build/agent-dd's *.stringsdata by
source file the same ad hoc way AR3a/AR3b did, then keeping only keys whose source files span 4+
different games (seat names, common buttons/VoiceOver phrases, Voice Control labels reused by every
game). See this task's AGENT notes for the exact script used to find them.
"""
import json

E = {
    "%@ of %@": "%@ من %@",
    "%@. Cards: %lld": "%@. البطاقات: %lld",
    "%@: %@": "%@: %@",
    "Can't play this card": "لا يمكن لعب هذه البطاقة",
    "Card Game": "لعبة ورق",
    "Confirm": "تأكيد",
    "Discard pile": "كومة الرمي",
    "Game rules": "قواعد اللعبة",
    "Left Opponent": "الخصم الأيسر",
    "Next": "التالي",
    "Open card game": "فتح لعبة الورق",
    "Opponent": "الخصم",
    "Opponents": "الخصوم",
    "Partner": "الشريك",
    "Play": "لعب",
    "Player %lld": "اللاعب %lld",
    "Right Opponent": "الخصم الأيمن",
    "Rules": "القواعد",
    "Score": "النتيجة",
    "Selected": "محددة",
    "Show game rules": "عرض قواعد اللعبة",
    "Show rules": "عرض القواعد",
    "Skip": "تخطي",
    "Skips to the end of the animations.": "ينتقل إلى نهاية الرسوم المتحركة.",
    "Team %lld": "الفريق %lld",
    "Update the app to keep playing": "حدّث تطبيقك لمواصلة اللعب",
    "Waiting for %@…": "في انتظار %@…",
    "You": "أنت",
    "Your Team": "فريقك",
    "the %@": "%@",
    "the rules": "القواعد",
}

json.dump(E, open(__file__.replace("_build.py", "_entries.json"), "w", encoding="utf-8"), ensure_ascii=False, indent=2)
print(len(E), "keys")

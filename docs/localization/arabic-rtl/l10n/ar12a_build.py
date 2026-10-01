"""Builds ar12a_entries.json (AR12a: Golf/Gin Rummy/Crazy 8s captions, titles, and
Voice Control labels batch) for add_language.py.

43 keys found by grepping --list-missing's full output against the three games' own
source files (GolfGameView.swift, GinGameView.swift, Crazy8sGameView.swift and their
GameManagers) to confirm each key is exclusive to Golf, Gin Rummy, or Crazy 8s (and its
Mau-Mau/Switch/Pesten variants) — not a shared cross-game string. Deliberately excludes
shared RulesView chrome/section titles ("Close", "How to Win", "The Deal", "Scoring",
"Melds", "The Layout", "Your Turn", "Unknown Game", etc.) and the unused "Start Game!" —
those are reused by many already-translated games too and are left for AR13's final
sweep, matching how AR4-AR11 never touched them either. Gameplay UI/VoiceOver keys and
rules-page body text for these three games are split into AR12b/AR12c.
"""
import json

E = {
    # Game names. Unlike Golf/Gin Rummy/Crazy 8s in most other languages in this catalog
    # (which translate or transliterate them, e.g. ru "Гольф"/"Джин-рамми", fr "8
    # américain"), Arabic follows this project's own established Arabic-specific pattern
    # from AR4-AR11 instead: every other game name so far (Cribbage, Scopa, Whot, Yaniv)
    # stayed either a transliteration or a real Arabic equivalent, decided per name. Golf
    # uses "الغولف" — the ordinary Arabic word for the sport (as in "لاعب الغولف"), already
    # a de facto loanword. Gin Rummy is transliterated "جين رامي" ("جين" for the short form
    # "Gin") rather than the more literal "جن" (jinn/insanity root — a false-friend
    # homograph worth avoiding here). Crazy 8s is translated for meaning, "الثمانيات
    # المجنونة" (lit. "the crazy eights"), parallel to how ru/fr actually translate it
    # rather than transliterate. Mau-Mau/Switch/Pesten (the regional Crazy 8s variants)
    # stay untranslated Latin loanwords, matching how de/fr/ja already render them and
    # how this project's own Cribbage/Scopa/Whot/Yaniv names stayed Latin.
    "Golf": "الغولف",
    "Gin": "جين",
    "Gin Rummy": "جين رامي",
    "Crazy 8s": "الثمانيات المجنونة",
    "Mau-Mau": "Mau-Mau",
    "Switch": "Switch",
    "Pesten": "Pesten",
    # Voice Control transcript-bubble labels, same "لعبة"/"لعبة ورق"/"دعوة"/"دعوة لعبة"
    # shape established at AR9/AR10/AR11 for every other game.
    "Golf game": "لعبة الغولف",
    "Golf card game": "لعبة ورق الغولف",
    "Golf Invite": "دعوة الغولف",
    "Golf Game Invite": "دعوة لعبة الغولف",
    "Golf Rules": "قواعد الغولف",
    "Gin game": "لعبة جين",
    "Gin card game": "لعبة ورق جين",
    "Gin Rummy game": "لعبة جين رامي",
    "Gin Rummy card game": "لعبة ورق جين رامي",
    "Gin Rummy Invite": "دعوة جين رامي",
    "Gin Rummy Game Invite": "دعوة لعبة جين رامي",
    "Gin Rummy Rules": "قواعد جين رامي",
    "Crazy 8s game": "لعبة الثمانيات المجنونة",
    "Crazy 8s card game": "لعبة ورق الثمانيات المجنونة",
    "Crazy 8s Invite": "دعوة الثمانيات المجنونة",
    "Crazy 8s Game Invite": "دعوة لعبة الثمانيات المجنونة",
    # Rules-section exclamation titles (each named after its variant, not the wild rank —
    # matches the key text given, not a literal "Jacks!"/"Twos!"). Reuses the game-name
    # translations above; Mau-Mau/Switch/Pesten stay Latin same as their bare names.
    "Crazy 8s!": "الثمانيات المجنونة!",
    "Mau-Mau!": "Mau-Mau!",
    "Switch!": "Switch!",
    "Pesten!": "Pesten!",
    "Gin Rummy!": "جين رامي!",
    # Manual MVC captions, same "لنلعب"/"دورك في"/"فزت في"/"لقد فزت في"/"انضم إلى" shape
    # every prior game's caption batch used (AR4a/AR5/AR6/AR7/AR8/AR9/AR10/AR11). The
    # three generic/default fallbacks ("I won!"/"Joined the game!"/"Your turn!", each
    # noted in-code as effectively unreachable) get the same bare shape with no game name.
    "Let's Play Golf!": "لنلعب الغولف!",
    "Your turn in Golf!": "دورك في الغولف!",
    "I won in Golf!": "فزت في الغولف!",
    "You won in Golf!": "لقد فزت في الغولف!",
    "Joined Golf!": "انضم إلى الغولف!",
    "Last turn in Golf!": "الدور الأخير في الغولف!",
    "Let's Play Gin!": "لنلعب جين!",
    "Your turn in Gin!": "دورك في جين!",
    "I won in Gin!": "فزت في جين!",
    "Joined Gin!": "انضم إلى جين!",
    "I won!": "فزت!",
    "Joined the game!": "انضم إلى اللعبة!",
    "Your turn!": "دورك!",
    # Gin Rummy's two special win captions. "Knock"/"knocker" coin a fresh root (ط-ر-ق,
    # knock/tap) — no prior catalog precedent for Gin Rummy vocabulary. "Undercut" (the
    # opponent beats the knocker's own deadwood count) is rendered as "besting the
    # knocker" rather than a literal "cutting under", which doesn't carry the meaning in
    # Arabic. AR12b reuses this same طرق root for the in-game knock button/VoiceOver text.
    "I won by knock in Gin!": "فزت بالطرق في جين!",
    "You won by undercut in Gin!": "فزت بالتفوق على الطارق في جين!",
}

json.dump(E, open(__file__.replace("_build.py", "_entries.json"), "w", encoding="utf-8"), ensure_ascii=False, indent=2)
print(len(E), "keys")

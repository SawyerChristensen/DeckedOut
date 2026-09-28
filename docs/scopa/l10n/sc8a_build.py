"""Builds sc8a_entries.json (SC8a: caption keys + Voice Control names) for merge_strings.py.

The game name stays "Scopa" everywhere. The forms are Idiot I8a's (docs/idiot/l10n/i8a_entries.json) with the name swapped,
except where Scopa's grammar differs from Idiot's: fi Scopaa/Scopassa/Scopaan, tr Scopa'da/Scopa'ya, pl Scopę/Scopie/Scopy
(feminine -a noun; Idiot was masculine), fr/es/it/pt take the feminine article where the language has one (la Scopa).
"""
import json, os
HERE = os.path.dirname(os.path.abspath(__file__))
idiot = json.load(open(os.path.join(HERE, "../../idiot/l10n/i8a_entries.json"), encoding="utf-8"))
MAP = {"Let's Play Idiot!": "Let's Play Scopa!", "Your turn in Idiot!": "Your turn in Scopa!", "I won in Idiot!": "I won in Scopa!",
       "You won in Idiot!": "You won in Scopa!", "Joined Idiot!": "Joined Scopa!", "Idiot": "Scopa", "Idiot game": "Scopa game",
       "Idiot card game": "Scopa card game", "Idiot Invite": "Scopa Invite", "Idiot Game Invite": "Scopa Game Invite"}
# Per-language full replacements where a plain "Idiot" -> "Scopa" swap is wrong.
OVERRIDE = {
 "Let's Play Scopa!": {"es": "¡Juguemos a la Scopa!", "fi": "Pelataan Scopaa!", "fr": "Jouons à la Scopa !", "pl": "Zagrajmy w Scopę!"},
 "Your turn in Scopa!": {"fi": "Sinun vuorosi Scopassa!", "fr": "À vous de jouer à la Scopa !", "pl": "Twoja tura w Scopie!", "tr": "Scopa'da sıra sende!"},
 "I won in Scopa!": {"fi": "Voitin Scopassa!", "fr": "J'ai gagné à la Scopa !", "pl": "Wygrałem w Scopie!", "tr": "Scopa'da kazandım!"},
 "You won in Scopa!": {"fi": "Voitit Scopassa!", "fr": "Vous avez gagné à la Scopa !", "pl": "Wygrałeś w Scopie!", "tr": "Scopa'da sen kazandın!"},
 "Joined Scopa!": {"fi": "Liityit Scopaan!", "fr": "A rejoint la Scopa !", "pl": "Dołączono do Scopy!", "tr": "Scopa'ya katıldı!"},
 "Scopa game": {"fr": "Partie de Scopa", "pl": "Gra w Scopę"},
 "Scopa Invite": {"pl": "Zaproszenie do Scopy"},
 "Scopa Game Invite": {"fr": "Invitation à la Scopa", "pl": "Zaproszenie do gry w Scopę"},
}
E = {}
for old, new in MAP.items():
    src = idiot[old]
    locs = {}
    for lang, val in src["localizations"].items():
        locs[lang] = OVERRIDE.get(new, {}).get(lang, val.replace("Idiot", "Scopa"))
    entry = {"comment": src["comment"].replace("Idiot", "Scopa"), "localizations": locs}
    if src.get("manual"): entry["manual"] = True
    E[new] = entry
json.dump(E, open(os.path.join(HERE, "sc8a_entries.json"), "w", encoding="utf-8"), ensure_ascii=False, indent=2)
print(len(E), "keys")

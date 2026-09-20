"""Builds s8b_entries.json (S8b: Spades hand-results, scoreboard and transcript keys) for merge_strings.py.

Vocabulary is reused from S8a and the catalog: bid/trick words per language, `Nil`, `Team %lld`, `Your Team`, `Opponents`.
"Bags" (sandbags) is rendered as "overtricks" (the bridge/whist term) wherever the language has one.
"""
import json
L = ["da","de","de-CH","es","fi","fr","hi","it","ja","ko","nb","nl","pl","pt-BR","pt-PT","ru","sv","tr","vi","zh-Hans","zh-Hant"]
def row(*vals):
    assert len(vals) == 21, len(vals)
    return dict(zip(L, vals))

E = {}
def add(key, comment, vals):
    E[key] = {"comment": comment, "localizations": vals}

def each(fn):  # build a row from a per-language function
    return {l: fn(l) for l in L}

# "Nil" word per language (matches the merged `Nil` key)
NIL = dict(zip(L, ["Nul","Null","Null","Nulo","Nolla","Nul","शून्य","Zero","ニル","닐","Nul","Nul","Zero","Nulo","Nulo","Ноль","Noll","Sıfır","Không","零墩","零墩"]))
# Team / Your Team / Opponents words (match the merged keys)
TEAM = dict(zip(L, ["Hold","Team","Team","Equipo","Joukkue","Équipe","टीम","Squadra","チーム","팀","Lag","Team","Drużyna","Time","Equipa","Команда","Lag","Takım","Đội","队伍","隊伍"]))
YOURS = dict(zip(L, ["Dit hold","Dein Team","Dein Team","Tu equipo","Joukkueesi","Votre équipe","आपकी टीम","La tua squadra","あなたのチーム","내 팀","Ditt lag","Jouw team","Twoja drużyna","Seu time","A tua equipa","Ваша команда","Ditt lag","Takımın","Đội Của Bạn","你的队伍","你的隊伍"]))
OPPS = dict(zip(L, ["Modstandere","Gegner","Gegner","Oponentes","Vastustajat","Adversaires","प्रतिद्वंद्वी","Avversari","相手チーム","상대팀","Motstandere","Tegenstanders","Przeciwnicy","Oponentes","Oponentes","Соперники","Motståndare","Rakipler","Đối Thủ","对方","對方"]))
# Team words that already carry their own spacing rule (CJK glue the number to the word)
def team_n(l): return TEAM[l] + ("%lld" if l in ("ja","zh-Hans","zh-Hant") else " %lld")

add("%@ + Nil", "Spades score board: a team's tricks line when one partner also bid Nil. %@ is the tricks line, e.g. 3/5",
    each(lambda l: "%@ + " + NIL[l]))

add("%lld to %lld", "Spades win screen score line: the winning team's score, then the losing team's", row(
 "%lld mod %lld","%lld zu %lld","%lld zu %lld","%lld a %lld","%lld–%lld","%lld à %lld","%lld–%lld","%lld a %lld","%lld対%lld","%lld 대 %lld","%lld mot %lld","%lld tegen %lld","%lld do %lld","%lld a %lld","%lld a %lld","%lld : %lld","%lld mot %lld","%lld–%lld","%lld–%lld","%lld 比 %lld","%lld 比 %lld"))

add("%lld/%lld", "Spades score board: tricks a team has taken so far this hand over its team bid, e.g. 3/5",
    each(lambda l: "%lld/%lld"))

add("+%lld bags", "Spades hand results: overtricks that each score a point and go into the team's sandbag count. %lld is how many", row(
 "+%lld overstik","+%lld Überstiche","+%lld Überstiche","+%lld sobrebazas","+%lld ylimääräistä lyöntiä","+%lld plis en trop","+%lld अतिरिक्त चालें","+%lld prese in più","+%lldオーバートリック","+%lld 오버트릭","+%lld overstikk","+%lld overslagen","+%lld lew ponad","+%lld vazas extras","+%lld vazas extras","+%lld лишних взяток","+%lld överstick","+%lld fazla el","+%lld lượt dư","+%lld 超墩","+%lld 超墩"))

add("Bags: %lld", "Spades: how many sandbags a team is carrying", row(
 "Overstik: %lld","Überstiche: %lld","Überstiche: %lld","Sobrebazas: %lld","Ylilyönnit: %lld","Plis en trop : %lld","अतिरिक्त चालें: %lld","Prese in più: %lld","オーバートリック: %lld","오버트릭: %lld","Overstikk: %lld","Overslagen: %lld","Nadwyżka lew: %lld","Vazas extras: %lld","Vazas extras: %lld","Лишние взятки: %lld","Överstick: %lld","Fazla eller: %lld","Lượt dư: %lld","超墩: %lld","超墩: %lld"))

add("Bags reset, %@", "Spades hand results: ten sandbags were reached, which costs the team points. %@ is the signed penalty, e.g. -100", row(
 "Overstik nulstillet, %@","Überstiche zurückgesetzt, %@","Überstiche zurückgesetzt, %@","Sobrebazas reiniciadas, %@","Ylilyönnit nollattu, %@","Plis en trop remis à zéro, %@","अतिरिक्त चालें रीसेट, %@","Prese in più azzerate, %@","オーバートリックをリセット、%@","오버트릭 초기화, %@","Overstikk nullstilt, %@","Overslagen gereset, %@","Nadwyżka lew wyzerowana, %@","Vazas extras zeradas, %@","Vazas extras anuladas, %@","Лишние взятки сброшены, %@","Överstick nollställda, %@","Fazla eller sıfırlandı, %@","Đã đặt lại lượt dư, %@","超墩已清零，%@","超墩已清零，%@"))

add("Bid %lld · Took %lld", "Spades hand results: a team's bid and the tricks it took. First %lld is the team bid, second the tricks taken", row(
 "Bud %lld · Stik %lld","Gebot %lld · Stiche %lld","Gebot %lld · Stiche %lld","Puja %lld · Bazas %lld","Tarjous %lld · Lyöntejä %lld","Annonce %lld · Plis %lld","बोली %lld · चालें %lld","Dichiarazione %lld · Prese %lld","ビッド %lld · %lldトリック獲得","입찰 %lld · %lld트릭 획득","Bud %lld · Stikk %lld","Bod %lld · Slagen %lld","Odzywka %lld · Lewy %lld","Lance %lld · Vazas %lld","Lance %lld · Vazas %lld","Заказ %lld · Взяток %lld","Bud %lld · Stick %lld","Teklif %lld · El %lld","Cược %lld · Ăn %lld","叫牌 %lld · 得 %lld 墩","叫牌 %lld · 得 %lld 墩"))

add("Made %lld, %@", "Spades hand results: a team took at least as many tricks as it bid. First %lld is the team bid, second is the signed points, e.g. +50", row(
 "Bud %lld klaret, %@","Gebot %lld erfüllt, %@","Gebot %lld erfüllt, %@","Puja %lld cumplida, %@","Tarjous %lld täytetty, %@","Annonce %lld réussie, %@","बोली %lld पूरी हुई, %@","Dichiarazione %lld rispettata, %@","ビッド %lld 達成、%@","입찰 %lld 달성, %@","Bud %lld klart, %@","Bod %lld gehaald, %@","Odzywka %lld zrealizowana, %@","Lance %lld cumprido, %@","Lance %lld cumprido, %@","Заказ %lld выполнен, %@","Bud %lld klarat, %@","Teklif %lld tamamlandı, %@","Đạt cược %lld, %@","叫牌 %lld 达成，%@","叫牌 %lld 達成，%@"))

add("Set, %@", "Spades hand results: a team took fewer tricks than it bid. %@ is the signed points lost, e.g. -60", row(
 "Ikke klaret, %@","Verfehlt, %@","Verfehlt, %@","No cumplida, %@","Epäonnistui, %@","Chute, %@","विफल, %@","Fallita, %@","未達、%@","미달성, %@","Ikke klart, %@","Mislukt, %@","Nieudana, %@","Não cumprido, %@","Não cumprido, %@","Не выполнен, %@","Ej klarat, %@","Başarısız, %@","Thất bại, %@","未达成，%@","未達成，%@"))

add("Nil made, %@", "Spades hand results: a player who bid Nil took no tricks. %@ is the signed bonus, e.g. +100", row(
 "Nul klaret, %@","Null erfüllt, %@","Null erfüllt, %@","Nulo cumplido, %@","Nolla onnistui, %@","Nul réussi, %@","शून्य पूरा, %@","Zero rispettato, %@","ニル達成、%@","닐 달성, %@","Nul klart, %@","Nul gehaald, %@","Zero zrealizowane, %@","Nulo cumprido, %@","Nulo cumprido, %@","Ноль выполнен, %@","Noll klarad, %@","Sıfır tamamlandı, %@","Đạt Không, %@","零墩达成，%@","零墩達成，%@"))

add("Nil broken, %@", "Spades hand results: a player who bid Nil took a trick. %@ is the signed penalty, e.g. -100", row(
 "Nul brudt, %@","Null gebrochen, %@","Null gebrochen, %@","Nulo roto, %@","Nolla meni rikki, %@","Nul raté, %@","शून्य टूटा, %@","Zero fallito, %@","ニル失敗、%@","닐 실패, %@","Nul brutt, %@","Nul verbroken, %@","Zero niezrealizowane, %@","Nulo quebrado, %@","Nulo quebrado, %@","Ноль нарушен, %@","Noll bruten, %@","Sıfır bozuldu, %@","Không thất bại, %@","零墩失败，%@","零墩失敗，%@"))

add("Team %lld %lld · Team %lld %lld", "Spades transcript score line for a watcher. The first %lld is a team number, then its score, then the other team's number and score",
    each(lambda l: f"{team_n(l)} %lld · {team_n(l)} %lld"))

add("Your Team %lld · Opponents %lld", "Spades transcript score line. The first %lld is the viewer's team score, the second is the opponents' score",
    each(lambda l: f"{YOURS[l]} %lld · {OPPS[l]} %lld"))

json.dump(E, open(__file__.replace("_build.py", "_entries.json"), "w", encoding="utf-8"), ensure_ascii=False, indent=2)
print(len(E), "keys")

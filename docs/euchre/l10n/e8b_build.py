"""Builds e8b_entries.json (E8b: Euchre hand-results headlines and score-line/plate keys) for merge_strings.py.

Trump words come from E8a (da/nb/sv trumf, de Trumpf, es triunfo, fi valtti, fr atout, it briscola, ja 切り札, ko 으뜸패, nl troef,
pl atut, pt trunfo, ru козырь, tr koz, vi chủ bài, zh 将牌/將牌); "trick" words from Spades' `Current trick` key.
`Euchred!` has no equivalent outside English, so (like Spades' `Set`) it is rendered as the failed contract, and `March!` as "all five tricks".
"""
import json
L = ["da","de","de-CH","es","fi","fr","hi","it","ja","ko","nb","nl","pl","pt-BR","pt-PT","ru","sv","tr","vi","zh-Hans","zh-Hant"]
def row(*vals):
    assert len(vals) == 21, len(vals)
    return dict(zip(L, vals))

E = {}
def add(key, comment, vals):
    E[key] = {"comment": comment, "localizations": vals}

add("Euchred!", "Euchre hand results headline: the team that named trump took fewer than three tricks, so the defenders score", row(
 "Slået!","Geschlagen!","Geschlagen!","¡Fracasó!","Kaatui!","Chute !","मात!","Fallita!","失敗！","실패!","Slått!","Mislukt!","Porażka!","Fracassou!","Fracassou!","Провал!","Slagen!","Bozuldu!","Thất bại!","失败！","失敗！"))
add("March!", "Euchre hand results headline: the team that named trump took all five tricks, worth two points", row(
 "Alle fem stik!","Alle fünf Stiche!","Alle fünf Stiche!","¡Las cinco bazas!","Kaikki viisi!","Les cinq plis !","पाँचों चालें!","Tutte e cinque!","全5トリック！","5트릭 전승!","Alle fem stikk!","Alle vijf slagen!","Wszystkie pięć lew!","Todas as cinco vazas!","Todas as cinco vazas!","Все пять взяток!","Alla fem stick!","Beş el birden!","Cả năm lượt!","五墩全胜！","五墩全勝！"))
add("Alone march!", "Euchre hand results headline: a player who went alone took all five tricks, worth four points", row(
 "Alene: alle fem stik!","Allein: alle fünf Stiche!","Allein: alle fünf Stiche!","¡Solo, las cinco bazas!","Yksin: kaikki viisi!","Seul, les cinq plis !","अकेले: पाँचों चालें!","Da solo: tutte e cinque!","単独で全5トリック！","혼자 5트릭 전승!","Alene: alle fem stikk!","Alleen: alle vijf slagen!","Solo: wszystkie pięć lew!","Sozinho: todas as cinco vazas!","Sozinho: todas as cinco vazas!","Соло: все пять взяток!","Ensam: alla fem stick!","Tek başına beş el birden!","Một mình: cả năm lượt!","单打五墩全胜！","單打五墩全勝！"))
add("Made it", "Euchre hand results headline: the team that named trump took at least three tricks", row(
 "Klaret","Geschafft","Geschafft","Cumplido","Onnistui","Réussi","सफल","Riuscita","成功","성공","Klart","Gehaald","Udało się","Cumprido","Cumprido","Выполнено","Klarat","Başardı","Thành công","成功","成功"))
add("Tricks: %lld", "Euchre: how many tricks a team has won this hand (score plate and VoiceOver). %lld is the number", row(
 "Stik: %lld","Stiche: %lld","Stiche: %lld","Bazas: %lld","Lyönnit: %lld","Plis : %lld","चालें: %lld","Prese: %lld","トリック: %lld","트릭: %lld","Stikk: %lld","Slagen: %lld","Lewy: %lld","Vazas: %lld","Vazas: %lld","Взятки: %lld","Stick: %lld","El: %lld","Lượt: %lld","墩数: %lld","墩數: %lld"))
add("%lld of %lld", "Euchre VoiceOver: a team's score out of the points needed to win. First %lld is the score, second the target", {
 l: "%1$lld / %2$lld" if l in ("fr",) else "%1$lld of %2$lld" for l in L})
OF = ["af","von","von","de","/","sur","में से","su","/","/","av","van","z","de","de","из","av","/","trên","/","/"]
for l, w in zip(L, OF):
    E["%lld of %lld"]["localizations"][l] = ("%1$lld/%2$lld" if w == "/" else "%%1$lld %s %%2$lld" % w)
E["%lld of %lld"]["localizations"]["hi"] = "%2$lld में से %1$lld"
E["%lld of %lld"]["localizations"]["vi"] = "%1$lld trên %2$lld"

T = ["trumf","Trumpf","Trumpf","triunfo","valtti","atout","तुरुप","briscola","切り札","으뜸패","trumf","troef","atut","trunfo","trunfo","козырь","trumf","koz","chủ bài","将牌","將牌"]
add("Trump %@", "Euchre VoiceOver: the suit a seat named as trump. %@ is the suit", row(
 "Trumf: %@","Trumpf: %@","Trumpf: %@","Triunfo: %@","Valtti: %@","Atout : %@","तुरुप: %@","Briscola: %@","切り札: %@","으뜸패: %@","Trumf: %@","Troef: %@","Atut: %@","Trunfo: %@","Trunfo: %@","Козырь: %@","Trumf: %@","Koz: %@","Chủ bài: %@","将牌: %@","將牌: %@"))
add("Trump %@, alone", "Euchre VoiceOver: the suit a seat named as trump while going alone. %@ is the suit", row(
 "Trumf: %@, alene","Trumpf: %@, allein","Trumpf: %@, allein","Triunfo: %@, solo","Valtti: %@, yksin","Atout : %@, seul","तुरुप: %@, अकेले","Briscola: %@, da solo","切り札: %@、単独","으뜸패: %@, 혼자","Trumf: %@, alene","Troef: %@, alleen","Atut: %@, solo","Trunfo: %@, sozinho","Trunfo: %@, sozinho","Козырь: %@, соло","Trumf: %@, ensam","Koz: %@, tek başına","Chủ bài: %@, một mình","将牌: %@，单打","將牌: %@，單打"))

json.dump(E, open(__file__.replace("_build.py", "_entries.json"), "w", encoding="utf-8"), ensure_ascii=False, indent=2)
print(len(E), "keys")

"""Builds h8b_entries.json (H8b: Hearts hand-results and score-line keys) for merge_strings.py.

Reuses the game-name/`You` vocabulary from H8a and the catalog. "Low" is the lowest total at the table (the leader in Hearts).
"""
import json
L = ["da","de","de-CH","es","fi","fr","hi","it","ja","ko","nb","nl","pl","pt-BR","pt-PT","ru","sv","tr","vi","zh-Hans","zh-Hant"]
def row(*vals):
    assert len(vals) == 21, len(vals)
    return dict(zip(L, vals))

E = {}
def add(key, comment, vals):
    E[key] = {"comment": comment, "localizations": vals}

add("%@ shot the moon!", "Hearts hand results headline: one seat captured every penalty point. %@ is the seat name, e.g. You or Left Opponent", row(
 "%@ skød månen!","%@ hat den Mond geschossen!","%@ hat den Mond geschossen!","¡%@ disparó a la luna!","%@ ampui kuuhun!","%@ a décroché la lune !","%@ ने चाँद पर निशाना लगाया!","%@ ha sparato alla luna!","%@がムーンシュート！","%@님이 슈팅 더 문 성공!","%@ skjøt månen!","%@ schoot naar de maan!","Strzał w księżyc: %@!","%@ atirou na lua!","%@ atirou à lua!","%@ — выстрел в Луну!","%@ sköt månen!","%@ ayı vurdu!","%@ đã bắn trúng mặt trăng!","%@ 射月成功！","%@ 射月成功！"))

add("Everyone else +26", "Hearts hand results: the penalty every seat except the moon shooter receives", row(
 "Alle andre +26","Alle anderen +26","Alle anderen +26","Todos los demás +26","Kaikki muut +26","Tous les autres +26","बाकी सबको +26","Tutti gli altri +26","他の全員 +26","나머지 모두 +26","Alle andre +26","Alle anderen +26","Wszyscy inni +26","Todos os outros +26","Todos os outros +26","Остальные +26","Alla andra +26","Diğer herkes +26","Mọi người khác +26","其他所有人 +26","其他所有人 +26"))

add("%lld points", "Hearts hand results: the penalty points a seat captured in the hand, before any moon adjustment. %lld is how many / Hearts win screen score line when the player won: their final total", row(
 "%lld point","%lld Punkte","%lld Punkte","%lld puntos","%lld pistettä","%lld points","%lld अंक","%lld punti","%lld点","%lld점","%lld poeng","%lld punten","%lld pkt","%lld pontos","%lld pontos","Очки: %lld","%lld poäng","%lld puan","%lld điểm","%lld 分","%lld 分"))

add("Low %lld", "Hearts transcript score line for a watcher. The %lld is the lowest score at the table", row(
 "Lavest %lld","Niedrig %lld","Niedrig %lld","Mínimo %lld","Pienin %lld","Min. %lld","सबसे कम %lld","Minimo %lld","最低 %lld","최저 %lld","Lavest %lld","Laagste %lld","Najniższy %lld","Menor %lld","Menor %lld","Минимум %lld","Lägst %lld","En düşük %lld","Thấp nhất %lld","最低 %lld","最低 %lld"))

YOU = dict(zip(L, ["Du","Du","Du","Tú","Sinä","Toi","आप","Tu","あなた","나","Du","Jij","Ty","Você","Tu","Вы","Du","Sen","Bạn","你","你"]))
LOW = {l: E["Low %lld"]["localizations"][l] for l in L}
add("You %lld · Low %lld", "Hearts transcript score line. The first %lld is the viewer's total, the second is the lowest total at the table", {
 l: "%s %%1$lld · %s" % (YOU[l], LOW[l].replace("%lld", "%2$lld")) for l in L})

add("Points this hand: %lld", "Hearts VoiceOver: how many penalty points a seat has captured so far in the hand being played", row(
 "Point i denne hånd: %lld","Punkte in dieser Runde: %lld","Punkte in dieser Runde: %lld","Puntos en esta mano: %lld","Pisteet tällä kädellä: %lld","Points de la main : %lld","इस हाथ के अंक: %lld","Punti in questa mano: %lld","このハンドの点数: %lld","이번 핸드 점수: %lld","Poeng i denne runden: %lld","Punten in deze ronde: %lld","Punkty w tym rozdaniu: %lld","Pontos nesta mão: %lld","Pontos nesta mão: %lld","Очки в этой раздаче: %lld","Poäng i den här given: %lld","Bu elde puan: %lld","Điểm ván này: %lld","本局得分: %lld","本局得分: %lld"))

json.dump(E, open(__file__.replace("_build.py", "_entries.json"), "w", encoding="utf-8"), ensure_ascii=False, indent=2)
print(len(E), "keys")

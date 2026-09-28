"""Builds sc8b_entries.json (SC8b: Scopa game-term keys) for merge_strings.py.

The game name stays "Scopa" everywhere (SC8a), so the count-row label `Scopas` uses each language's plural of it (it `Scope`)
or plain `Scopa` where the plural would look odd (hi/ja/ko/ru/vi/zh). `Primiera` is the Italian term kept as a loanword in
Latin script and zh, transliterated in hi/ja/ko/ru. `Stock` reuses the catalog's `Draw pile` words. "Coins" follows the English
key (denari): each language's word for the coin suit, `Denari` in it, `Deniers` in fr, `Oros`/`Ouros` in es/pt (the same suit as
the diamond stand-in). `Seven of coins` is `Settebello` in it. No native-speaker review, same caveat as SC8a.
"""
import json
L = ["da","de","de-CH","es","fi","fr","hi","it","ja","ko","nb","nl","pl","pt-BR","pt-PT","ru","sv","tr","vi","zh-Hans","zh-Hant"]
def row(*vals):
    assert len(vals) == 21, len(vals)
    return dict(zip(L, vals))

E = {}
def add(key, comment, vals):
    E[key] = {"comment": comment, "localizations": vals}

add("Pick a card", "Scopa prompt shown on the player's turn before a hand card is raised", row(
 "Vælg et kort","Wähle eine Karte","Wähle eine Karte","Elige una carta","Valitse kortti","Choisissez une carte","एक कार्ड चुनें","Scegli una carta","カードを選んでください","카드를 선택하세요","Velg et kort","Kies een kaart","Wybierz kartę","Escolha uma carta","Escolha uma carta","Выберите карту","Välj ett kort","Bir kart seç","Chọn một lá bài","选择一张牌","選擇一張牌"))

add("No capture — it stays on the table", "Scopa hint shown when the raised card matches nothing on the table and will be left there", row(
 "Ingen fangst – kortet bliver liggende på bordet","Kein Fang – die Karte bleibt auf dem Tisch","Kein Fang – die Karte bleibt auf dem Tisch","Sin captura: la carta se queda en la mesa","Ei otetta – kortti jää pöydälle","Pas de prise : la carte reste sur la table","कोई कैप्चर नहीं — कार्ड मेज़ पर रहेगा","Nessuna presa: la carta resta sul tavolo","取れる札なし — 場に残ります","가져갈 카드 없음 — 테이블에 남습니다","Ingen fangst – kortet blir liggende på bordet","Niets te pakken – de kaart blijft op tafel liggen","Brak zbicia – karta zostaje na stole","Sem captura — a carta fica na mesa","Sem captura — a carta fica na mesa","Нет взятия — карта останется на столе","Ingen fångst – kortet ligger kvar på bordet","Alım yok — kart masada kalır","Không bắt được — lá bài ở lại trên bàn","无法吃牌——这张牌会留在桌上","無法吃牌——這張牌會留在桌上"))

add("Take the %lld", "Scopa hint shown when the raised card must capture a table card of the same value. %lld is that value", row(
 "Tag %lld","Nimm die %lld","Nimm die %lld","Toma el %lld","Ota %lld","Prenez le %lld","%lld वाला कार्ड लें","Prendi il %lld","%lldを取る","%lld 가져가기","Ta %lld","Pak de %lld","Weź %lld","Pegue o %lld","Apanhe o %lld","Возьмите %lld","Ta %lld","%lld olanı al","Lấy lá %lld","吃掉%lld","吃掉%lld"))

add("Take cards that add up to %lld", "Scopa hint shown when the raised card captures table cards that add up to its value. %lld is that value", row(
 "Tag kort, der giver %lld","Nimm Karten, die zusammen %lld ergeben","Nimm Karten, die zusammen %lld ergeben","Toma cartas que sumen %lld","Ota kortit, joiden summa on %lld","Prenez des cartes dont la somme fait %lld","जिन कार्डों का जोड़ %lld हो, उन्हें ले लें","Prendi carte che sommano %lld","合計が%lldになる札を取る","합이 %lld인 카드를 가져가세요","Ta kort som summerer seg til %lld","Pak kaarten die samen %lld zijn","Weź karty o sumie %lld","Pegue cartas que somem %lld","Apanhe cartas que somem %lld","Возьмите карты с суммой %lld","Ta kort som summerar till %lld","Toplamı %lld olan kartları al","Lấy các lá có tổng bằng %lld","吃掉总和为%lld的牌","吃掉總和為%lld的牌"))

add("Captured: %lld", "Scopa VoiceOver: how many cards a seat has captured this round", row(
 "Fanget: %lld","Genommen: %lld","Genommen: %lld","Capturadas: %lld","Otettu: %lld","Prises : %lld","जीते: %lld","Prese: %lld","獲得: %lld","획득: %lld","Fanget: %lld","Gepakt: %lld","Zebrane: %lld","Capturadas: %lld","Capturadas: %lld","Взято: %lld","Tagna: %lld","Alınan: %lld","Đã bắt: %lld","已吃: %lld","已吃: %lld"))

SCOPAS = ["Scopaer","Scopas","Scopas","Scopas","Scopat","Scopas","Scopa","Scope","Scopa","Scopa","Scopaer","Scopa's","Scopy","Scopas","Scopas","Scopa","Scopor","Scopalar","Scopa","Scopa","Scopa"]
add("Scopas: %lld", "Scopa VoiceOver: how many scopas (table sweeps) a seat has made this round", {
 l: ("%s : %%lld" if l == "fr" else "%s: %%lld") % w for l, w in zip(L, SCOPAS)})

add("Round %lld · First to %lld", "Scopa scoreboard caption. First %lld is the round number, second the score that wins the game", row(
 "Runde %1$lld · Først til %2$lld","Runde %1$lld · Ziel %2$lld","Runde %1$lld · Ziel %2$lld","Ronda %1$lld · Meta: %2$lld","Kierros %1$lld · Ensin %2$lld","Manche %1$lld · Premier à %2$lld","राउंड %1$lld · पहले %2$lld तक","Mano %1$lld · Primo a %2$lld","第%1$lld回戦 · %2$lld点先取","%1$lld라운드 · %2$lld점 선취","Runde %1$lld · Først til %2$lld","Ronde %1$lld · Eerste tot %2$lld","Runda %1$lld · Do %2$lld","Rodada %1$lld · Primeiro a %2$lld","Ronda %1$lld · Primeiro a %2$lld","Раунд %1$lld · До %2$lld","Runda %1$lld · Först till %2$lld","Tur %1$lld · İlk %2$lld","Ván %1$lld · Đến %2$lld điểm","第%1$lld轮 · 先到%2$lld分","第%1$lld輪 · 先到%2$lld分"))

add("Stock", "Scopa VoiceOver label for the face-down draw pile", row(
 "Trækbunke","Nachziehstapel","Nachziehstapel","Mazo de robo","Nostopakka","Pioche","ड्रॉ की गड्डी","Mazzo da pescare","山札","뽑을 패","Trekkbunke","Trekstapel","Stos do dobierania","Monte de compra","Monte de compra","Колода","Dragbunke","Çekme destesi","Chồng bài rút","抽牌堆","抽牌堆"))

add("Scopa!", "Scopa banner shown when a capture sweeps every card off the table", row(
 "Scopa!","Scopa!","Scopa!","Scopa!","Scopa!","Scopa !","Scopa!","Scopa!","Scopa!","Scopa!","Scopa!","Scopa!","Scopa!","Scopa!","Scopa!","Scopa!","Scopa!","Scopa!","Scopa!","Scopa!","Scopa!"))

add("Cards", "Scopa round results row: how many cards each team captured; the team with the most scores a point", row(
 "Kort","Karten","Karten","Cartas","Kortit","Cartes","कार्ड","Carte","カード","카드","Kort","Kaarten","Karty","Cartas","Cartas","Карты","Kort","Kartlar","Lá bài","牌数","牌數"))

add("Coins", "Scopa round results row: how many diamonds (coins) each team captured; the team with the most scores a point", row(
 "Mønter","Münzen","Münzen","Oros","Kolikot","Deniers","सिक्के","Denari","コイン","코인","Mynter","Munten","Monety","Ouros","Ouros","Монеты","Mynt","Sikkeler","Đồng xu","金币","金幣"))

add("Seven of coins", "Scopa round results row: which team captured the seven of diamonds, worth a point", row(
 "Syv af mønter","Münzen-Sieben","Münzen-Sieben","Siete de oros","Kolikoiden seiska","Sept de deniers","सिक्कों का सात","Settebello","コインの7","코인 7","Syv av mynter","Zeven van munten","Siódemka monet","Sete de ouros","Sete de ouros","Семёрка монет","Sju av mynt","Sikke yedilisi","Bảy đồng xu","金币七","金幣七"))

add("Primiera", "Scopa round results row: each team's primiera sum (best card of every suit); the highest scores a point", row(
 "Primiera","Primiera","Primiera","Primiera","Primiera","Primiera","प्रिमिएरा","Primiera","プリミエーラ","프리미에라","Primiera","Primiera","Primiera","Primiera","Primiera","Примьера","Primiera","Primiera","Primiera","Primiera","Primiera"))

add("Scopas", "Scopa round results row: how many times each team cleared the table, a point each", {l: w for l, w in zip(L, SCOPAS)})

json.dump(E, open(__file__.replace("_build.py", "_entries.json"), "w", encoding="utf-8"), ensure_ascii=False, indent=2)
print(len(E), "keys")

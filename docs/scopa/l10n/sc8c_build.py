"""Builds sc8c_entries.json (SC8c: Scopa rules-page keys from RulesView.swift) for merge_strings.py.

Vocabulary is reused from SC8a/SC8b (card, hand, the loanwords "Scopa"/"Primiera"/"Coins"), Idiot/Euchre/Spades' rules-title
shape (`<game> Rules`), and the catalog's existing `Scoring` key (already translated; only the four page BODIES are new
here). The game name "Scopa" stays untranslated everywhere, as in SC8a/SC8b. "Primiera" stays a loanword (transliterated
in hi/ja/ko/ru, as SC8b already established); "coins"/"diamonds" reuse SC8b's `Coins` wording per language.
"""
import json
L = ["da","de","de-CH","es","fi","fr","hi","it","ja","ko","nb","nl","pl","pt-BR","pt-PT","ru","sv","tr","vi","zh-Hans","zh-Hant"]
def row(*vals):
    assert len(vals) == 21, len(vals)
    return dict(zip(L, vals))

E = {}
def add(key, comment, vals):
    E[key] = {"comment": comment, "localizations": vals}

def swiss(s):  # de-CH writes ss for ß
    return s.replace("ß", "ss")

def by20(*v):  # de-CH shares the de value
    assert len(v) == 20, len(v)
    v = list(v)
    v.insert(2, v[1])
    return row(*v)

add("Scopa Rules", "Rules screen title for Scopa", by20(
 "Scopa-regler","Scopa-Regeln","Reglas de la Scopa","Scopan säännöt","Règles de la Scopa","Scopa के नियम","Regole della Scopa","Scopaのルール","Scopa 규칙","Scopa-regler","Spelregels Scopa","Zasady Scopy","Regras do Scopa","Regras do Scopa","Правила Scopa","Regler för Scopa","Scopa Kuralları","Luật Chơi Scopa","Scopa 规则","Scopa 規則"))

DEAL = "Everyone gets 3 cards and 4 cards go face-up on the table. Cards are dealt again, 3 at a time, until the deck runs out. Aces are 1, and the jack, queen and king are 8, 9 and 10."
add(DEAL, "Scopa rules page: the deal (3 to hand, 4 to the table, redealt 3 at a time) and card values", by20(
 "Alle får 3 kort, og 4 kort lægges med billedsiden op på bordet. Der deles igen, 3 kort ad gangen, indtil kortene slipper op. Es er 1, og knægt, dame og konge er 8, 9 og 10.",
 "Alle bekommen 3 Karten, und 4 Karten kommen offen auf den Tisch. Es wird erneut ausgeteilt, jeweils 3 Karten, bis der Stapel leer ist. Ass zählt 1, Bube, Dame und König zählen 8, 9 und 10.",
 "Todos reciben 3 cartas y 4 cartas van boca arriba a la mesa. Se reparte de nuevo, 3 cartas a la vez, hasta que se acabe la baraja. El as vale 1, y la sota, el caballo y el rey valen 8, 9 y 10.",
 "Jokainen saa 3 korttia, ja 4 korttia asetetaan kuvapuoli ylöspäin pöydälle. Kortteja jaetaan uudestaan, 3 kerrallaan, kunnes pakka loppuu. Ässä on 1, ja sotamies, kuningatar ja kuningas ovat 8, 9 ja 10.",
 "Chacun reçoit 3 cartes et 4 cartes sont posées face visible sur la table. On redistribue ensuite, 3 cartes à la fois, jusqu'à épuisement du paquet. L'as vaut 1, et le valet, la dame et le roi valent 8, 9 et 10.",
 "सभी को 3 कार्ड मिलते हैं और मेज़ पर 4 कार्ड सीधे रखे जाते हैं। डेक खत्म होने तक बार-बार 3-3 कार्ड बांटे जाते हैं। इक्का 1 का होता है, और गुलाम, रानी और राजा 8, 9 और 10 के होते हैं।",
 "Ognuno riceve 3 carte e 4 carte vengono messe scoperte sul tavolo. Si continua a distribuire, 3 carte alla volta, finché il mazzo non finisce. L'asso vale 1, e fante, cavallo e re valgono 8, 9 e 10.",
 "各プレイヤーに3枚配られ、さらに4枚が表向きでテーブルに置かれます。山札がなくなるまで3枚ずつ配り直します。エースは1、ジャック、クイーン、キングは8、9、10として数えます。",
 "각 플레이어에게 3장씩 나눠지고, 테이블에는 4장이 앞면으로 놓입니다. 덱이 다 떨어질 때까지 3장씩 다시 나눠줍니다. 에이스는 1, 잭·퀸·킹은 각각 8, 9, 10입니다.",
 "Alle får 3 kort, og 4 kort legges med bildesiden opp på bordet. Det deles på nytt, 3 kort om gangen, til kortstokken tar slutt. Ess er 1, og knekt, dame og konge er 8, 9 og 10.",
 "Iedereen krijgt 3 kaarten en 4 kaarten gaan open op tafel. Er wordt opnieuw gedeeld, 3 kaarten per keer, tot de stapel leeg is. Aas is 1, en boer, vrouw en koning zijn 8, 9 en 10.",
 "Każdy dostaje 3 karty, a 4 karty kładzie się odkryte na stole. Rozdaje się ponownie, po 3 karty, aż talia się skończy. As jest wart 1, a walet, dama i król są warte 8, 9 i 10.",
 "Todos recebem 3 cartas e 4 cartas vão viradas para cima na mesa. As cartas são distribuídas de novo, 3 por vez, até o baralho acabar. O ás vale 1, e o valete, a dama e o rei valem 8, 9 e 10.",
 "Todos recebem 3 cartas e 4 cartas vão viradas para cima na mesa. As cartas são distribuídas de novo, 3 de cada vez, até o baralho acabar. O ás vale 1, e o valete, a dama e o rei valem 8, 9 e 10.",
 "Каждому раздают по 3 карты, и 4 карты кладут открытыми на стол. Затем сдают снова, по 3 карты, пока колода не закончится. Туз стоит 1, а валет, дама и король — 8, 9 и 10.",
 "Alla får 3 kort, och 4 kort läggs med framsidan upp på bordet. Det delas igen, 3 kort i taget, tills leken tar slut. Ess är 1, och knekt, dam och kung är 8, 9 och 10.",
 "Herkese 3 kart verilir ve masaya açık 4 kart konur. Deste bitene kadar 3'er kart olacak şekilde tekrar dağıtılır. As 1 değerindedir, vale, kız ve papaz ise 8, 9 ve 10 değerindedir.",
 "Mọi người nhận 3 lá, và 4 lá được đặt ngửa trên bàn. Bài được chia lại, mỗi lần 3 lá, cho đến khi hết bộ bài. Lá Át tính là 1, còn Bồi, Đầm và Già tính là 8, 9 và 10.",
 "每人发 3 张牌，桌上亮出 4 张牌。之后每次再发 3 张，直到牌堆用完。A 算 1 点，J、Q、K 分别算 8、9、10 点。",
 "每人發 3 張牌，桌上亮出 4 張牌。之後每次再發 3 張，直到牌堆用完。A 算 1 點，J、Q、K 分別算 8、9、10 點。"))

PLAY = "Play one card. If a table card has the same value, you must take it. Otherwise you may take any cards that add up to your card's value. If you can't take anything, your card stays on the table."
add(PLAY, "Scopa rules page: matching capture, sum capture, otherwise trail", by20(
 "Spil et kort. Har et kort på bordet samme værdi, skal du tage det. Ellers kan du tage kort, der lagt sammen giver dit korts værdi. Kan du ikke tage noget, bliver dit kort liggende på bordet.",
 "Spiele eine Karte. Hat eine Tischkarte den gleichen Wert, musst du sie nehmen. Sonst darfst du Karten nehmen, die zusammen den Wert deiner Karte ergeben. Kannst du nichts nehmen, bleibt deine Karte liegen.",
 "Juega una carta. Si una carta de la mesa tiene el mismo valor, debes tomarla. Si no, puedes tomar cartas que sumen el valor de tu carta. Si no puedes tomar nada, tu carta se queda en la mesa.",
 "Pelaa yksi kortti. Jos pöydällä on samanarvoinen kortti, sinun on otettava se. Muuten voit ottaa kortteja, joiden summa vastaa korttisi arvoa. Jos et voi ottaa mitään, korttisi jää pöydälle.",
 "Jouez une carte. Si une carte de la table a la même valeur, vous devez la prendre. Sinon, vous pouvez prendre des cartes dont la somme égale la valeur de votre carte. Si vous ne pouvez rien prendre, votre carte reste sur la table.",
 "एक कार्ड चलें। अगर मेज़ पर किसी कार्ड की वैल्यू बराबर है, तो आपको उसे लेना ही होगा। नहीं तो आप ऐसे कार्ड ले सकते हैं जिनका जोड़ आपके कार्ड की वैल्यू के बराबर हो। कुछ न ले सकें तो आपका कार्ड मेज़ पर ही रह जाता है।",
 "Gioca una carta. Se una carta sul tavolo ha lo stesso valore, devi prenderla. Altrimenti puoi prendere carte che, insieme, valgono quanto la tua. Se non puoi prendere nulla, la tua carta resta sul tavolo.",
 "カードを1枚出します。テーブルに同じ値のカードがあれば、必ず取らなければなりません。なければ、合計が自分のカードの値になる組み合わせを取れます。何も取れなければ、そのカードはテーブルに残ります。",
 "카드 한 장을 냅니다. 테이블에 같은 숫자의 카드가 있으면 반드시 가져와야 합니다. 없으면 합이 낸 카드의 숫자와 같아지는 카드들을 가져올 수 있습니다. 아무것도 가져올 수 없으면 카드는 테이블에 남습니다.",
 "Spill ett kort. Har et kort på bordet samme verdi, må du ta det. Ellers kan du ta kort som sammen gir verdien til kortet ditt. Kan du ikke ta noe, blir kortet liggende på bordet.",
 "Speel één kaart. Heeft een tafelkaart dezelfde waarde, dan moet je die pakken. Anders mag je kaarten pakken die samen de waarde van jouw kaart vormen. Kun je niets pakken, dan blijft je kaart op tafel liggen.",
 "Zagraj jedną kartę. Jeśli karta na stole ma tę samą wartość, musisz ją zabrać. W innym razie możesz zabrać karty, których suma równa się wartości twojej karty. Jeśli nie możesz nic zabrać, twoja karta zostaje na stole.",
 "Jogue uma carta. Se uma carta da mesa tiver o mesmo valor, você deve pegá-la. Senão, você pode pegar cartas cuja soma seja igual ao valor da sua carta. Se não puder pegar nada, sua carta fica na mesa.",
 "Joga uma carta. Se uma carta da mesa tiver o mesmo valor, tens de a apanhar. Caso contrário, podes apanhar cartas cuja soma seja igual ao valor da tua carta. Se não puderes apanhar nada, a tua carta fica na mesa.",
 "Сыграйте одну карту. Если на столе есть карта такого же достоинства, вы обязаны её взять. Иначе можно взять карты, сумма которых равна достоинству вашей карты. Если взять нечего, ваша карта остаётся на столе.",
 "Spela ett kort. Har ett kort på bordet samma valör, måste du ta det. Annars får du ta kort som tillsammans ger valören på ditt kort. Kan du inte ta något, ligger kortet kvar på bordet.",
 "Bir kart oyna. Masada aynı değerde bir kart varsa onu almak zorundasın. Yoksa, toplamı kartının değerine eşit olan kartları alabilirsin. Hiçbir şey alamıyorsan kartın masada kalır.",
 "Đánh một lá. Nếu một lá trên bàn có cùng giá trị, bạn phải lấy nó. Nếu không, bạn có thể lấy các lá cộng lại bằng giá trị lá của bạn. Nếu không lấy được gì, lá bài của bạn nằm lại trên bàn.",
 "打出一张牌。如果桌上有点数相同的牌，你必须拿走它。否则可以拿走点数总和等于你这张牌点数的牌。如果什么都拿不了，你的牌就留在桌上。",
 "打出一張牌。如果桌上有點數相同的牌，你必須拿走它。否則可以拿走點數總和等於你這張牌點數的牌。如果什麼都拿不了，你的牌就留在桌上。"))

SCOPA_PAGE = "Taking every card on the table is a scopa and scores 1 point, except on the last play of the round. Whoever captured last takes the leftover cards."
add(SCOPA_PAGE, "Scopa rules page: clearing the table scores a scopa, except on the round's last play; leftover cards go to the last capturer", by20(
 "At tage alle kortene på bordet er en scopa og giver 1 point, undtagen ved rundens sidste træk. Den, der senest tog kort, får resten af bordet.",
 "Nimmst du alle Karten vom Tisch, ist das eine Scopa und zählt 1 Punkt – außer beim letzten Zug der Runde. Wer zuletzt genommen hat, bekommt die restlichen Karten.",
 "Tomar todas las cartas de la mesa es una scopa y vale 1 punto, salvo en la última jugada de la ronda. Quien capturó por última vez se lleva las cartas que quedan.",
 "Kaikkien pöydän korttien ottaminen on scopa ja se antaa 1 pisteen, paitsi kierroksen viimeisellä pelivuorolla. Viimeksi ottanut pelaaja saa jäljelle jääneet kortit.",
 "Prendre toutes les cartes de la table est une scopa et vaut 1 point, sauf lors du dernier coup de la manche. Celui qui a capturé en dernier récupère les cartes restantes.",
 "मेज़ के सभी कार्ड ले लेना scopa कहलाता है और 1 अंक देता है, सिवाय राउंड की आख़िरी बारी के। जिसने सबसे आख़िर में कार्ड लिए हों, उसे बाकी बचे कार्ड मिल जाते हैं।",
 "Prendere tutte le carte dal tavolo è una scopa e vale 1 punto, tranne all'ultima giocata del round. Chi ha catturato per ultimo prende le carte rimaste.",
 "テーブルのカードをすべて取るとスコーパとなり1点になりますが、ラウンドの最後のプレイでは例外です。最後に取った人がテーブルに残ったカードを取ります。",
 "테이블의 카드를 모두 가져오면 스코파가 되어 1점을 얻지만, 라운드의 마지막 차례에는 예외입니다. 마지막으로 카드를 가져온 사람이 남은 카드를 모두 가져갑니다.",
 "Å ta alle kortene på bordet er en scopa og gir 1 poeng, unntatt på rundens siste trekk. Den som tok kort sist, får kortene som er igjen.",
 "Alle kaarten van tafel pakken is een scopa en telt voor 1 punt, behalve bij de laatste beurt van de ronde. Wie het laatst heeft gepakt, krijgt de overgebleven kaarten.",
 "Zebranie wszystkich kart ze stołu to scopa i daje 1 punkt, z wyjątkiem ostatniego zagrania w rundzie. Kto zebrał karty jako ostatni, dostaje karty, które zostały na stole.",
 "Pegar todas as cartas da mesa é uma scopa e vale 1 ponto, exceto na última jogada da rodada. Quem capturou por último fica com as cartas restantes.",
 "Apanhar todas as cartas da mesa é uma scopa e vale 1 ponto, exceto na última jogada da ronda. Quem capturou por último fica com as cartas restantes.",
 "Взять все карты со стола — это скопа, за неё дают 1 очко, кроме последнего хода раунда. Оставшиеся карты забирает тот, кто брал последним.",
 "Att ta alla korten på bordet är en scopa och ger 1 poäng, förutom vid rundans sista drag. Den som tog kort sist får de kort som blir kvar.",
 "Masadaki tüm kartları almak scopa'dır ve 1 puan verir, turun son hamlesi hariç. Son alan kişi masada kalan kartları alır.",
 "Lấy hết các lá trên bàn là một scopa và được 1 điểm, trừ lượt đánh cuối cùng của vòng. Người bắt bài lần cuối sẽ nhận các lá còn sót lại trên bàn.",
 "拿走桌上所有的牌算一次 scopa，得 1 分，但本轮最后一次出牌不算。最后拿牌的人会拿走桌上剩下的牌。",
 "拿走桌上所有的牌算一次 scopa，得 1 分，但本輪最後一次出牌不算。最後拿牌的人會拿走桌上剩下的牌。"))

SCORING = "After each round score 1 point each for the most cards, the most diamonds (coins), the 7 of diamonds, and the best primiera (highest cards across all four suits), plus each scopa. First to 11 wins. With 4 players you play in teams of two."
add(SCORING, "Scopa rules page: the four round-end points (cards, coins, settebello, primiera) plus scopas, win condition, 4p teams", by20(
 "Efter hver runde gives 1 point hver for flest kort, flest ruder (mønter), 7 ruder og bedste primiera (højeste kort i alle fire farver), plus 1 for hver scopa. Først til 11 vinder. Med 4 spillere spiller du i par.",
 "Nach jeder Runde gibt es je 1 Punkt für die meisten Karten, die meisten Karos (Münzen), die 7 Karo und die beste Primiera (höchste Karten in allen vier Farben), plus 1 pro Scopa. Wer als Erster 11 Punkte hat, gewinnt. Mit 4 Spielern spielt man zu zweit im Team.",
 "Al final de cada ronda se da 1 punto por tener más cartas, más oros (monedas), el 7 de oros y la mejor primiera (las cartas más altas de los cuatro palos), además de 1 por cada scopa. Gana quien llegue primero a 11. Con 4 jugadores se juega por parejas.",
 "Kunkin kierroksen jälkeen annetaan 1 piste eniten kortteja saaneelle, eniten ruutuja (kolikoita) saaneelle, ruutuseiskan saaneelle ja parhaan primieran (korkeimmat kortit kaikissa neljässä maassa) saaneelle, sekä 1 piste per scopa. Ensimmäinen 11 pisteeseen voittaa. Neljän pelaajan peleissä pelataan pareittain.",
 "Après chaque manche, 1 point est attribué pour le plus de cartes, le plus de carreaux (deniers), le 7 de carreau et la meilleure primera (les cartes les plus hautes dans les quatre couleurs), plus 1 par scopa. Le premier à 11 points gagne. À 4 joueurs, on joue en équipes de deux.",
 "हर राउंड के बाद सबसे ज़्यादा कार्ड, सबसे ज़्यादा ईंट (सिक्के), 7 ईंट, और सबसे अच्छी primiera (सभी चार सूट में सबसे ऊँचे कार्ड) के लिए 1-1 अंक मिलता है, साथ ही हर scopa के लिए 1 अंक। पहले 11 अंक तक पहुँचने वाला जीतता है। 4 खिलाड़ियों में जोड़ी बनाकर खेला जाता है।",
 "Dopo ogni round si dà 1 punto ciascuno per più carte, più denari, il 7 di denari e la primiera migliore (le carte più alte in tutti e quattro i semi), più 1 per ogni scopa. Vince chi arriva primo a 11. Con 4 giocatori si gioca in coppie.",
 "各ラウンドの終わりに、カード枚数最多、ダイヤ（コイン）最多、ダイヤの7、そして最高のプリメーラ（4スートすべての最高カード）にそれぞれ1点、さらにスコーパごとに1点が入ります。先に11点に達したら勝利です。4人プレイではペアを組んで対戦します。",
 "각 라운드가 끝나면 카드 최다, 다이아(코인) 최다, 다이아 7, 그리고 최고의 프리메라(네 무늬 모두에서 가장 높은 카드)에 각각 1점씩, 그리고 스코파마다 1점이 주어집니다. 먼저 11점에 도달하면 승리합니다. 4명일 때는 두 명씩 팀을 이뤄 플레이합니다.",
 "Etter hver runde gis 1 poeng hver for flest kort, flest ruter (mynter), 7 ruter og beste primiera (høyeste kort i alle fire fargene), pluss 1 per scopa. Først til 11 vinner. Med 4 spillere spiller du i lag på to.",
 "Na elke ronde krijg je 1 punt voor de meeste kaarten, de meeste ruiten (munten), de 7 ruiten en de beste primiera (de hoogste kaarten in alle vier de kleuren), plus 1 per scopa. Wie eerst 11 punten heeft, wint. Met 4 spelers speel je in teams van twee.",
 "Po każdej rundzie przyznaje się 1 punkt za najwięcej kart, najwięcej kar (monet), 7 kar i najlepszą primierę (najwyższe karty we wszystkich czterech kolorach), plus 1 za każdą scopę. Wygrywa ten, kto pierwszy zdobędzie 11 punktów. Przy 4 graczach gra się w parach.",
 "Depois de cada rodada, dá-se 1 ponto por ter mais cartas, mais ouros (moedas), o 7 de ouros e a melhor primiera (as cartas mais altas nos quatro naipes), mais 1 por cada scopa. Vence quem chegar primeiro a 11. Com 4 jogadores, joga-se em duplas.",
 "Depois de cada ronda, dá-se 1 ponto por ter mais cartas, mais ouros (moedas), o 7 de ouros e a melhor primiera (as cartas mais altas nos quatro naipes), mais 1 por cada scopa. Vence quem chegar primeiro a 11. Com 4 jogadores, joga-se em duplas.",
 "После каждого раунда даётся по 1 очку за больше всего карт, больше всего бубен (монет), 7 бубен и лучшую примьеру (старшие карты во всех четырёх мастях), плюс 1 очко за каждую скопу. Первый, кто набрал 11 очков, побеждает. При 4 игроках играют парами.",
 "Efter varje runda ges 1 poäng var för flest kort, flest rutor (mynt), 7 rutor och bästa primiera (högsta korten i alla fyra färger), plus 1 per scopa. Först till 11 vinner. Med 4 spelare spelar man i par.",
 "Her turdan sonra en çok kart, en çok karo (para), karo 7 ve en iyi primiera (dört türde de en yüksek kartlar) için 1'er puan, ayrıca her scopa için 1 puan verilir. İlk 11 puana ulaşan kazanır. 4 oyuncuyla ikili takımlar halinde oynanır.",
 "Sau mỗi vòng, mỗi người được 1 điểm cho việc có nhiều lá nhất, nhiều lá Rô (tiền xu) nhất, lá 7 Rô, và bộ primiera tốt nhất (lá cao nhất ở cả bốn chất), cộng thêm 1 điểm cho mỗi scopa. Ai đạt 11 điểm trước sẽ thắng. Chơi 4 người thì chia thành hai đội.",
 "每轮结束后，牌数最多、方块（钱币）最多、方块 7、以及最佳 primiera（四种花色中最高的牌）各得 1 分，另外每次 scopa 得 1 分。先达到 11 分者获胜。4 人时分两队对战。",
 "每輪結束後，牌數最多、方塊（錢幣）最多、方塊 7、以及最佳 primiera（四種花色中最高的牌）各得 1 分，另外每次 scopa 得 1 分。先達到 11 分者獲勝。4 人時分兩隊對戰。"))

# de-CH: ss instead of ß everywhere
for e in E.values():
    e["localizations"]["de-CH"] = swiss(e["localizations"]["de-CH"])

json.dump(E, open(__file__.replace("_build.py", "_entries.json"), "w", encoding="utf-8"), ensure_ascii=False, indent=2)
print(len(E), "keys")

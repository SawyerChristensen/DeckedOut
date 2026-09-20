"""Builds t7g_entries.json (T7g: the 4 Cribbage rules-page descriptions from RulesView.swift) for merge_strings.py.

Vocabulary is reused from T7b-e: crib/starter/dealer/count/Go/fifteens/runs/Nobs words per language, and the
`The Deal`/`The Play`/`The Show`/`How to Win` page titles already in the catalog.
"""
import json
L = ["da","de","de-CH","es","fi","fr","hi","it","ja","ko","nb","nl","pl","pt-BR","pt-PT","ru","sv","tr","vi","zh-Hans","zh-Hant"]
def row(*vals):
    assert len(vals) == 21, len(vals)
    return dict(zip(L, vals))

E = {}
def add(key, comment, vals):
    E[key] = {"comment": comment, "localizations": vals}

DEAL = "Each player is dealt 6 cards (5 with 3 or 4 players) and discards to the crib, a bonus hand for the dealer. A starter card is then cut. If it's a Jack, the dealer scores 2."
add(DEAL, "Cribbage rules page: the deal, discarding to the crib, and the starter card", row(
 "Hver spiller får 6 kort (5 ved 3 eller 4 spillere) og lægger kort i Crib, en bonushånd til giveren. Derefter vendes et startkort. Er det en knægt, får giveren 2 point.",
 "Jeder Spieler erhält 6 Karten (5 bei 3 oder 4 Spielern) und legt Karten in den Crib, eine Bonushand für den Geber. Danach wird eine Startkarte abgehoben. Ist es ein Bube, erhält der Geber 2 Punkte.",
 "Jeder Spieler erhält 6 Karten (5 bei 3 oder 4 Spielern) und legt Karten in den Crib, eine Bonushand für den Geber. Danach wird eine Startkarte abgehoben. Ist es ein Bube, erhält der Geber 2 Punkte.",
 "A cada jugador se le reparten 6 cartas (5 con 3 o 4 jugadores) y descarta en el Crib, una mano extra para el repartidor. Después se corta una carta inicial. Si es una jota, el repartidor suma 2 puntos.",
 "Jokaiselle pelaajalle jaetaan 6 korttia (5, jos pelaajia on 3 tai 4), ja jokainen heittää kortteja Cribiin, jakajan bonuskäteen. Sitten nostetaan aloituskortti. Jos se on jätkä, jakaja saa 2 pistettä.",
 "Chaque joueur reçoit 6 cartes (5 à 3 ou 4 joueurs) et en écarte dans le Crib, une main bonus pour le donneur. Une carte de départ est ensuite coupée. Si c'est un valet, le donneur marque 2 points.",
 "हर खिलाड़ी को 6 पत्ते बाँटे जाते हैं (3 या 4 खिलाड़ियों के साथ 5) और वे डीलर के बोनस हाथ, किट्टी, में पत्ते डालते हैं। फिर एक शुरुआती पत्ता उठाया जाता है। अगर वह गुलाम है, तो डीलर को 2 अंक मिलते हैं।",
 "A ciascun giocatore vengono distribuite 6 carte (5 con 3 o 4 giocatori) e ognuno scarta nel Crib, una mano bonus per il mazziere. Poi si alza una carta di partenza. Se è un fante, il mazziere fa 2 punti.",
 "各プレイヤーに6枚(3～4人の場合は5枚)が配られ、親のボーナス手札に札を捨てます。その後、スタート札をめくります。それがジャックなら、親が2点を獲得します。",
 "각 플레이어에게 카드 6장(3~4명이면 5장)이 나눠지고, 딜러의 보너스 패에 카드를 버립니다. 그다음 시작 카드를 뒤집습니다. 잭이 나오면 딜러가 2점을 얻습니다.",
 "Hver spiller får 6 kort (5 ved 3 eller 4 spillere) og legger kort i Crib, en bonushånd til giveren. Deretter snus et startkort. Er det en knekt, får giveren 2 poeng.",
 "Elke speler krijgt 6 kaarten (5 bij 3 of 4 spelers) en legt kaarten af in de Crib, een bonushand voor de gever. Daarna wordt een startkaart afgenomen. Is dat een boer, dan scoort de gever 2 punten.",
 "Każdy gracz dostaje 6 kart (5 przy 3 lub 4 graczach) i odkłada karty do Cribu, dodatkowej ręki rozdającego. Następnie odkrywana jest karta startowa. Jeśli to walet, rozdający zdobywa 2 punkty.",
 "Cada jogador recebe 6 cartas (5 com 3 ou 4 jogadores) e descarta no Crib, uma mão extra para quem distribui. Depois é cortada uma carta inicial. Se for um valete, quem distribui marca 2 pontos.",
 "Cada jogador recebe 6 cartas (5 com 3 ou 4 jogadores) e descarta para o Crib, uma mão extra para quem distribui. Depois é cortada uma carta inicial. Se for um valete, quem distribui marca 2 pontos.",
 "Каждому игроку раздают по 6 карт (по 5 при 3 или 4 игроках), и каждый сбрасывает карты в прикуп — дополнительную руку сдающего. Затем снимается стартовая карта. Если это валет, сдающий получает 2 очка.",
 "Varje spelare får 6 kort (5 vid 3 eller 4 spelare) och lägger kort i Crib, en bonushand för kortgivaren. Sedan cutas ett startkort. Är det en knekt får kortgivaren 2 poäng.",
 "Her oyuncuya 6 kart dağıtılır (3 veya 4 oyuncuyla 5) ve kartlar kağıt dağıtanın ek eli olan Crib'e atılır. Ardından bir başlangıç kartı açılır. Vale gelirse kağıt dağıtan 2 puan alır.",
 "Mỗi người chơi được chia 6 lá (5 lá nếu có 3 hoặc 4 người) và bỏ bài vào Bài Thưởng, một bộ bài cộng thêm cho người chia bài. Sau đó lật một lá bài khởi đầu. Nếu đó là Bồi, người chia bài được 2 điểm.",
 "每位玩家发 6 张牌(3 或 4 人时发 5 张),并将牌弃入庄家的奖励手牌。随后翻出一张起始牌。如果是 J,庄家得 2 分。",
 "每位玩家發 6 張牌(3 或 4 人時發 5 張),並將牌棄入莊家的獎勵手牌。隨後翻出一張起始牌。如果是 J,莊家得 2 分。"))

PLAY = "Take turns playing cards without letting the count go over 31. Score 2 for making 15 or 31, plus points for pairs and runs. If you can't play, it's a Go and the last player to play scores 1."
add(PLAY, "Cribbage rules page: pegging, the running count to 31, scoring while playing, and Go", row(
 "Skiftes til at spille kort uden at lade optællingen komme over 31. Du får 2 point for at nå 15 eller 31, plus point for par og stiger. Kan du ikke spille, er det Pas, og den sidste, der spillede, får 1 point.",
 "Spielt abwechselnd Karten, ohne dass der Zählstand über 31 geht. Für 15 oder 31 gibt es 2 Punkte, dazu Punkte für Paare und Straßen. Wer nicht spielen kann, sagt Passen, und der Spieler, der zuletzt gespielt hat, erhält 1 Punkt.",
 "Spielt abwechselnd Karten, ohne dass der Zählstand über 31 geht. Für 15 oder 31 gibt es 2 Punkte, dazu Punkte für Paare und Straßen. Wer nicht spielen kann, sagt Passen, und der Spieler, der zuletzt gespielt hat, erhält 1 Punkt.",
 "Por turnos, jugad cartas sin que la cuenta pase de 31. Sumas 2 puntos por llegar a 15 o 31, más puntos por parejas y escaleras. Si no puedes jugar, dices Paso y el último jugador que jugó suma 1 punto.",
 "Pelatkaa kortteja vuorotellen niin, ettei summa ylitä 31:tä. Saat 2 pistettä, kun summa on 15 tai 31, sekä pisteitä pareista ja suorista. Jos et voi pelata, sanot Passi, ja viimeisenä pelannut saa 1 pisteen.",
 "Jouez des cartes chacun votre tour sans que le compte dépasse 31. Vous marquez 2 points en faisant 15 ou 31, plus des points pour les paires et les suites. Si vous ne pouvez pas jouer, vous dites Passe, et le dernier joueur à avoir joué marque 1 point.",
 "बारी-बारी से पत्ते चलें, बिना गिनती को 31 से ऊपर जाने दिए। 15 या 31 बनाने पर 2 अंक मिलते हैं, साथ ही जोड़ियों और क्रमों के अंक भी। अगर आप नहीं चल सकते, तो यह पास है और आख़िरी बार पत्ता चलने वाले खिलाड़ी को 1 अंक मिलता है।",
 "A turno, giocate le carte senza far superare 31 alla conta. Fai 2 punti per aver fatto 15 o 31, più punti per coppie e scale. Se non puoi giocare, dici Passo e l'ultimo giocatore che ha giocato fa 1 punto.",
 "順番にカードを出し、カウントが31を超えないようにします。15か31にすると2点、さらにペアやランでも得点します。出せない場合はパスとなり、最後にカードを出したプレイヤーが1点を獲得します。",
 "차례로 카드를 내되, 카운트가 31을 넘지 않게 합니다. 15 또는 31을 만들면 2점을 얻고, 페어와 런으로도 점수를 얻습니다. 낼 수 없으면 패스가 되며, 마지막으로 카드를 낸 플레이어가 1점을 얻습니다.",
 "Spill kort etter tur uten at opptellingen går over 31. Du får 2 poeng for å nå 15 eller 31, pluss poeng for par og stiger. Kan du ikke spille, er det Pass, og den siste som spilte, får 1 poeng.",
 "Speel om de beurt kaarten zonder dat de telling boven 31 uitkomt. Je scoort 2 punten voor 15 of 31, plus punten voor paren en reeksen. Kun je niet spelen, dan is het Passen en scoort de laatste speler die speelde 1 punt.",
 "Zagrywajcie karty na zmianę, nie pozwalając, by suma przekroczyła 31. Za uzyskanie 15 lub 31 dostajesz 2 punkty, a także punkty za pary i strity. Jeśli nie możesz zagrać, mówisz Pas, a ostatni gracz, który zagrał, zdobywa 1 punkt.",
 "Joguem cartas em turnos sem deixar a soma passar de 31. Você marca 2 pontos por fazer 15 ou 31, além de pontos por pares e sequências. Se não puder jogar, é Passo e o último jogador a jogar marca 1 ponto.",
 "Joguem cartas à vez sem deixar a soma passar de 31. Marcas 2 pontos por fazer 15 ou 31, além de pontos por pares e sequências. Se não puderes jogar, é Passo e o último jogador a jogar marca 1 ponto.",
 "Ходите картами по очереди, не допуская, чтобы счёт превысил 31. Вы получаете 2 очка за 15 или 31, а также очки за пары и стриты. Если вы не можете сыграть, говорите Пас, и последний сыгравший игрок получает 1 очко.",
 "Spela kort i tur och ordning utan att räkningen går över 31. Du får 2 poäng för att nå 15 eller 31, plus poäng för par och stegar. Kan du inte spela är det Pass, och den som spelade sist får 1 poäng.",
 "Sırayla kart oynayın ve sayımın 31'i geçmesine izin vermeyin. 15 veya 31 yaptığınızda 2 puan, ayrıca çiftler ve kentler için puan alırsınız. Oynayamazsan Pas denir ve en son oynayan oyuncu 1 puan alır.",
 "Lần lượt đánh bài mà không để số đếm vượt quá 31. Bạn được 2 điểm khi đạt 15 hoặc 31, cộng thêm điểm cho đôi và sảnh. Nếu không thể đánh, đó là Bỏ lượt và người đánh cuối cùng được 1 điểm.",
 "轮流出牌,但不能让计数超过 31。凑成 15 或 31 得 2 分,对子和顺子另有加分。如果无牌可出,则为过牌,最后一位出牌的玩家得 1 分。",
 "輪流出牌,但不能讓計數超過 31。湊成 15 或 31 得 2 分,對子和順子另有加分。如果無牌可出,則為過牌,最後一位出牌的玩家得 1 分。"))

SHOW = "Each hand scores with the starter: 2 for every 15 and every pair, plus points for runs, flushes, and a Jack matching the starter's suit. The dealer scores the crib last."
add(SHOW, "Cribbage rules page: counting each hand with the starter card, and the crib scored last", row(
 "Hver hånd tæller med startkortet: 2 for hver 15'er og hvert par, plus point for stiger, flush og en knægt i startkortets farve. Giveren tæller Crib til sidst.",
 "Jede Hand wird mit der Startkarte gezählt: 2 Punkte für jede 15 und jedes Paar, dazu Punkte für Straßen, Flushes und einen Buben in der Farbe der Startkarte. Der Geber zählt den Crib zuletzt.",
 "Jede Hand wird mit der Startkarte gezählt: 2 Punkte für jede 15 und jedes Paar, dazu Punkte für Straßen, Flushes und einen Buben in der Farbe der Startkarte. Der Geber zählt den Crib zuletzt.",
 "Cada mano puntúa con la carta inicial: 2 por cada 15 y cada pareja, más puntos por escaleras, colores y una jota del palo de la carta inicial. El repartidor cuenta el Crib al final.",
 "Jokainen käsi lasketaan aloituskortin kanssa: 2 pistettä jokaisesta 15:stä ja jokaisesta parista sekä pisteitä suorista, väreistä ja aloituskortin maata olevasta jätkästä. Jakaja laskee Cribin viimeisenä.",
 "Chaque main se compte avec la carte de départ : 2 points pour chaque quinze et chaque paire, plus des points pour les suites, les couleurs et un valet de la couleur de la carte de départ. Le donneur compte le Crib en dernier.",
 "हर हाथ शुरुआती पत्ते के साथ गिना जाता है: हर 15 और हर जोड़ी के 2 अंक, साथ ही क्रमों, फ्लश और शुरुआती पत्ते के रंग वाले गुलाम के अंक। डीलर किट्टी को सबसे अंत में गिनता है।",
 "Ogni mano fa punti con la carta di partenza: 2 per ogni quindici e ogni coppia, più punti per scale, colori e un fante del seme della carta di partenza. Il mazziere conta il Crib per ultimo.",
 "各手札はスタート札と合わせて得点します。15の組み合わせとペアはそれぞれ2点で、ランやフラッシュ、スタート札と同じスートのジャックでも得点します。親のボーナス手札は最後に計算します。",
 "각 패는 시작 카드와 함께 점수를 셉니다. 15 조합과 페어마다 2점이고, 런, 플러시, 시작 카드와 같은 무늬의 잭도 점수를 얻습니다. 딜러의 보너스 패는 마지막에 셉니다.",
 "Hver hånd telles med startkortet: 2 for hver 15-er og hvert par, pluss poeng for stiger, flush og en knekt i startkortets farge. Giveren teller Crib til slutt.",
 "Elke hand telt mee met de startkaart: 2 voor elke vijftien en elk paar, plus punten voor reeksen, flushes en een boer in de kleur van de startkaart. De gever telt de Crib als laatste.",
 "Każda ręka punktuje razem z kartą startową: 2 za każde piętnaście i każdą parę oraz punkty za strity, kolory i waleta w kolorze karty startowej. Rozdający liczy Crib na końcu.",
 "Cada mão pontua junto com a carta inicial: 2 por cada quinze e cada par, além de pontos por sequências, flushes e um valete do naipe da carta inicial. Quem distribui conta o Crib por último.",
 "Cada mão pontua com a carta inicial: 2 por cada quinze e cada par, além de pontos por sequências, flushes e um valete do naipe da carta inicial. Quem distribui conta o Crib por último.",
 "Каждая рука считается вместе со стартовой картой: по 2 очка за каждые пятнадцать и каждую пару, а также очки за стриты, флеши и валета масти стартовой карты. Сдающий считает прикуп последним.",
 "Varje hand räknas med startkortet: 2 för varje femtonhop och varje par, plus poäng för stegar, flush och en knekt i startkortets färg. Kortgivaren räknar sitt Crib sist.",
 "Her el başlangıç kartıyla birlikte puanlanır: her on beşli ve her çift için 2, ayrıca kentler, renkler ve başlangıç kartıyla aynı renkteki Vale için puan. Kağıt dağıtan Crib'i en son sayar.",
 "Mỗi bộ bài được tính điểm cùng lá bài khởi đầu: 2 điểm cho mỗi tổ hợp 15 và mỗi đôi, cộng thêm điểm cho sảnh, thùng và một lá Bồi cùng chất với lá bài khởi đầu. Người chia bài tính Bài Thưởng sau cùng.",
 "每手牌都要与起始牌一起计分:每个十五点组合和每个对子得 2 分,顺子、同花以及与起始牌同花色的 J 另有加分。庄家最后计算奖励手牌。",
 "每手牌都要與起始牌一起計分:每個十五點組合和每個對子得 2 分,順子、同花以及與起始牌同花色的 J 另有加分。莊家最後計算獎勵手牌。"))

WIN = "Be the first to reach 121 points! With 4 players, partners sitting across from each other score together."
add(WIN, "Cribbage rules page: the winning score and partnerships in a 4-player game", row(
 "Vær den første til at nå 121 point! Med 4 spillere tæller makkere, der sidder overfor hinanden, sammen.",
 "Erreiche als Erster 121 Punkte! Bei 4 Spielern zählen Partner, die sich gegenübersitzen, gemeinsam.",
 "Erreiche als Erster 121 Punkte! Bei 4 Spielern zählen Partner, die sich gegenübersitzen, gemeinsam.",
 "¡Sé el primero en llegar a 121 puntos! Con 4 jugadores, los compañeros sentados frente a frente puntúan juntos.",
 "Ole ensimmäinen, joka saavuttaa 121 pistettä! Neljällä pelaajalla vastakkain istuvat parit keräävät pisteitä yhdessä.",
 "Soyez le premier à atteindre 121 points ! À 4 joueurs, les partenaires assis face à face marquent ensemble.",
 "121 अंक तक पहुँचने वाले पहले खिलाड़ी बनें! 4 खिलाड़ियों के साथ, आमने-सामने बैठे साथी मिलकर अंक बनाते हैं।",
 "Sii il primo a raggiungere 121 punti! Con 4 giocatori, i compagni seduti uno di fronte all'altro fanno punti insieme.",
 "先に121点に到達しましょう!4人プレイでは、向かい合って座るパートナー同士で得点を合算します。",
 "가장 먼저 121점에 도달하세요! 4명이 플레이할 때는 마주 앉은 파트너끼리 점수를 합산합니다.",
 "Vær den første til å nå 121 poeng! Med 4 spillere teller partnere som sitter overfor hverandre sammen.",
 "Wees de eerste die 121 punten haalt! Bij 4 spelers scoren partners die tegenover elkaar zitten samen.",
 "Bądź pierwszy, kto osiągnie 121 punktów! Przy 4 graczach partnerzy siedzący naprzeciw siebie punktują razem.",
 "Seja o primeiro a chegar a 121 pontos! Com 4 jogadores, os parceiros sentados frente a frente pontuam juntos.",
 "Sê o primeiro a chegar aos 121 pontos! Com 4 jogadores, os parceiros sentados frente a frente pontuam juntos.",
 "Первым наберите 121 очко! При 4 игроках партнёры, сидящие напротив друг друга, набирают очки вместе.",
 "Bli först att nå 121 poäng! Med 4 spelare räknas partners som sitter mitt emot varandra ihop.",
 "121 puana ilk ulaşan siz olun! 4 oyuncuyla oynarken karşılıklı oturan partnerler puanları birlikte toplar.",
 "Hãy là người đầu tiên đạt 121 điểm! Với 4 người chơi, các đồng đội ngồi đối diện nhau sẽ cùng tính điểm.",
 "率先达到 121 分即可获胜!4 人游戏时,坐在对面的搭档共同计分。",
 "率先達到 121 分即可獲勝!4 人遊戲時,坐在對面的搭檔共同計分。"))

def fullwidth(s):  # CJK punctuation, as in the existing Chinese/Japanese rules text
    return s.replace(",", "，").replace(":", "：").replace("(", "（").replace(")", "）").replace("!", "！")
for e in E.values():
    for lang in ("ja", "zh-Hans", "zh-Hant"):
        e["localizations"][lang] = fullwidth(e["localizations"][lang])

def swiss(s):  # de-CH writes ss for ß
    return s.replace("ß", "ss")
for e in E.values():
    e["localizations"]["de-CH"] = swiss(e["localizations"]["de-CH"])

json.dump(E, open(__file__.replace("_build.py", "_entries.json"), "w", encoding="utf-8"), ensure_ascii=False, indent=2)
print(len(E), "keys")

"""Builds y8c_entries.json (Y8c: Yaniv rules-page keys from RulesView.swift) for merge_strings.py.

`The Deal`/`Your Turn`/`How to Win` are existing catalog titles (shared with other games) and are
reused as-is — not merged here. New here: the screen title `Yaniv Rules`, the page-3 title
`Calling Yaniv`, and the four page BODIES.

Vocabulary reused from the existing catalog rather than re-coined: the "Ace"/"Deck"/"Draw a
card"/"Choose a card to discard" keys supply each language's card-game noun/verb for ace, deck,
draw and discard; "Joker"/"Eliminated"/"Score: %lld"/"Round %lld" (Y8b) supply joker, eliminate,
score and round vocabulary; "Call Yaniv"/"Calls Yaniv, ending the round." (Y8b) supply the
call/announce verb reused for the page-3 title. "Yaniv Rules" follows Whot/Euchre's undeclined-
proper-noun `<game> Rules` title shape (fi genitive `Yanivin säännöt`, it `del Yaniv` like Whot's
`del Whot`, tr bare `Yaniv Kuralları`), not Idiot's declined Polish forms — Yaniv isn't a real word
there either. "Calling Yaniv" is a short gerund/noun-phrase heading, built the same way Euchre's
`Choosing Trump` and Hearts' `Passing` were: each language's own gerund/infinitive-as-heading
convention (da/nb/sv/pl/ru nominalize the verb as a noun, es/fr/nl/pt/hi keep a bare infinitive,
ja/ko/vi keep a verb-ending or -기 nominal form matching their own prior rules-page titles) rather
than a literal word-for-word translation of the English gerund. "Penalty" (the 30-point Asaf
penalty) is a new coinage with no prior catalog precedent — each language's plain "penalty
points" phrase. No native-speaker review, same standing caveat as every prior l10n batch — the
four body paragraphs (first real prose describing Yaniv's rules in every language) are the most
likely to want a second look.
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

add("Yaniv Rules", "Rules screen title for Yaniv", row(
 "Yaniv-regler","Yaniv-Regeln","Yaniv-Regeln","Reglas del Yaniv","Yanivin säännöt","Règles du Yaniv","Yaniv के नियम","Regole del Yaniv","Yanivのルール","Yaniv 규칙","Yaniv-regler","Spelregels Yaniv","Zasady Yaniv","Regras de Yaniv","Regras de Yaniv","Правила Yaniv","Regler för Yaniv","Yaniv Kuralları","Luật Chơi Yaniv","Yaniv 规则","Yaniv 規則"))

add("Calling Yaniv", "Yaniv rules page title: calling Yaniv to end the round", row(
 "Melding af Yaniv","Das Yaniv-Ansagen","Das Yaniv-Ansagen","Cantar Yaniv","Yanivin ilmoittaminen","Annoncer Yaniv","Yaniv बोलना","L'annuncio di Yaniv","Yanivをコールする","Yaniv 외치기","Melding av Yaniv","Yaniv aankondigen","Ogłoszenie Yaniv","Anunciar Yaniv","Anunciar Yaniv","Объявление Yaniv","Yaniv-anmälan","Yaniv'i Çağırma","Hô Yaniv","喊 Yaniv","喊 Yaniv"))

DEAL = "Everyone gets 5 cards from a 54-card deck (a standard deck plus 2 jokers). Aces count 1, face cards count 10, jokers count 0 — keep your hand's total low."
add(DEAL, "Yaniv rules page: the deal (5 cards from a 54-card deck) and card values", row(
 "Alle får 5 kort fra et 54-korts spil (et almindeligt spil plus 2 jokere). Esser tæller 1, billedkort tæller 10, jokere tæller 0 — hold din hånds sum lav.",
 "Jeder bekommt 5 Karten aus einem 54-Karten-Deck (ein Standarddeck plus 2 Joker). Asse zählen 1, Bildkarten zählen 10, Joker zählen 0 — halte die Summe deiner Hand niedrig.",
 "Jeder bekommt 5 Karten aus einem 54-Karten-Deck (ein Standarddeck plus 2 Joker). Asse zählen 1, Bildkarten zählen 10, Joker zählen 0 — halte die Summe deiner Hand niedrig.",
 "Cada jugador recibe 5 cartas de una baraja de 54 cartas (una baraja estándar más 2 comodines). Los ases valen 1, las figuras valen 10, los comodines valen 0 — mantén baja la suma de tu mano.",
 "Jokainen saa 5 korttia 54 kortin pakasta (tavallinen pakka plus 2 jokeria). Ässät ovat 1 pisteen arvoisia, kuvakortit 10 pistettä, jokerit 0 pistettä — pidä kätesi summa pienenä.",
 "Chaque joueur reçoit 5 cartes d'un jeu de 54 cartes (un jeu standard plus 2 jokers). Les as valent 1, les figures valent 10, les jokers valent 0 — gardez le total de votre main bas.",
 "हर खिलाड़ी को 54 पत्तों की गड्डी (सामान्य गड्डी और 2 जोकर) से 5 पत्ते मिलते हैं। इक्का 1 का होता है, चित्र वाले पत्ते 10 के होते हैं, जोकर 0 का होता है — अपने हाथ का कुल जोड़ कम रखें।",
 "Ogni giocatore riceve 5 carte da un mazzo di 54 carte (un mazzo standard più 2 jolly). Gli assi valgono 1, le figure valgono 10, i jolly valgono 0 — mantieni basso il totale della tua mano.",
 "各プレイヤーは54枚のデッキ(標準デッキにジョーカー2枚を追加)から5枚のカードを受け取ります。エースは1、絵札は10、ジョーカーは0として数えます——手札の合計を低く保ちましょう。",
 "각 플레이어는 54장짜리 덱(표준 덱에 조커 2장 추가)에서 5장의 카드를 받습니다. 에이스는 1점, 그림 카드는 10점, 조커는 0점입니다 — 손패의 합계를 낮게 유지하세요.",
 "Alle får 5 kort fra en kortstokk med 54 kort (en vanlig kortstokk pluss 2 jokere). Ess teller 1, bildekort teller 10, jokere teller 0 — hold summen av hånden din lav.",
 "Iedereen krijgt 5 kaarten uit een stapel van 54 kaarten (een standaardstapel plus 2 jokers). Azen tellen 1, plaatjes tellen 10, jokers tellen 0 — houd het totaal van je hand laag.",
 "Każdy dostaje 5 kart z talii liczącej 54 karty (standardowa talia plus 2 dżokery). Asy liczą się jako 1, figury jako 10, dżokery jako 0 — utrzymuj niską sumę na ręce.",
 "Cada jogador recebe 5 cartas de um baralho de 54 cartas (um baralho padrão mais 2 coringas). Ases valem 1, figuras valem 10, coringas valem 0 — mantenha a soma da sua mão baixa.",
 "Cada jogador recebe 5 cartas de um baralho de 54 cartas (um baralho padrão mais 2 jokers). Ases valem 1, figuras valem 10, jokers valem 0 — mantém a soma da tua mão baixa.",
 "Каждый игрок получает 5 карт из колоды из 54 карт (стандартная колода плюс 2 джокера). Туз считается за 1, картинки за 10, джокеры за 0 — держите сумму карт на руке низкой.",
 "Alla får 5 kort från en kortlek med 54 kort (en vanlig kortlek plus 2 jokrar). Ess räknas som 1, klädda kort räknas som 10, jokrar räknas som 0 — håll summan på handen låg.",
 "Her oyuncu 54 kartlık bir desteden (standart deste artı 2 joker) 5 kart alır. Aslar 1, resimli kartlar 10, jokerler 0 sayılır — elindeki toplamı düşük tut.",
 "Mỗi người chơi nhận 5 lá từ bộ bài 54 lá (một bộ bài tiêu chuẩn cộng 2 lá Joker). Lá Át tính 1 điểm, các lá hình tính 10 điểm, lá Joker tính 0 điểm — hãy giữ tổng điểm trên tay thấp.",
 "每位玩家从54张牌组(标准牌组加2张鬼牌)中获得5张牌。A算1点，人头牌算10点，鬼牌算0点——尽量保持手牌总点数低。",
 "每位玩家從54張牌組(標準牌組加2張鬼牌)中獲得5張牌。A算1點，人頭牌算10點，鬼牌算0點——盡量保持手牌總點數低。"))

TURN = "Discard a single card, a group of matching cards, or a run of consecutive cards in one suit — jokers count as any card you need — then draw one card from the deck or take the first or last card the previous player just discarded."
add(TURN, "Yaniv rules page: discarding a combo (single/set/run, jokers wild) then drawing from the deck or the previous discard's ends", row(
 "Kassér et enkelt kort, en gruppe kort med samme værdi, eller en stribe på hinanden følgende kort i én farve — jokere tæller som det kort, du har brug for — og træk derefter et kort fra bunken, eller tag det første eller sidste kort, den forrige spiller lige kasserede.",
 "Wirf eine einzelne Karte, eine Gruppe gleichwertiger Karten oder eine Folge aufeinanderfolgender Karten einer Farbe ab — Joker zählen als jede Karte, die du brauchst — und ziehe dann eine Karte vom Stapel, oder nimm die erste oder letzte Karte, die der vorherige Spieler gerade abgeworfen hat.",
 "Wirf eine einzelne Karte, eine Gruppe gleichwertiger Karten oder eine Folge aufeinanderfolgender Karten einer Farbe ab — Joker zählen als jede Karte, die du brauchst — und ziehe dann eine Karte vom Stapel, oder nimm die erste oder letzte Karte, die der vorherige Spieler gerade abgeworfen hat.",
 "Descarta una sola carta, un grupo de cartas del mismo valor, o una escalera de cartas consecutivas del mismo palo — los comodines cuentan como cualquier carta que necesites — y luego roba una carta del mazo, o toma la primera o la última carta que el jugador anterior acaba de descartar.",
 "Hylkää yksi kortti, ryhmä samanarvoisia kortteja tai putki peräkkäisiä saman maan kortteja — jokerit toimivat minä tahansa tarvitsemanasi korttina — ja nosta sitten kortti pakasta tai ota edellisen pelaajan juuri hylkäämä ensimmäinen tai viimeinen kortti.",
 "Défaussez une seule carte, un groupe de cartes de même valeur, ou une suite de cartes consécutives d'une même couleur — les jokers comptent comme n'importe quelle carte dont vous avez besoin — puis piochez une carte dans la pioche, ou prenez la première ou la dernière carte que le joueur précédent vient de défausser.",
 "एक पत्ता, समान मूल्य के पत्तों का समूह, या एक ही सूट के लगातार पत्तों की श्रृंखला फेंकें — जोकर आपकी ज़रूरत के किसी भी पत्ते के रूप में गिना जाता है — फिर गड्डी से एक पत्ता उठाएँ या पिछले खिलाड़ी द्वारा अभी फेंके गए पहले या आख़िरी पत्ते को लें।",
 "Scarta una singola carta, un gruppo di carte dello stesso valore, oppure una scala di carte consecutive dello stesso seme — i jolly valgono come qualsiasi carta ti serva — poi pesca una carta dal mazzo, oppure prendi la prima o l'ultima carta appena scartata dal giocatore precedente.",
 "1枚のカード、同じ数字のカードのグループ、または同じスートの連続したカードの並びを捨てます——ジョーカーは必要などのカードとしても使えます——その後、山札から1枚引くか、直前のプレイヤーが今捨てた最初か最後のカードを取ります。",
 "카드 한 장, 같은 숫자의 카드 묶음, 또는 같은 무늬의 연속된 카드를 버립니다 — 조커는 필요한 어떤 카드로도 쓸 수 있습니다 — 그런 다음 덱에서 카드 한 장을 뽑거나, 이전 플레이어가 방금 버린 첫 번째나 마지막 카드를 가져옵니다.",
 "Kast ett enkelt kort, en gruppe kort med samme verdi, eller en rekke påfølgende kort i én farge — jokere teller som hvilket som helst kort du trenger — og trekk deretter ett kort fra bunken, eller ta det første eller siste kortet forrige spiller nettopp kastet.",
 "Gooi een enkele kaart weg, een groep kaarten met dezelfde waarde, of een reeks opeenvolgende kaarten in één kleur — jokers tellen als elke kaart die je nodig hebt — en trek daarna een kaart van de stapel, of neem de eerste of laatste kaart die de vorige speler net weggooide.",
 "Odrzuć jedną kartę, grupę kart o tej samej wartości albo sekwencję kolejnych kart w jednym kolorze — dżokery liczą się jako dowolna potrzebna karta — a następnie dobierz jedną kartę z talii albo weź pierwszą lub ostatnią kartę, którą przed chwilą odrzucił poprzedni gracz.",
 "Descarte uma única carta, um grupo de cartas de mesmo valor, ou uma sequência de cartas consecutivas do mesmo naipe — coringas valem como qualquer carta que você precisar — depois compre uma carta do baralho ou pegue a primeira ou a última carta que o jogador anterior acabou de descartar.",
 "Descarta uma única carta, um grupo de cartas do mesmo valor, ou uma sequência de cartas consecutivas do mesmo naipe — os jokers valem como qualquer carta de que precises — depois compra uma carta do baralho ou apanha a primeira ou a última carta que o jogador anterior acabou de descartar.",
 "Сбросьте одну карту, группу карт одинакового достоинства или последовательность карт одной масти подряд — джокеры считаются любой нужной вам картой — затем возьмите одну карту из колоды или возьмите первую или последнюю карту, которую только что сбросил предыдущий игрок.",
 "Släng ett enda kort, en grupp kort med samma värde, eller en följd av kort i rad i samma färg — jokrar räknas som vilket kort du än behöver — dra sedan ett kort från kortleken, eller ta det första eller sista kortet som föregående spelare precis slängde.",
 "Tek bir kart, aynı değerde bir grup kart veya aynı türde ardışık kartlardan oluşan bir seri at — jokerler ihtiyacın olan herhangi bir kart yerine geçer — ardından desteden bir kart çek ya da önceki oyuncunun az önce attığı ilk veya son kartı al.",
 "Bỏ một lá bài, một nhóm các lá cùng giá trị, hoặc một dãy các lá liên tiếp cùng chất — lá Joker tính là bất kỳ lá nào bạn cần — sau đó rút một lá từ bộ bài hoặc lấy lá đầu tiên hay lá cuối cùng mà người chơi trước vừa bỏ.",
 "弃一张牌、一组点数相同的牌，或同花色的连续顺子——鬼牌可以当作你需要的任何一张牌——然后从牌堆中抽一张牌，或拿走上一位玩家刚弃的第一张或最后一张牌。",
 "棄一張牌、一組點數相同的牌，或同花色的連續順子——鬼牌可以當作你需要的任何一張牌——然後從牌堆中抽一張牌，或拿走上一位玩家剛棄的第一張或最後一張牌。"))

CALLING = "Once your hand totals 5 points or less, you may call Yaniv instead of taking a turn. If nobody else has an equal or lower total, you score 0 and everyone else scores their hand. If someone ties or beats you, you score your hand plus a 30-point penalty instead."
add(CALLING, "Yaniv rules page: calling Yaniv at 5 or fewer points, the success case (0 for the caller), and the Asaf case (30-point penalty)", row(
 "Når din hånd samlet er 5 point eller mindre, kan du melde Yaniv i stedet for at tage din tur. Har ingen andre en lige så lav eller lavere sum, får du 0 point, og alle andre får point for deres hånd. Hvis nogen er lige med dig eller lavere, får du i stedet din hånds point plus en straf på 30 point.",
 "Sobald deine Hand insgesamt 5 Punkte oder weniger ergibt, kannst du Yaniv ansagen, anstatt einen Zug zu machen. Hat niemand sonst eine gleiche oder niedrigere Summe, erhältst du 0 Punkte und alle anderen die Punkte ihrer Hand. Zieht jemand gleich oder liegt niedriger, erhältst du stattdessen die Punkte deiner Hand plus 30 Strafpunkte.",
 "Sobald deine Hand insgesamt 5 Punkte oder weniger ergibt, kannst du Yaniv ansagen, anstatt einen Zug zu machen. Hat niemand sonst eine gleiche oder niedrigere Summe, erhältst du 0 Punkte und alle anderen die Punkte ihrer Hand. Zieht jemand gleich oder liegt niedriger, erhältst du stattdessen die Punkte deiner Hand plus 30 Strafpunkte.",
 "Cuando tu mano sume 5 puntos o menos, puedes cantar Yaniv en lugar de jugar tu turno. Si nadie más tiene una suma igual o menor, anotas 0 y todos los demás anotan su mano. Si alguien empata contigo o te supera, anotas tu mano más una penalización de 30 puntos.",
 "Kun kätesi summa on enintään 5 pistettä, voit ilmoittaa Yanivin vuorosi sijaan. Jos kenelläkään muulla ei ole yhtä pientä tai pienempää summaa, saat 0 pistettä ja kaikki muut saavat kätensä pisteet. Jos joku on tasoissa kanssasi tai voittaa sinut, saat sen sijaan kätesi pisteet plus 30 rangaistuspistettä.",
 "Dès que le total de votre main atteint 5 points ou moins, vous pouvez annoncer Yaniv au lieu de jouer votre tour. Si personne d'autre n'a un total égal ou inférieur, vous marquez 0 et tous les autres marquent leur main. Si quelqu'un égale ou vous bat, vous marquez plutôt votre main plus une pénalité de 30 points.",
 "जब आपके हाथ का कुल जोड़ 5 अंक या उससे कम हो, तो आप अपनी बारी लेने के बजाय Yaniv बोल सकते हैं। अगर किसी और का जोड़ बराबर या उससे कम नहीं है, तो आपको 0 अंक मिलते हैं और बाकी सभी को अपने हाथ के अंक मिलते हैं। अगर कोई आपके बराबर आता है या आपसे कम अंक रखता है, तो आपको अपने हाथ के अंक और 30 अंक का दंड मिलता है।",
 "Quando la tua mano vale 5 punti o meno, puoi annunciare Yaniv invece di giocare il tuo turno. Se nessun altro ha un totale uguale o inferiore, segni 0 e tutti gli altri segnano la propria mano. Se qualcuno pareggia o ti batte, segni invece la tua mano più una penalità di 30 punti.",
 "手札の合計が5点以下になったら、自分の番を使う代わりにYanivをコールできます。他の誰の合計もそれ以下でなければ、あなたは0点になり、他の全員は自分の手札の点数を得ます。誰かがあなたと同点か、それより低ければ、代わりに手札の点数に30点のペナルティが加算されます。",
 "손패 합계가 5점 이하가 되면 차례를 진행하는 대신 Yaniv를 외칠 수 있습니다. 다른 누구도 그와 같거나 더 낮은 합계가 없으면 0점을 얻고 나머지 모두는 자신의 손패 점수를 얻습니다. 누군가 동점이거나 더 낮으면 대신 손패 점수에 30점의 벌점이 더해집니다.",
 "Når hånden din har en sum på 5 poeng eller mindre, kan du melde Yaniv i stedet for å ta turen din. Hvis ingen andre har en lik eller lavere sum, får du 0 poeng og alle andre får poeng for hånden sin. Hvis noen er lik deg eller slår deg, får du i stedet poengene for hånden din pluss 30 straffepoeng.",
 "Zodra je hand in totaal 5 punten of minder is, mag je Yaniv aankondigen in plaats van je beurt te nemen. Heeft niemand anders een gelijk of lager totaal, dan scoor je 0 en scoren alle anderen hun hand. Evenaart of verslaat iemand je, dan scoor je in plaats daarvan je hand plus een straf van 30 punten.",
 "Gdy suma na twojej ręce wynosi 5 punktów lub mniej, możesz ogłosić Yaniv zamiast wykonywać turę. Jeśli nikt inny nie ma równej lub niższej sumy, zdobywasz 0 punktów, a wszyscy pozostali zdobywają punkty za swoją rękę. Jeśli ktoś zremisuje z tobą lub cię pokona, zamiast tego zdobywasz punkty za rękę plus karę 30 punktów.",
 "Quando a soma da sua mão for 5 pontos ou menos, você pode chamar Yaniv em vez de jogar sua vez. Se ninguém mais tiver uma soma igual ou menor, você marca 0 e todos os outros marcam sua mão. Se alguém empatar com você ou tiver uma soma menor, você marca a sua mão mais uma penalidade de 30 pontos.",
 "Quando a soma da tua mão for 5 pontos ou menos, podes chamar Yaniv em vez de jogares a tua vez. Se mais ninguém tiver uma soma igual ou inferior, marcas 0 e todos os outros marcam a sua mão. Se alguém empatar contigo ou te superar, marcas a tua mão mais uma penalização de 30 pontos.",
 "Как только сумма карт на вашей руке составит 5 очков или меньше, вы можете объявить Yaniv вместо того, чтобы делать ход. Если ни у кого другого нет равной или меньшей суммы, вы получаете 0 очков, а все остальные получают очки за свою руку. Если кто-то сравняется с вами или превзойдёт вас, вместо этого вы получаете очки за руку плюс штраф в 30 очков.",
 "När handens summa är 5 poäng eller mindre kan du anmäla Yaniv istället för att ta din tur. Om ingen annan har en lika stor eller lägre summa får du 0 poäng och alla andra får poäng för sin hand. Om någon är lika med dig eller slår dig får du istället poängen för din hand plus 30 straffpoäng.",
 "Elindeki toplam 5 puan veya daha az olduğunda, sırayı oynamak yerine Yaniv'i çağırabilirsin. Başka kimsenin eşit veya daha düşük bir toplamı yoksa 0 puan alırsın ve diğer herkes elindeki puanı alır. Biri seninle eşitse veya seni geçerse, bunun yerine elindeki puana ek olarak 30 puan ceza alırsın.",
 "Khi tổng điểm trên tay bạn là 5 điểm trở xuống, bạn có thể hô Yaniv thay vì đi lượt của mình. Nếu không ai khác có tổng bằng hoặc thấp hơn, bạn được 0 điểm và tất cả những người khác nhận điểm bài trên tay của họ. Nếu có ai đó bằng hoặc thấp hơn bạn, thay vào đó bạn nhận điểm bài trên tay cộng thêm 30 điểm phạt.",
 "当你的手牌总点数为5点或更低时，你可以喊Yaniv来代替出牌。如果没有其他人的总点数等于或低于你，你得0分，其他人都按各自手牌计分。如果有人打平或低于你，你则改为手牌点数加30分的罚分。",
 "當你的手牌總點數為5點或更低時，你可以喊Yaniv來代替出牌。如果沒有其他人的總點數等於或低於你，你得0分，其他人都按各自手牌計分。如果有人打平或低於你，你則改為手牌點數加30分的罰分。"))

WIN = "Scores add up across rounds. Landing on exactly 100 or 200 cuts your score in half; going over 200 eliminates you. The last player left wins."
add(WIN, "Yaniv rules page: the win condition (running score across rounds, the 100/200 half-score checkpoints, elimination over 200)", row(
 "Point lægges sammen på tværs af runder. Rammer du præcis 100 eller 200, halveres dit point; kommer du over 200, bliver du elimineret. Den sidste spiller tilbage vinder.",
 "Die Punkte summieren sich über mehrere Runden. Landest du genau auf 100 oder 200, wird dein Punktestand halbiert; überschreitest du 200, scheidest du aus. Der letzte verbliebene Spieler gewinnt.",
 "Die Punkte summieren sich über mehrere Runden. Landest du genau auf 100 oder 200, wird dein Punktestand halbiert; überschreitest du 200, scheidest du aus. Der letzte verbliebene Spieler gewinnt.",
 "Las puntuaciones se acumulan a lo largo de las rondas. Llegar exactamente a 100 o 200 reduce tu puntuación a la mitad; superar los 200 te elimina. Gana el último jugador que quede.",
 "Pisteet kertyvät kierrosten yli. Osuminen tasan 100:aan tai 200:aan puolittaa pistesi; 200:n ylittäminen eliminoi sinut. Viimeinen jäljellä oleva pelaaja voittaa.",
 "Les scores s'additionnent au fil des manches. Atteindre exactement 100 ou 200 divise votre score par deux ; dépasser 200 vous élimine. Le dernier joueur restant gagne.",
 "अंक राउंड दर राउंड जुड़ते जाते हैं। ठीक 100 या 200 पर पहुँचने से आपका अंक आधा हो जाता है; 200 से ऊपर जाने पर आप बाहर हो जाते हैं। आख़िरी बचा खिलाड़ी जीतता है।",
 "I punteggi si sommano nel corso delle mani. Arrivare esattamente a 100 o 200 dimezza il tuo punteggio; superare 200 ti elimina. Vince l'ultimo giocatore rimasto.",
 "得点はラウンドを重ねるごとに加算されます。ちょうど100か200に到達すると得点が半分になり、200を超えると脱落します。最後まで残ったプレイヤーの勝ちです。",
 "점수는 라운드마다 누적됩니다. 정확히 100점이나 200점에 도달하면 점수가 절반이 되고, 200점을 넘으면 탈락합니다. 마지막까지 남은 플레이어가 승리합니다.",
 "Poengene legges sammen over flere runder. Å havne på nøyaktig 100 eller 200 halverer poengsummen din; å gå over 200 eliminerer deg. Den siste spilleren igjen vinner.",
 "Scores tellen op over meerdere rondes. Precies op 100 of 200 uitkomen halveert je score; boven de 200 komen schakelt je uit. De laatste overgebleven speler wint.",
 "Punkty sumują się przez kolejne rundy. Osiągnięcie dokładnie 100 lub 200 zmniejsza twój wynik o połowę; przekroczenie 200 eliminuje cię z gry. Wygrywa ostatni pozostały gracz.",
 "As pontuações se somam ao longo das rodadas. Chegar a exatamente 100 ou 200 corta sua pontuação pela metade; ultrapassar 200 elimina você. O último jogador que restar vence.",
 "As pontuações somam-se ao longo das rondas. Chegar exatamente a 100 ou 200 corta a tua pontuação a metade; ultrapassar 200 elimina-te. Vence o último jogador que restar.",
 "Очки суммируются по раундам. Достижение ровно 100 или 200 очков сокращает ваш счёт вдвое; превышение 200 выбывает вас из игры. Побеждает последний оставшийся игрок.",
 "Poängen läggs ihop över flera rundor. Att landa på exakt 100 eller 200 halverar din poäng; att gå över 200 eliminerar dig. Den sista spelaren kvar vinner.",
 "Puanlar turlar boyunca toplanır. Tam olarak 100 veya 200'e ulaşmak puanını yarıya indirir; 200'ü geçmek seni eler. Son kalan oyuncu kazanır.",
 "Điểm số cộng dồn qua các ván. Đạt đúng 100 hoặc 200 sẽ giảm một nửa điểm số của bạn; vượt quá 200 sẽ khiến bạn bị loại. Người chơi cuối cùng còn lại sẽ thắng.",
 "分数会在各轮中累加。刚好达到100或200分会使你的分数减半；超过200分则会被淘汰。最后剩下的玩家获胜。",
 "分數會在各輪中累加。剛好達到100或200分會使你的分數減半；超過200分則會被淘汰。最後剩下的玩家獲勝。"))

# de-CH: ss instead of ß everywhere (no ß appears in this batch, kept for consistency with other games' scripts)
for e in E.values():
    e["localizations"]["de-CH"] = swiss(e["localizations"]["de-CH"])

json.dump(E, open(__file__.replace("_build.py", "_entries.json"), "w", encoding="utf-8"), ensure_ascii=False, indent=2)
print(len(E), "keys")

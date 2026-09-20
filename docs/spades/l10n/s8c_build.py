"""Builds s8c_entries.json (S8c: Spades rules-page keys from RulesView.swift) for merge_strings.py.

Vocabulary is reused from S8a/S8b and the catalog: the `Spades` suit word as the game name (`<Game> Rules` pattern of
Cribbage/Golf), bid/trick/Nil words per language, "overtricks" for the +1 extra tricks.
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

add("Spades Rules", "Rules screen title for Spades", row(
 "Spar regler","Pik-Regeln","Pik-Regeln","Reglas de Picas","Padan säännöt","Règles du Pique","हुकुम के नियम","Regole di Picche","スペードのルール","스페이드 규칙","Spar-regler","Spelregels Schoppen","Zasady Pik","Regras de Espadas","Regras de Espadas","Правила Пик","Regler för Spader","Maça Kuralları","Luật Chơi Bài Bích","黑桃牌规则","黑桃牌規則"))

add("Bidding", "Spades rules page title: the phase where each player says how many tricks they will take", row(
 "Budgivning","Das Bieten","Das Bieten","La puja","Tarjoaminen","Les annonces","बोली लगाना","Le dichiarazioni","ビッド","입찰","Budgivning","Bieden","Licytacja","Os Lances","Os Lances","Заказ взяток","Budgivning","Teklif Verme","Đặt Cược","叫牌","叫牌"))

DEAL = "Each of the 4 players is dealt 13 cards. You and the player across from you are partners."
add(DEAL, "Spades rules page: the deal and partnerships", row(
 "Hver af de 4 spillere får 13 kort. Du og spilleren overfor dig er makkere.",
 "Jeder der 4 Spieler erhält 13 Karten. Du und der Spieler dir gegenüber seid Partner.",
 "Jeder der 4 Spieler erhält 13 Karten. Du und der Spieler dir gegenüber seid Partner.",
 "A cada uno de los 4 jugadores se le reparten 13 cartas. Tú y el jugador de enfrente sois compañeros.",
 "Jokaiselle neljästä pelaajasta jaetaan 13 korttia. Sinä ja vastapäätä istuva pelaaja olette pari.",
 "Chacun des 4 joueurs reçoit 13 cartes. Vous et le joueur en face de vous êtes partenaires.",
 "4 खिलाड़ियों में से हर एक को 13 पत्ते बाँटे जाते हैं। आप और आपके सामने बैठा खिलाड़ी साथी हैं।",
 "A ciascuno dei 4 giocatori vengono distribuite 13 carte. Tu e il giocatore di fronte a te siete compagni.",
 "4人のプレイヤー全員に13枚ずつカードが配られます。あなたと向かいのプレイヤーがパートナーです。",
 "4명의 플레이어 각자에게 카드 13장이 나눠집니다. 당신과 맞은편 플레이어가 파트너입니다.",
 "Hver av de 4 spillerne får 13 kort. Du og spilleren rett overfor deg er partnere.",
 "Elk van de 4 spelers krijgt 13 kaarten. Jij en de speler tegenover je zijn partners.",
 "Każdy z 4 graczy dostaje 13 kart. Ty i siedzący naprzeciw ciebie gracz jesteście partnerami.",
 "Cada um dos 4 jogadores recebe 13 cartas. Você e o jogador à sua frente são parceiros.",
 "Cada um dos 4 jogadores recebe 13 cartas. Tu e o jogador à tua frente são parceiros.",
 "Каждому из 4 игроков раздают по 13 карт. Вы и игрок напротив — партнёры.",
 "Var och en av de 4 spelarna får 13 kort. Du och spelaren mitt emot dig är partners.",
 "4 oyuncunun her birine 13 kart dağıtılır. Sen ve karşındaki oyuncu ortaksınız.",
 "Mỗi người trong 4 người chơi được chia 13 lá bài. Bạn và người ngồi đối diện là đồng đội.",
 "4 位玩家每人发 13 张牌。你和坐在你对面的玩家是搭档。",
 "4 位玩家每人發 13 張牌。你和坐在你對面的玩家是搭檔。"))

BID = "Each player bids how many tricks they'll take, or bids Nil to try for zero. Your team's bid is the sum of you and your partner's numbered bids."
add(BID, "Spades rules page: bidding, including Nil and the team bid", row(
 "Hver spiller byder på, hvor mange stik vedkommende tager, eller byder Nul for at prøve at tage ingen. Dit holds bud er summen af dit og din makkers bud med tal.",
 "Jeder Spieler sagt an, wie viele Stiche er macht, oder bietet Null, um keinen einzigen zu machen. Das Gebot deines Teams ist die Summe der Zahlengebote von dir und deinem Partner.",
 "Jeder Spieler sagt an, wie viele Stiche er macht, oder bietet Null, um keinen einzigen zu machen. Das Gebot deines Teams ist die Summe der Zahlengebote von dir und deinem Partner.",
 "Cada jugador puja cuántas bazas hará, o puja Nulo para intentar no llevarse ninguna. La puja de tu equipo es la suma de las pujas numéricas tuya y de tu compañero.",
 "Jokainen pelaaja tarjoaa, montako lyöntiä hän ottaa, tai tarjoaa Nollan yrittääkseen olla ottamatta yhtään. Joukkueesi tarjous on sinun ja parisi numerotarjousten summa.",
 "Chaque joueur annonce combien de plis il fera, ou annonce Nul pour tenter de n'en faire aucun. L'annonce de votre équipe est la somme des annonces chiffrées de votre partenaire et de la vôtre.",
 "हर खिलाड़ी बोली लगाता है कि वह कितनी चालें जीतेगा, या शून्य की बोली लगाता है ताकि एक भी चाल न जीते। आपकी टीम की बोली आपकी और आपके साथी की संख्या वाली बोलियों का योग होती है।",
 "Ogni giocatore dichiara quante prese farà, oppure dichiara Zero per provare a non farne nessuna. La dichiarazione della tua squadra è la somma delle dichiarazioni numeriche tua e del tuo compagno.",
 "各プレイヤーは獲得するトリック数をビッドするか、1つも取らないことを狙ってニルをビッドします。チームのビッドは、あなたとパートナーの数字ビッドの合計です。",
 "각 플레이어는 자신이 가져갈 트릭 수를 입찰하거나, 트릭을 하나도 가져가지 않는 것을 노리며 닐을 입찰합니다. 팀의 입찰은 당신과 파트너의 숫자 입찰을 합한 값입니다.",
 "Hver spiller byr på hvor mange stikk de tar, eller byr Nul for å prøve å ta ingen. Lagets bud er summen av budene med tall fra deg og partneren din.",
 "Elke speler biedt hoeveel slagen hij gaat halen, of biedt Nul om geen enkele slag te halen. Het bod van je team is de som van jouw bod en dat van je partner.",
 "Każdy gracz licytuje, ile lew weźmie, albo licytuje Zero, by nie wziąć żadnej. Odzywka drużyny to suma liczbowych odzywek twojej i twojego partnera.",
 "Cada jogador dá um lance dizendo quantas vazas vai fazer, ou dá lance Nulo para tentar não fazer nenhuma. O lance do seu time é a soma do seu lance com o do seu parceiro.",
 "Cada jogador faz um lance com o número de vazas que vai ganhar, ou faz lance Nulo para tentar não ganhar nenhuma. O lance da tua equipa é a soma do teu lance e do lance do teu parceiro.",
 "Каждый игрок заказывает, сколько взяток он возьмёт, или заказывает Ноль, чтобы не взять ни одной. Заказ вашей команды — это сумма числовых заказов ваших и вашего партнёра.",
 "Varje spelare bjuder hur många stick den tar, eller bjuder Noll för att försöka ta inget. Lagets bud är summan av dina och din partners talbud.",
 "Her oyuncu kaç el alacağına dair teklif verir ya da hiç el almamayı hedefleyerek Sıfır teklif eder. Takımının teklifi, senin ve ortağının sayılı tekliflerinin toplamıdır.",
 "Mỗi người đặt cược số lượt mình sẽ ăn, hoặc đặt cược Không để cố gắng không ăn lượt nào. Cược của đội bạn là tổng các cược bằng số của bạn và đồng đội.",
 "每位玩家叫出自己要拿几墩，或叫零墩，尝试一墩都不拿。你们队的叫牌是你和搭档所叫数字之和。",
 "每位玩家叫出自己要拿幾墩，或叫零墩，嘗試一墩都不拿。你們隊的叫牌是你和搭檔所叫數字之和。"))

PLAY = "Follow the suit that was led if you can. Highest card of that suit wins the trick, unless a spade was played, then the highest spade wins. Spades can't be led until one has been played."
add(PLAY, "Spades rules page: following suit, trumping with spades, and the rule that spades can't be led first", row(
 "Følg den udspillede farve, hvis du kan. Det højeste kort i den farve tager stikket, medmindre der er spillet en spar – så vinder den højeste spar. Spar kan ikke spilles ud, før en spar er blevet spillet.",
 "Bediene die ausgespielte Farbe, wenn du kannst. Die höchste Karte dieser Farbe gewinnt den Stich, außer es wurde Pik gespielt – dann gewinnt das höchste Pik. Pik darf erst ausgespielt werden, wenn schon einmal Pik gespielt wurde.",
 swiss("Bediene die ausgespielte Farbe, wenn du kannst. Die höchste Karte dieser Farbe gewinnt den Stich, außer es wurde Pik gespielt – dann gewinnt das höchste Pik. Pik darf erst ausgespielt werden, wenn schon einmal Pik gespielt wurde.").replace("ausser", "ausser"),
 "Sigue el palo de la carta que salió si puedes. La carta más alta de ese palo gana la baza, salvo que se haya jugado una pica; entonces gana la pica más alta. No se puede salir con picas hasta que se haya jugado alguna.",
 "Tunnusta pelattu maa, jos voit. Kyseisen maan korkein kortti vie lyönnin, paitsi jos on pelattu pata – silloin korkein pata vie. Pataa ei saa pelata aloituskortiksi, ennen kuin pata on pelattu.",
 "Fournissez la couleur demandée si vous le pouvez. La plus haute carte de cette couleur remporte le pli, sauf si un pique a été joué : dans ce cas, le plus haut pique l'emporte. On ne peut pas entamer à pique tant qu'un pique n'a pas été joué.",
 "अगर हो सके तो चले गए रंग का पत्ता डालें। उस रंग का सबसे ऊँचा पत्ता चाल जीतता है, सिवाय इसके कि हुकुम का पत्ता चला गया हो, तब सबसे ऊँचा हुकुम जीतता है। जब तक हुकुम न चला जाए, हुकुम से शुरुआत नहीं की जा सकती।",
 "Rispondi al seme uscito, se puoi. La carta più alta di quel seme vince la presa, a meno che sia stata giocata una carta di picche: allora vince la picche più alta. Non si può uscire con picche finché non ne è stata giocata una.",
 "出されたスートにフォローできるなら従います。そのスートで最も強いカードがトリックを取りますが、スペードが出された場合は最も強いスペードが勝ちます。スペードが1度出るまで、スペードでリードすることはできません。",
 "가능하면 리드된 무늬를 따라 내세요. 그 무늬에서 가장 높은 카드가 트릭을 가져가며, 스페이드가 나왔다면 가장 높은 스페이드가 이깁니다. 스페이드가 한 번 나오기 전에는 스페이드로 리드할 수 없습니다.",
 "Følg den utspilte fargen hvis du kan. Det høyeste kortet i den fargen tar stikket, med mindre det er spilt en spar – da vinner den høyeste sparen. Spar kan ikke spilles ut før en spar er spilt.",
 "Bekennen als je kunt. De hoogste kaart van de uitgekomen kleur wint de slag, tenzij er schoppen is gespeeld; dan wint de hoogste schoppen. Je mag pas met schoppen uitkomen als er schoppen is gespeeld.",
 "Dokładaj do koloru wyjścia, jeśli możesz. Najwyższa karta tego koloru bierze lewę, chyba że zagrano pika – wtedy wygrywa najwyższy pik. Nie można wychodzić w piki, dopóki żaden pik nie został zagrany.",
 "Siga o naipe jogado, se puder. A carta mais alta desse naipe vence a vaza, a menos que uma carta de espadas tenha sido jogada; então vence a espada mais alta. Não é possível abrir com espadas até que uma tenha sido jogada.",
 "Assiste ao naipe jogado, se puderes. A carta mais alta desse naipe ganha a vaza, a menos que tenha sido jogada uma espada; nesse caso ganha a espada mais alta. Não se pode abrir com espadas até ser jogada uma.",
 "Ходите в масть, если можете. Старшая карта этой масти берёт взятку, если только не была сыграна пика — тогда её берёт старшая пика. Заходить с пик можно только после того, как пика уже была сыграна.",
 "Bekänn färg om du kan. Det högsta kortet i den utspelade färgen tar sticket, såvida inte en spader spelats – då vinner den högsta spadern. Spader får inte spelas ut förrän en spader har spelats.",
 "Yapabiliyorsan açılan renge uy. O renkteki en yüksek kart eli alır; ancak maça oynandıysa en yüksek maça kazanır. Bir maça oynanmadan maçayla açılış yapılamaz.",
 "Hãy đánh theo chất của lá được đánh ra nếu có thể. Lá cao nhất của chất đó thắng lượt, trừ khi có lá bích được đánh — khi đó lá bích cao nhất thắng. Không thể đánh bích đầu lượt cho đến khi đã có một lá bích được đánh.",
 "能跟就跟出首家所出的花色。该花色中最大的牌赢得这一墩，但如果有人出了黑桃，则最大的黑桃赢。在有人出过黑桃之前，不能用黑桃领出。",
 "能跟就跟出首家所出的花色。該花色中最大的牌贏得這一墩，但如果有人出了黑桃，則最大的黑桃贏。在有人出過黑桃之前，不能用黑桃領出。"))

WIN = "Make your bid for 10 points per trick bid, plus 1 for every extra trick. Miss your bid and lose 10 points per trick bid. Making Nil is worth 100 points; breaking it costs 100. First team to 500 wins!"
add(WIN, "Spades rules page: scoring and the winning score", row(
 "Klar dit bud for 10 point pr. budt stik, plus 1 for hvert ekstra stik. Klarer du ikke dit bud, mister du 10 point pr. budt stik. At klare Nul er 100 point værd; at bryde det koster 100. Første hold til 500 vinder!",
 "Erfülle dein Gebot für 10 Punkte pro angesagtem Stich, plus 1 für jeden Überstich. Verfehlst du dein Gebot, verlierst du 10 Punkte pro angesagtem Stich. Ein erfülltes Null bringt 100 Punkte; ein gebrochenes kostet 100. Das erste Team mit 500 Punkten gewinnt!",
 "Erfülle dein Gebot für 10 Punkte pro angesagtem Stich, plus 1 für jeden Überstich. Verfehlst du dein Gebot, verlierst du 10 Punkte pro angesagtem Stich. Ein erfülltes Null bringt 100 Punkte; ein gebrochenes kostet 100. Das erste Team mit 500 Punkten gewinnt!",
 "Cumple tu puja para ganar 10 puntos por baza pujada, más 1 por cada baza extra. Si no la cumples, pierdes 10 puntos por baza pujada. Cumplir un Nulo vale 100 puntos; fallarlo cuesta 100. ¡El primer equipo en llegar a 500 gana!",
 "Täytä tarjouksesi saadaksesi 10 pistettä tarjottua lyöntiä kohden ja 1 pisteen jokaisesta ylimääräisestä lyönnistä. Jos et täytä tarjoustasi, menetät 10 pistettä tarjottua lyöntiä kohden. Onnistunut Nolla on 100 pisteen arvoinen; epäonnistunut maksaa 100. Ensimmäinen 500 pisteeseen yltävä joukkue voittaa!",
 "Réalisez votre annonce pour 10 points par pli annoncé, plus 1 par pli en trop. Si vous échouez, vous perdez 10 points par pli annoncé. Réussir un Nul vaut 100 points ; le rater en coûte 100. La première équipe à 500 gagne !",
 "अपनी बोली पूरी करने पर हर बोली गई चाल के 10 अंक मिलते हैं, और हर अतिरिक्त चाल का 1 अंक। बोली पूरी न होने पर हर बोली गई चाल के 10 अंक कटते हैं। शून्य पूरा करने पर 100 अंक मिलते हैं; टूटने पर 100 कटते हैं। 500 अंक तक पहुँचने वाली पहली टीम जीतती है!",
 "Rispetta la tua dichiarazione per ottenere 10 punti per ogni presa dichiarata, più 1 per ogni presa in più. Se non la rispetti, perdi 10 punti per ogni presa dichiarata. Riuscire uno Zero vale 100 punti; fallirlo ne costa 100. La prima squadra a 500 vince!",
 "ビッドを達成すると、ビッドしたトリック1つにつき10点、追加のトリック1つにつき1点を獲得します。達成できないと、ビッドしたトリック1つにつき10点を失います。ニル成功は100点、失敗は100点の減点です。先に500点に到達したチームの勝ちです！",
 "입찰을 달성하면 입찰한 트릭당 10점, 추가 트릭당 1점을 얻습니다. 달성하지 못하면 입찰한 트릭당 10점을 잃습니다. 닐 성공은 100점이고, 실패하면 100점이 깎입니다. 먼저 500점에 도달하는 팀이 승리합니다!",
 "Klar budet ditt for 10 poeng per budte stikk, pluss 1 for hvert ekstra stikk. Klarer du det ikke, mister du 10 poeng per budte stikk. Å klare Nul er verdt 100 poeng; å bryte det koster 100. Første lag til 500 vinner!",
 "Haal je bod voor 10 punten per geboden slag, plus 1 voor elke overslag. Haal je het niet, dan verlies je 10 punten per geboden slag. Een gehaalde Nul is 100 punten waard; een mislukte kost 100. Het eerste team met 500 punten wint!",
 "Zrealizuj swoją odzywkę, by zdobyć 10 punktów za każdą zadeklarowaną lewę i 1 za każdą dodatkową. Jeśli ci się nie uda, tracisz 10 punktów za każdą zadeklarowaną lewę. Zrealizowane Zero to 100 punktów; nieudane kosztuje 100. Wygrywa pierwsza drużyna, która osiągnie 500!",
 "Cumpra seu lance para ganhar 10 pontos por vaza pedida, mais 1 por vaza extra. Se não cumprir, perde 10 pontos por vaza pedida. Cumprir Nulo vale 100 pontos; quebrá-lo custa 100. O primeiro time a chegar a 500 vence!",
 "Cumpre o teu lance para ganhares 10 pontos por vaza pedida, mais 1 por cada vaza extra. Se falhares, perdes 10 pontos por vaza pedida. Cumprir um Nulo vale 100 pontos; falhá-lo custa 100. A primeira equipa a chegar aos 500 ganha!",
 "Выполните заказ и получите 10 очков за каждую заказанную взятку плюс 1 за каждую лишнюю. Не выполните — потеряете 10 очков за каждую заказанную взятку. Выполненный Ноль стоит 100 очков; проваленный обходится в 100. Побеждает первая команда, набравшая 500!",
 "Klara ditt bud för 10 poäng per budat stick, plus 1 för varje överstick. Klarar du det inte förlorar du 10 poäng per budat stick. Ett klarat Noll ger 100 poäng; ett brutet kostar 100. Första laget till 500 vinner!",
 "Teklifini tutturursan teklif edilen her el için 10 puan, fazladan her el için 1 puan kazanırsın. Tutturamazsan teklif edilen her el için 10 puan kaybedersin. Sıfır'ı tutturmak 100 puan değerindedir; bozmak 100 puana mal olur. 500 puana ilk ulaşan takım kazanır!",
 "Đạt cược để được 10 điểm cho mỗi lượt đã cược, cộng 1 điểm cho mỗi lượt dư. Không đạt cược, bạn mất 10 điểm cho mỗi lượt đã cược. Đạt Không được 100 điểm; phá vỡ thì mất 100. Đội đầu tiên đạt 500 điểm sẽ thắng!",
 "达成叫牌可得每叫一墩 10 分，每多拿一墩再加 1 分。未达成则每叫一墩扣 10 分。零墩达成得 100 分，失败扣 100 分。最先到达 500 分的队伍获胜！",
 "達成叫牌可得每叫一墩 10 分，每多拿一墩再加 1 分。未達成則每叫一墩扣 10 分。零墩達成得 100 分，失敗扣 100 分。最先到達 500 分的隊伍獲勝！"))

# de-CH: ss instead of ß everywhere
for e in E.values():
    e["localizations"]["de-CH"] = swiss(e["localizations"]["de-CH"])

json.dump(E, open(__file__.replace("_build.py", "_entries.json"), "w", encoding="utf-8"), ensure_ascii=False, indent=2)
print(len(E), "keys")

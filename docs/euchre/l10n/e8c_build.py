"""Builds e8c_entries.json (E8c: Euchre rules-page keys from RulesView.swift) for merge_strings.py.

Vocabulary is reused from E8a/E8b and Spades S8c: trump words per language (da/nb/sv trumf, de Trumpf, es triunfo, fi valtti,
fr atout, it briscola, ja 切り札, ko 으뜸패, nl troef, pl atut, pt trunfo, ru козырь, tr koz, vi chủ bài, zh 将牌/將牌, hi तुरुप),
the S8c trick/follow-suit wording, the E8a `Go alone`/`Order up`/pass words. "Bower" has no equivalent, so it stays a loanword
(ja/ko/zh/ru/hi transliterated) with the jack described beside it.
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

add("Euchre Rules", "Rules screen title for Euchre", row(
 "Euchre-regler","Euchre-Regeln","Euchre-Regeln","Reglas del Euchre","Euchren säännöt","Règles de l'Euchre","Euchre के नियम","Regole dell'Euchre","Euchreのルール","Euchre 규칙","Euchre-regler","Spelregels Euchre","Zasady Euchre","Regras de Euchre","Regras de Euchre","Правила Euchre","Regler för Euchre","Euchre Kuralları","Luật Chơi Euchre","Euchre 规则","Euchre 規則"))

add("Choosing Trump", "Euchre rules page title: the bidding phase where players order up or name the trump suit", row(
 "Valg af trumf","Trumpf wählen","Trumpf wählen","Elegir el triunfo","Valtin valinta","Choisir l'atout","तुरुप चुनना","Scegliere la briscola","切り札を決める","으뜸패 정하기","Valg av trumf","Troef kiezen","Wybór atutu","Escolher o Trunfo","Escolher o Trunfo","Выбор козыря","Välja trumf","Koz Seçimi","Chọn Chủ Bài","选择将牌","選擇將牌"))

DEAL = "Four players in two teams play with a 24-card deck (9 through Ace). Each player gets 5 cards and one card is turned face up."
add(DEAL, "Euchre rules page: the deal, teams and the 24-card deck", row(
 "Fire spillere på to hold spiller med et spil med 24 kort (fra 9 til es). Hver spiller får 5 kort, og ét kort vendes med billedsiden opad.",
 "Vier Spieler in zwei Teams spielen mit einem Blatt aus 24 Karten (von der 9 bis zum Ass). Jeder Spieler bekommt 5 Karten und eine Karte wird aufgedeckt.",
 "Vier Spieler in zwei Teams spielen mit einem Blatt aus 24 Karten (von der 9 bis zum Ass). Jeder Spieler bekommt 5 Karten und eine Karte wird aufgedeckt.",
 "Cuatro jugadores en dos equipos juegan con una baraja de 24 cartas (del 9 al as). Cada jugador recibe 5 cartas y se descubre una carta.",
 "Neljä pelaajaa kahdessa joukkueessa pelaa 24 kortin pakalla (9:stä ässään). Jokainen saa 5 korttia, ja yksi kortti käännetään kuvapuoli ylöspäin.",
 "Quatre joueurs répartis en deux équipes jouent avec un jeu de 24 cartes (du 9 à l'as). Chaque joueur reçoit 5 cartes et une carte est retournée face visible.",
 "दो टीमों में चार खिलाड़ी 24 पत्तों की गड्डी (9 से इक्का तक) से खेलते हैं। हर खिलाड़ी को 5 पत्ते मिलते हैं और एक पत्ता सीधा पलटा जाता है।",
 "Quattro giocatori in due squadre giocano con un mazzo di 24 carte (dal 9 all'asso). Ogni giocatore riceve 5 carte e una carta viene scoperta.",
 "4人が2チームに分かれ、24枚のデッキ（9からエースまで）で遊びます。各プレイヤーに5枚ずつ配られ、1枚が表向きにめくられます。",
 "4명이 2팀으로 나뉘어 24장짜리 덱(9부터 에이스까지)으로 플레이합니다. 각 플레이어에게 카드 5장이 나눠지고, 1장은 앞면이 보이게 뒤집힙니다.",
 "Fire spillere på to lag spiller med en kortstokk på 24 kort (fra 9 til ess). Hver spiller får 5 kort, og ett kort snus med bildesiden opp.",
 "Vier spelers in twee teams spelen met een pak van 24 kaarten (van de 9 tot de aas). Elke speler krijgt 5 kaarten en één kaart wordt open gedraaid.",
 "Czterech graczy w dwóch drużynach gra talią 24 kart (od 9 do asa). Każdy dostaje 5 kart, a jedna karta jest odkrywana.",
 "Quatro jogadores em duas equipes jogam com um baralho de 24 cartas (do 9 ao ás). Cada jogador recebe 5 cartas e uma carta é virada para cima.",
 "Quatro jogadores em duas equipas jogam com um baralho de 24 cartas (do 9 ao ás). Cada jogador recebe 5 cartas e uma carta é virada para cima.",
 "Четыре игрока в двух командах играют колодой из 24 карт (от девятки до туза). Каждому игроку раздают по 5 карт, и одна карта открывается.",
 "Fyra spelare i två lag spelar med en kortlek på 24 kort (från 9 till ess). Varje spelare får 5 kort och ett kort vänds upp.",
 "İki takım hâlinde dört oyuncu, 24 kartlık bir desteyle (9'dan ası'na kadar) oynar. Her oyuncuya 5 kart dağıtılır ve bir kart açılır.",
 "Bốn người chơi chia thành hai đội chơi với bộ bài 24 lá (từ 9 đến Át). Mỗi người được chia 5 lá và một lá được lật ngửa.",
 "4 位玩家分成两队，使用 24 张牌（从 9 到 A）。每人发 5 张牌，并翻开一张牌。",
 "4 位玩家分成兩隊，使用 24 張牌（從 9 到 A）。每人發 5 張牌，並翻開一張牌。"))

TRUMP = "Each player may order up the turned card's suit as trump or pass. If all pass, they may name a different suit. You can go alone without your partner for extra points."
add(TRUMP, "Euchre rules page: two bidding rounds (order up / pass, then name another suit) and going alone", row(
 "Hver spiller kan bede om, at det vendte korts farve bliver trumf, eller passe. Hvis alle passer, kan de vælge en anden farve. Du kan spille alene uden din makker for ekstra point.",
 "Jeder Spieler kann verlangen, dass die Farbe der aufgedeckten Karte Trumpf wird, oder passen. Passen alle, darf eine andere Farbe genannt werden. Du kannst allein ohne deinen Partner spielen und bekommst dafür zusätzliche Punkte.",
 "Jeder Spieler kann verlangen, dass die Farbe der aufgedeckten Karte Trumpf wird, oder passen. Passen alle, darf eine andere Farbe genannt werden. Du kannst allein ohne deinen Partner spielen und bekommst dafür zusätzliche Punkte.",
 "Cada jugador puede pedir que el palo de la carta descubierta sea el triunfo o pasar. Si todos pasan, pueden nombrar otro palo. Puedes jugar solo, sin tu compañero, para conseguir puntos extra.",
 "Jokainen pelaaja voi vaatia käännetyn kortin maan valtiksi tai passata. Jos kaikki passaavat, he voivat valita toisen maan. Voit pelata yksin ilman paria lisäpisteiden toivossa.",
 "Chaque joueur peut faire prendre la carte retournée pour que sa couleur devienne l'atout, ou passer. Si tout le monde passe, on peut nommer une autre couleur. Vous pouvez jouer seul, sans votre partenaire, pour gagner des points supplémentaires.",
 "हर खिलाड़ी पलटे गए पत्ते के रंग को तुरुप बनाने के लिए कह सकता है या पास कर सकता है। अगर सब पास कर दें, तो वे कोई दूसरा रंग चुन सकते हैं। अतिरिक्त अंकों के लिए आप अपने साथी के बिना अकेले खेल सकते हैं।",
 "Ogni giocatore può far prendere il seme della carta scoperta come briscola oppure passare. Se tutti passano, si può dichiarare un altro seme. Puoi giocare da solo, senza il tuo compagno, per ottenere punti extra.",
 "各プレイヤーは、めくられたカードのスートを切り札にするよう指定するか、パスできます。全員がパスしたら、別のスートを切り札に指定できます。パートナーなしで一人で戦うと、追加の点を得られます。",
 "각 플레이어는 뒤집힌 카드의 무늬를 으뜸패로 정하게 하거나 패스할 수 있습니다. 모두 패스하면 다른 무늬를 으뜸패로 지정할 수 있습니다. 파트너 없이 혼자 하면 추가 점수를 얻습니다.",
 "Hver spiller kan be om at fargen på det snudde kortet blir trumf, eller passe. Hvis alle passer, kan de velge en annen farge. Du kan spille alene uten partneren din for ekstra poeng.",
 "Elke speler kan de kleur van de opengedraaide kaart als troef laten oppakken of passen. Passen ze allemaal, dan mag er een andere kleur als troef worden genoemd. Je kunt alleen spelen, zonder je partner, voor extra punten.",
 "Każdy gracz może zażądać, by kolor odkrytej karty został atutem, albo spasować. Jeśli wszyscy spasują, mogą wybrać inny kolor. Możesz grać solo, bez partnera, by zdobyć dodatkowe punkty.",
 "Cada jogador pode mandar pegar o naipe da carta virada como trunfo ou passar. Se todos passarem, podem escolher outro naipe. Você pode jogar sozinho, sem seu parceiro, para ganhar pontos extras.",
 "Cada jogador pode mandar pegar o naipe da carta virada como trunfo ou passar. Se todos passarem, podem escolher outro naipe. Podes jogar sozinho, sem o teu parceiro, para ganhar pontos extra.",
 "Каждый игрок может предложить взять масть открытой карты козырем или спасовать. Если все спасуют, можно назвать другую масть. Вы можете играть соло, без партнёра, ради дополнительных очков.",
 "Varje spelare kan begära att den uppvända kortets färg blir trumf, eller passa. Om alla passar får de välja en annan färg. Du kan spela ensam utan din partner för extra poäng.",
 "Her oyuncu, açılan kartın rengini koz olarak aldırabilir ya da pas geçebilir. Herkes pas geçerse başka bir renk koz olarak seçilebilir. Ekstra puan için ortağın olmadan tek başına oynayabilirsin.",
 "Mỗi người chơi có thể yêu cầu lấy chất của lá bài đã lật làm chủ bài hoặc bỏ lượt. Nếu tất cả đều bỏ lượt, họ có thể chọn một chất khác. Bạn có thể chơi một mình, không có đồng đội, để được thêm điểm.",
 "每位玩家可以让庄家拿起翻开的牌、以它的花色为将牌，也可以过牌。如果所有人都过牌，则可以指定另一种花色。你可以不带搭档单打，赢得额外的分数。",
 "每位玩家可以讓莊家拿起翻開的牌、以它的花色為將牌，也可以過牌。如果所有人都過牌，則可以指定另一種花色。你可以不帶搭檔單打，贏得額外的分數。"))

PLAY = "Follow suit if you can. Trump beats everything, and the Jack of trump (the right bower) and the other Jack of the same color (the left bower) are the two highest trump."
add(PLAY, "Euchre rules page: following suit, trump beats everything, and the right and left bowers", row(
 "Følg farve, hvis du kan. Trumf slår alt, og trumfknægten (højre bower) og den anden knægt i samme farve (rød/sort) (venstre bower) er de to højeste trumfkort.",
 "Bediene die ausgespielte Farbe, wenn du kannst. Trumpf sticht alles, und der Trumpf-Bube (rechter Bower) und der andere Bube gleicher Farbe (Rot/Schwarz) (linker Bower) sind die beiden höchsten Trumpfkarten.",
 "Bediene die ausgespielte Farbe, wenn du kannst. Trumpf sticht alles, und der Trumpf-Bube (rechter Bower) und der andere Bube gleicher Farbe (Rot/Schwarz) (linker Bower) sind die beiden höchsten Trumpfkarten.",
 "Sigue el palo si puedes. El triunfo gana a todo, y la sota del palo de triunfo (el bower derecho) y la otra sota del mismo color (el bower izquierdo) son los dos triunfos más altos.",
 "Tunnusta maa, jos voit. Valtti voittaa kaiken, ja valtin jätkä (oikea bower) sekä toinen samanvärinen jätkä (vasen bower) ovat kaksi korkeinta valttia.",
 "Fournissez la couleur demandée si vous le pouvez. L'atout bat tout, et le valet d'atout (le bower droit) et l'autre valet de même couleur, rouge ou noir (le bower gauche), sont les deux plus hauts atouts.",
 "हो सके तो चले गए रंग का पत्ता डालें। तुरुप हर चीज़ को हराता है, और तुरुप का गुलाम (दायाँ बाउर) और उसी रंग (लाल/काला) का दूसरा गुलाम (बायाँ बाउर) सबसे ऊँचे दो तुरुप हैं।",
 "Rispondi al seme, se puoi. La briscola batte tutto, e il fante di briscola (il bower destro) e l'altro fante dello stesso colore (il bower sinistro) sono le due briscole più alte.",
 "できるならスートにフォローします。切り札はほかのすべてに勝ち、切り札のジャック（ライトバウアー）と同じ色のもう1枚のジャック（レフトバウアー）が、切り札の中で最も強い2枚です。",
 "가능하면 리드된 무늬를 따라 내세요. 으뜸패는 다른 모든 카드를 이기며, 으뜸패 잭(라이트 바워)과 같은 색의 다른 잭(레프트 바워)이 가장 높은 두 장의 으뜸패입니다.",
 "Følg farge hvis du kan. Trumf slår alt, og trumfknekten (høyre bower) og den andre knekten i samme farge (rød/svart) (venstre bower) er de to høyeste trumfkortene.",
 "Bekennen als je kunt. Troef slaat alles, en de boer van troef (de rechter bower) en de andere boer van dezelfde kleur (de linker bower) zijn de twee hoogste troefkaarten.",
 "Dokładaj do koloru, jeśli możesz. Atut bije wszystko, a walet atutowy (prawy bower) i drugi walet tego samego koloru (lewy bower) to dwa najwyższe atuty.",
 "Siga o naipe, se puder. O trunfo vence tudo, e o valete de trunfo (o bower direito) e o outro valete da mesma cor (o bower esquerdo) são os dois trunfos mais altos.",
 "Assiste ao naipe, se puderes. O trunfo vence tudo, e o valete de trunfo (o bower direito) e o outro valete da mesma cor (o bower esquerdo) são os dois trunfos mais altos.",
 "Ходите в масть, если можете. Козырь бьёт всё, а козырной валет (правый бауэр) и другой валет того же цвета (левый бауэр) — два старших козыря.",
 "Bekänn färg om du kan. Trumf slår allt, och trumfknekten (höger bower) och den andra knekten i samma färg (röd/svart) (vänster bower) är de två högsta trumfkorten.",
 "Yapabiliyorsan renge uy. Koz her şeyi yener; koz valesi (sağ bower) ile aynı renkteki diğer vale (sol bower) en yüksek iki koz kartıdır.",
 "Hãy đánh theo chất nếu có thể. Chủ bài thắng tất cả, và lá J chủ bài (bower phải) cùng lá J còn lại cùng màu (bower trái) là hai lá chủ bài cao nhất.",
 "能跟就跟出首家所出的花色。将牌大过一切，将牌的 J（右鲍尔）和同颜色的另一张 J（左鲍尔）是最大的两张将牌。",
 "能跟就跟出首家所出的花色。將牌大過一切，將牌的 J（右鮑爾）和同顏色的另一張 J（左鮑爾）是最大的兩張將牌。"))

WIN = "The team that picks trump needs 3 of the 5 tricks: 1 point, or 2 for all 5. If they fall short they're 'euchred' and the other team gets 2. First to 10 points wins!"
add(WIN, "Euchre rules page: the team that named trump needs 3 of 5 tricks; falling short is being euchred; first to 10 wins", row(
 "Holdet, der vælger trumf, skal tage 3 af de 5 stik: 1 point, eller 2 for alle 5. Klarer de det ikke, er de 'slået' (euchred), og det andet hold får 2. Første hold til 10 point vinder!",
 "Das Team, das Trumpf wählt, braucht 3 der 5 Stiche: 1 Punkt, oder 2 für alle 5. Schafft es das nicht, ist es „geschlagen“ (euchred) und das andere Team bekommt 2. Wer zuerst 10 Punkte hat, gewinnt!",
 "Das Team, das Trumpf wählt, braucht 3 der 5 Stiche: 1 Punkt, oder 2 für alle 5. Schafft es das nicht, ist es „geschlagen“ (euchred) und das andere Team bekommt 2. Wer zuerst 10 Punkte hat, gewinnt!",
 "El equipo que elige el triunfo necesita 3 de las 5 bazas: 1 punto, o 2 si se lleva las 5. Si se queda corto, queda 'euchred' y el otro equipo recibe 2. ¡El primero en llegar a 10 puntos gana!",
 "Valtin valinnut joukkue tarvitsee 3 viidestä lyönnistä: 1 pisteen, tai 2 pistettä kaikista 5:stä. Jos se jää vajaaksi, joukkue on 'euchred' ja toinen joukkue saa 2. Ensimmäinen 10 pisteeseen yltävä voittaa!",
 "L'équipe qui choisit l'atout doit faire 3 des 5 plis : 1 point, ou 2 pour les 5. Si elle échoue, elle est « euchred » et l'autre équipe marque 2. La première équipe à 10 points gagne !",
 "तुरुप चुनने वाली टीम को 5 में से 3 चालें चाहिए: 1 अंक, या पाँचों के लिए 2। अगर वह पीछे रह जाए तो 'Euchred' हो जाती है और दूसरी टीम को 2 अंक मिलते हैं। 10 अंक तक पहुँचने वाली पहली टीम जीतती है!",
 "La squadra che sceglie la briscola deve fare 3 prese su 5: 1 punto, o 2 per tutte e 5. Se non ci riesce, è 'euchred' e l'altra squadra ne ottiene 2. La prima squadra a 10 punti vince!",
 "切り札を決めたチームは5トリック中3トリックを取る必要があります。1点、5トリック全部なら2点です。届かなかった場合は「Euchred」となり、相手チームが2点を得ます。先に10点に到達したチームの勝ちです！",
 "으뜸패를 정한 팀은 5트릭 중 3트릭을 가져가야 합니다. 1점, 5트릭 전부면 2점입니다. 부족하면 'Euchred'가 되어 상대 팀이 2점을 얻습니다. 먼저 10점에 도달하는 팀이 승리합니다!",
 "Laget som velger trumf, må ta 3 av de 5 stikkene: 1 poeng, eller 2 for alle 5. Klarer de det ikke, er de 'slått' (euchred), og det andre laget får 2. Første lag til 10 poeng vinner!",
 "Het team dat troef kiest, moet 3 van de 5 slagen halen: 1 punt, of 2 voor alle 5. Lukt dat niet, dan is het 'euchred' en krijgt het andere team 2. Het eerste team met 10 punten wint!",
 "Drużyna, która wybiera atut, musi wziąć 3 z 5 lew: 1 punkt, a za wszystkie 5 – 2. Jeśli jej się nie uda, jest 'euchred', a druga drużyna dostaje 2. Wygrywa pierwsza drużyna, która osiągnie 10 punktów!",
 "O time que escolhe o trunfo precisa de 3 das 5 vazas: 1 ponto, ou 2 por todas as 5. Se não conseguir, fica 'euchred' e o outro time ganha 2. O primeiro time a chegar a 10 pontos vence!",
 "A equipa que escolhe o trunfo precisa de 3 das 5 vazas: 1 ponto, ou 2 por todas as 5. Se não conseguir, fica 'euchred' e a outra equipa ganha 2. A primeira equipa a chegar aos 10 pontos ganha!",
 "Команде, выбравшей козырь, нужно взять 3 из 5 взяток: 1 очко, а за все 5 — 2. Если ей не хватило, она «Euchred», и другая команда получает 2. Побеждает первая команда, набравшая 10 очков!",
 "Laget som väljer trumf måste ta 3 av de 5 sticken: 1 poäng, eller 2 för alla 5. Klarar de det inte är de 'slagna' (euchred) och det andra laget får 2. Första laget till 10 poäng vinner!",
 "Koz seçen takımın 5 elden 3'ünü alması gerekir: 1 puan, 5 elin hepsi için 2 puan. Yetişemezse 'euchred' olur ve diğer takım 2 puan alır. 10 puana ilk ulaşan takım kazanır!",
 "Đội chọn chủ bài cần ăn 3 trong 5 lượt: được 1 điểm, hoặc 2 điểm nếu ăn cả 5. Nếu không đủ, đội đó bị 'euchred' và đội kia được 2 điểm. Đội đầu tiên đạt 10 điểm sẽ thắng!",
 "选择将牌的队伍需要拿下 5 墩中的 3 墩：得 1 分，如果拿下全部 5 墩则得 2 分。如果没达成，就是“Euchred”，对方队伍得 2 分。最先到达 10 分的队伍获胜！",
 "選擇將牌的隊伍需要拿下 5 墩中的 3 墩：得 1 分，如果拿下全部 5 墩則得 2 分。如果沒達成，就是「Euchred」，對方隊伍得 2 分。最先到達 10 分的隊伍獲勝！"))

# de-CH: ss instead of ß everywhere
for e in E.values():
    e["localizations"]["de-CH"] = swiss(e["localizations"]["de-CH"])

json.dump(E, open(__file__.replace("_build.py", "_entries.json"), "w", encoding="utf-8"), ensure_ascii=False, indent=2)
print(len(E), "keys")

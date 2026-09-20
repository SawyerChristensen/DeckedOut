"""Builds h8c_entries.json (H8c: Hearts rules-page keys from RulesView.swift) for merge_strings.py.

Vocabulary is reused from H8a/H8b and Spades S8c: the `Hearts` game name per language (as in the H8a captions), the
Spades trick/suit words, "shoot the moon" as in H8b, and the H8a give/hand-over verb for the pass.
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

add("Hearts Rules", "Rules screen title for Hearts", row(
 "Hjerter regler","Herz-Regeln","Herz-Regeln","Reglas de Corazones","Hertan säännöt","Règles des Cœurs","पान के नियम","Regole di Cuori","ハートのルール","하트 규칙","Hjerter-regler","Spelregels Harten","Zasady Kierek","Regras de Copas","Regras de Copas","Правила Червей","Regler för Hjärter","Kupa Kuralları","Luật Chơi Bài Cơ","红桃牌规则","紅心牌規則"))

add("Passing", "Hearts rules page title: the phase where each player hands 3 cards to another player before play", row(
 "Kortudveksling","Das Weitergeben","Das Weitergeben","Pasar cartas","Korttien anto","Les échanges","पत्ते देना","Il passaggio","カードを渡す","카드 넘기기","Kortutveksling","Doorgeven","Przekazywanie kart","A Troca de Cartas","A Troca de Cartas","Передача карт","Kortbyte","Kart Verme","Chuyển Bài","传牌","傳牌"))

DEAL = "Each of the 4 players is dealt 13 cards. Everyone plays for themselves — the goal is to take as few points as possible."
add(DEAL, "Hearts rules page: the deal and the goal (no partnerships)", row(
 "Hver af de 4 spillere får 13 kort. Alle spiller for sig selv – målet er at tage så få point som muligt.",
 "Jeder der 4 Spieler erhält 13 Karten. Jeder spielt für sich – das Ziel ist, so wenige Punkte wie möglich zu bekommen.",
 "Jeder der 4 Spieler erhält 13 Karten. Jeder spielt für sich – das Ziel ist, so wenige Punkte wie möglich zu bekommen.",
 "A cada uno de los 4 jugadores se le reparten 13 cartas. Cada uno juega por su cuenta: el objetivo es llevarse el menor número de puntos posible.",
 "Jokaiselle neljästä pelaajasta jaetaan 13 korttia. Jokainen pelaa itselleen – tavoitteena on ottaa mahdollisimman vähän pisteitä.",
 "Chacun des 4 joueurs reçoit 13 cartes. Chacun joue pour soi : le but est de prendre le moins de points possible.",
 "4 खिलाड़ियों में से हर एक को 13 पत्ते बाँटे जाते हैं। हर कोई अपने लिए खेलता है — लक्ष्य कम से कम अंक लेना है।",
 "A ciascuno dei 4 giocatori vengono distribuite 13 carte. Ognuno gioca per sé: l'obiettivo è prendere meno punti possibile.",
 "4人のプレイヤー全員に13枚ずつカードが配られます。全員が個人戦で、できるだけ点を取らないことが目標です。",
 "4명의 플레이어 각자에게 카드 13장이 나눠집니다. 모두 각자 플레이하며, 최대한 적은 점수를 받는 것이 목표입니다.",
 "Hver av de 4 spillerne får 13 kort. Alle spiller for seg selv – målet er å ta så få poeng som mulig.",
 "Elk van de 4 spelers krijgt 13 kaarten. Iedereen speelt voor zichzelf – het doel is zo min mogelijk punten te halen.",
 "Każdy z 4 graczy dostaje 13 kart. Każdy gra na własną rękę – celem jest wzięcie jak najmniejszej liczby punktów.",
 "Cada um dos 4 jogadores recebe 13 cartas. Cada um joga por si — o objetivo é fazer o menor número de pontos possível.",
 "Cada um dos 4 jogadores recebe 13 cartas. Cada um joga por si — o objetivo é fazer o menor número de pontos possível.",
 "Каждому из 4 игроков раздают по 13 карт. Каждый играет сам за себя — цель в том, чтобы взять как можно меньше очков.",
 "Var och en av de 4 spelarna får 13 kort. Alla spelar för sig själva – målet är att ta så få poäng som möjligt.",
 "4 oyuncunun her birine 13 kart dağıtılır. Herkes kendi başına oynar; amaç mümkün olduğunca az puan almaktır.",
 "Mỗi người trong 4 người chơi được chia 13 lá bài. Ai cũng chơi cho mình — mục tiêu là ăn càng ít điểm càng tốt.",
 "4 位玩家每人发 13 张牌。每人各自为战，目标是尽量少拿分。",
 "4 位玩家每人發 13 張牌。每人各自為戰，目標是盡量少拿分。"))

PASS = "Pick 3 cards to pass to another player. You pass left, then right, then across, and then hold and keep your hand."
add(PASS, "Hearts rules page: the 4-hand passing cycle (left, right, across, hold)", row(
 "Vælg 3 kort, du vil give videre til en anden spiller. Du giver til venstre, så til højre, så over bordet, og derefter beholder du din hånd.",
 "Wähle 3 Karten, die du an einen anderen Spieler weitergibst. Du gibst erst nach links, dann nach rechts, dann gegenüber und behältst danach deine Hand.",
 "Wähle 3 Karten, die du an einen anderen Spieler weitergibst. Du gibst erst nach links, dann nach rechts, dann gegenüber und behältst danach deine Hand.",
 "Elige 3 cartas para pasar a otro jugador. Pasas a la izquierda, luego a la derecha, luego al de enfrente, y después te quedas con tu mano.",
 "Valitse 3 korttia annettavaksi toiselle pelaajalle. Annat ensin vasemmalle, sitten oikealle, sitten vastapäätä, ja sen jälkeen pidät kätesi.",
 "Choisissez 3 cartes à donner à un autre joueur. Vous donnez à gauche, puis à droite, puis en face, puis vous gardez votre main.",
 "किसी दूसरे खिलाड़ी को देने के लिए 3 पत्ते चुनें। आप पहले बाईं ओर, फिर दाईं ओर, फिर सामने वाले को देते हैं, और उसके बाद अपना हाथ रखते हैं।",
 "Scegli 3 carte da passare a un altro giocatore. Passi a sinistra, poi a destra, poi di fronte, e infine tieni la tua mano.",
 "ほかのプレイヤーに渡すカードを3枚選びます。左、右、向かいの順に渡し、その次は渡さずに手札をそのまま使います。",
 "다른 플레이어에게 넘길 카드 3장을 고르세요. 왼쪽, 오른쪽, 맞은편 순서로 넘기고, 그다음에는 넘기지 않고 패를 그대로 씁니다.",
 "Velg 3 kort du vil gi til en annen spiller. Du gir til venstre, så til høyre, så over bordet, og deretter beholder du hånden.",
 "Kies 3 kaarten om aan een andere speler door te geven. Je geeft eerst naar links, dan naar rechts, dan naar de overkant, en daarna hou je je hand.",
 "Wybierz 3 karty, które przekażesz innemu graczowi. Przekazujesz kolejno w lewo, w prawo i naprzeciw, a potem zatrzymujesz swoje karty.",
 "Escolha 3 cartas para passar a outro jogador. Você passa para a esquerda, depois para a direita, depois para a frente, e então segura a sua mão.",
 "Escolhe 3 cartas para passar a outro jogador. Passas para a esquerda, depois para a direita, depois para a frente, e depois ficas com a tua mão.",
 "Выберите 3 карты, чтобы передать другому игроку. Сначала вы передаёте налево, затем направо, затем напротив, а потом оставляете карты себе.",
 "Välj 3 kort att ge till en annan spelare. Du ger först åt vänster, sedan åt höger, sedan över bordet, och därefter behåller du din hand.",
 "Başka bir oyuncuya vermek için 3 kart seç. Önce sola, sonra sağa, sonra karşıya verirsin, ardından elini olduğu gibi tutarsın.",
 "Chọn 3 lá bài để chuyển cho người chơi khác. Bạn chuyển sang trái, rồi sang phải, rồi sang đối diện, sau đó giữ nguyên bài của mình.",
 "选 3 张牌传给另一位玩家。依次向左、向右、向对面传，然后一轮不传，保留手牌。",
 "選 3 張牌傳給另一位玩家。依序向左、向右、向對面傳，然後一輪不傳，保留手牌。"))

PLAY = "The 2 of clubs leads. Follow the suit led if you can; the highest card of that suit wins the trick. Hearts can't be led until one has been played."
add(PLAY, "Hearts rules page: the 2 of clubs leads, following suit, and hearts can't be led until broken", row(
 "Klør 2 spilles ud først. Følg den udspillede farve, hvis du kan; det højeste kort i den farve tager stikket. Hjerter kan ikke spilles ud, før en hjerter er blevet spillet.",
 "Kreuz 2 kommt zuerst raus. Bediene die ausgespielte Farbe, wenn du kannst; die höchste Karte dieser Farbe gewinnt den Stich. Herz darf erst ausgespielt werden, wenn schon einmal Herz gespielt wurde.",
 "Kreuz 2 kommt zuerst raus. Bediene die ausgespielte Farbe, wenn du kannst; die höchste Karte dieser Farbe gewinnt den Stich. Herz darf erst ausgespielt werden, wenn schon einmal Herz gespielt wurde.",
 "Sale el 2 de tréboles. Sigue el palo que salió si puedes; la carta más alta de ese palo gana la baza. No se puede salir con corazones hasta que se haya jugado alguno.",
 "Ristikakkonen aloittaa. Tunnusta pelattu maa, jos voit; kyseisen maan korkein kortti vie lyönnin. Herttaa ei saa pelata aloituskortiksi, ennen kuin hertta on pelattu.",
 "Le 2 de trèfle ouvre. Fournissez la couleur demandée si vous le pouvez ; la plus haute carte de cette couleur remporte le pli. On ne peut pas entamer à cœur tant qu'un cœur n'a pas été joué.",
 "चिड़ी की दुक्की से शुरुआत होती है। हो सके तो चले गए रंग का पत्ता डालें; उस रंग का सबसे ऊँचा पत्ता चाल जीतता है। जब तक पान का पत्ता न चला जाए, पान से शुरुआत नहीं की जा सकती।",
 "Esce il 2 di fiori. Rispondi al seme uscito, se puoi; la carta più alta di quel seme vince la presa. Non si può uscire con cuori finché non ne è stata giocata una.",
 "最初はクラブの2からです。出されたスートにフォローできるなら従い、そのスートで最も強いカードがトリックを取ります。ハートが1度出るまで、ハートでリードすることはできません。",
 "클럽 2로 시작합니다. 가능하면 리드된 무늬를 따라 내세요. 그 무늬에서 가장 높은 카드가 트릭을 가져갑니다. 하트가 한 번 나오기 전에는 하트로 리드할 수 없습니다.",
 "Kløver 2 spilles ut først. Følg den utspilte fargen hvis du kan; det høyeste kortet i den fargen tar stikket. Hjerter kan ikke spilles ut før en hjerter er spilt.",
 "Klaveren 2 komt als eerste uit. Bekennen als je kunt; de hoogste kaart van de uitgekomen kleur wint de slag. Je mag pas met harten uitkomen als er harten is gespeeld.",
 "Rozpoczyna dwójka trefl. Dokładaj do koloru wyjścia, jeśli możesz; najwyższa karta tego koloru bierze lewę. Nie można wychodzić w kiery, dopóki żadna kier nie została zagrana.",
 "O 2 de paus abre a jogada. Siga o naipe jogado, se puder; a carta mais alta desse naipe vence a vaza. Não é possível abrir com copas até que uma tenha sido jogada.",
 "O 2 de paus abre. Assiste ao naipe jogado, se puderes; a carta mais alta desse naipe ganha a vaza. Não se pode abrir com copas até ser jogada uma.",
 "Первым ходит двойка треф. Ходите в масть, если можете; старшая карта этой масти берёт взятку. Заходить с червей можно только после того, как червы уже были сыграны.",
 "Klöver 2 spelas ut först. Bekänn färg om du kan; det högsta kortet i den färgen tar sticket. Hjärter får inte spelas ut förrän en hjärter har spelats.",
 "Sinek ikilisi açar. Yapabiliyorsan açılan renge uy; o renkteki en yüksek kart eli alır. Bir kupa oynanmadan kupayla açılış yapılamaz.",
 "Lá 2 chuồn đi đầu tiên. Hãy đánh theo chất của lá được đánh ra nếu có thể; lá cao nhất của chất đó thắng lượt. Không thể đánh cơ đầu lượt cho đến khi đã có một lá cơ được đánh.",
 "由梅花 2 先出。能跟就跟出首家所出的花色，该花色中最大的牌赢得这一墩。在有人出过红桃之前，不能用红桃领出。",
 "由梅花 2 先出。能跟就跟出首家所出的花色，該花色中最大的牌贏得這一墩。在有人出過紅心之前，不能用紅心領出。"))

WIN = "Every heart is 1 point and the Queen of Spades is 13. Take all of them and you 'shoot the moon': you score 0 and everyone else gets 26. When someone reaches 100, the lowest score wins!"
add(WIN, "Hearts rules page: point values, shooting the moon, and the lowest-score-wins ending", row(
 "Hver hjerter er 1 point, og spar dame er 13. Tager du dem alle, 'skyder du månen': du får 0 point, og alle andre får 26. Når nogen når 100, vinder den laveste score!",
 "Jedes Herz zählt 1 Punkt, die Pik-Dame 13. Nimmst du alle, „schießt du den Mond“: Du bekommst 0 Punkte und alle anderen 26. Sobald jemand 100 erreicht, gewinnt die niedrigste Punktzahl!",
 "Jedes Herz zählt 1 Punkt, die Pik-Dame 13. Nimmst du alle, „schießt du den Mond“: Du bekommst 0 Punkte und alle anderen 26. Sobald jemand 100 erreicht, gewinnt die niedrigste Punktzahl!",
 "Cada corazón vale 1 punto y la dama de picas vale 13. Si te las llevas todas, 'disparas a la luna': tú sumas 0 y los demás reciben 26. ¡Cuando alguien llega a 100, gana quien tenga menos puntos!",
 "Jokainen hertta on 1 piste ja patarouva 13. Jos otat ne kaikki, 'ammut kuuhun': saat 0 pistettä ja kaikki muut saavat 26. Kun joku yltää 100:aan, pienimmän pistemäärän pelaaja voittaa!",
 "Chaque cœur vaut 1 point et la dame de pique 13. Prenez-les tous et vous « décrochez la lune » : vous marquez 0 et tous les autres 26. Quand quelqu'un atteint 100, le score le plus bas gagne !",
 "हर पान 1 अंक का है और हुकुम की बेगम 13 अंक की। सभी ले लें तो आप 'चाँद पर निशाना लगाते' हैं: आपके 0 अंक और बाकी सबके 26 अंक। जब कोई 100 पर पहुँचता है, तो सबसे कम अंक वाला जीतता है!",
 "Ogni cuore vale 1 punto e la donna di picche 13. Prendile tutte e 'spari alla luna': tu fai 0 punti e tutti gli altri 26. Quando qualcuno arriva a 100, vince il punteggio più basso!",
 "ハートは1枚1点、スペードのクイーンは13点です。すべて取ると「ムーンシュート」成功で、自分は0点、ほかの全員が26点になります。誰かが100点に達したら、最も点の低い人の勝ちです！",
 "하트 한 장은 1점, 스페이드 퀸은 13점입니다. 전부 가져가면 '슈팅 더 문'에 성공해 자신은 0점, 나머지 모두는 26점을 받습니다. 누군가 100점에 도달하면 가장 낮은 점수가 승리합니다!",
 "Hvert hjerter er 1 poeng, og spardame er 13. Tar du alle, «skyter du månen»: du får 0 poeng og alle andre får 26. Når noen når 100, vinner den laveste poengsummen!",
 "Elke harten is 1 punt en de schoppenvrouw is 13. Haal je ze allemaal, dan 'schiet je naar de maan': jij krijgt 0 punten en alle anderen 26. Zodra iemand 100 bereikt, wint de laagste score!",
 "Każda kier to 1 punkt, a dama pik to 13. Weź wszystkie, a „strzelisz w księżyc”: ty dostajesz 0 punktów, a wszyscy inni po 26. Gdy ktoś osiągnie 100, wygrywa najniższy wynik!",
 "Cada carta de copas vale 1 ponto e a dama de espadas vale 13. Faça todos e você 'atira na lua': você marca 0 e todos os outros recebem 26. Quando alguém chegar a 100, vence a menor pontuação!",
 "Cada carta de copas vale 1 ponto e a dama de espadas vale 13. Se as ganhares todas, 'atiras à lua': marcas 0 e todos os outros recebem 26. Quando alguém chegar aos 100, ganha a pontuação mais baixa!",
 "Каждая червовая карта — 1 очко, а пиковая дама — 13. Заберите все, и вы «стреляете в Луну»: вы получаете 0, а все остальные — по 26. Когда кто-то набирает 100, побеждает наименьший счёт!",
 "Varje hjärter är 1 poäng och spader dam är 13. Tar du alla 'skjuter du månen': du får 0 poäng och alla andra får 26. När någon når 100 vinner den lägsta poängen!",
 "Her kupa 1 puan, maça kızı 13 puandır. Hepsini alırsan 'ayı vurursun': sen 0 puan alırsın, diğer herkes 26 alır. Biri 100'e ulaştığında en düşük puan kazanır!",
 "Mỗi lá cơ là 1 điểm và đầm bích là 13 điểm. Ăn hết tất cả và bạn 'bắn trúng mặt trăng': bạn được 0 điểm còn mọi người khác bị 26. Khi có người đạt 100 điểm, điểm thấp nhất thắng!",
 "每张红桃 1 分，黑桃 Q 13 分。全部拿下就是“射月”：你得 0 分，其他人各得 26 分。有人达到 100 分时，得分最低者获胜！",
 "每張紅心 1 分，黑桃 Q 13 分。全部拿下就是「射月」：你得 0 分，其他人各得 26 分。有人達到 100 分時，得分最低者獲勝！"))

# de-CH: ss instead of ß everywhere
for e in E.values():
    e["localizations"]["de-CH"] = swiss(e["localizations"]["de-CH"])

json.dump(E, open(__file__.replace("_build.py", "_entries.json"), "w", encoding="utf-8"), ensure_ascii=False, indent=2)
print(len(E), "keys")

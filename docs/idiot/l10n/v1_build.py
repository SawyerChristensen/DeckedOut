"""Builds v1_entries.json (V1: the Vändtia variant's new keys, 21 languages, for merge_strings.py) and v1_ar_entries.json
(the same keys in Arabic, for docs/localization/arabic-rtl/tools/add_language.py, run after the merge creates the keys).

Six keys: the variant's name, its last-place message, the VoiceOver hint for picking up the pile by choice, and three
rules pages (deal, play, how to lose). Each rules page is the matching Idiot page (I8c, AR8) with only the Vändtia
difference changed, so the vocabulary is I8b/I8c's: each language's face-up/face-down card words, its `Pick up the
pile` word for the pile, and its draw-pile phrasing. "Vändtia" is a proper name kept as is in every language, like the
Crazy 8s variants Mau-Mau/Switch/Pesten (Latin script in ar/hi/ja/ko too). The last-place message avoids gendered
forms where the language allows (de, fr, it, pl). Flag for native-speaker review as earlier batches were.
"""
import json, os

HERE = os.path.dirname(os.path.abspath(__file__))
L = ["da","de","de-CH","es","fi","fr","hi","it","ja","ko","nb","nl","pl","pt-BR","pt-PT","ru","sv","tr","vi","zh-Hans","zh-Hant"]

def by20(*v):  # de-CH shares the de value (none of these use ß)
    assert len(v) == 20, len(v)
    v = list(v)
    v.insert(2, v[1])
    return dict(zip(L, v))

E, AR = {}, {}
def add(key, comment, vals, ar):
    E[key] = {"comment": comment, "localizations": vals}
    AR[key] = ar

add("Vändtia", "Game title for the Swedish Vändtia variant of Idiot (a proper name, kept as is)",
    dict.fromkeys(L, "Vändtia"), "Vändtia")

add("You finished last!", "Vändtia (Swedish Idiot) win screen message when the local player is the last one left holding cards", by20(
 "Du blev sidst!","Du hast den letzten Platz belegt!","¡Quedaste en último lugar!","Jäit viimeiseksi!","Vous terminez à la dernière place !",
 "आप आखिरी स्थान पर रहे!","Hai chiuso all'ultimo posto!","あなたが最下位です！","당신이 꼴찌입니다!","Du ble sist!",
 "Je bent als laatste geëindigd!","Kończysz na ostatnim miejscu!","Você ficou em último lugar!","Ficaste em último lugar!","Вы на последнем месте!",
 "Du kom sist!","Sonuncu oldun!","Bạn về cuối cùng!","你是最后一名！","您是最後一名！"),
 "لقد حللت في المركز الأخير!")

add("Takes the whole pile into your hand instead of playing.", "Vändtia (Swedish Idiot) VoiceOver hint for the button that picks up the pile by choice", by20(
 "Tager hele bunken op på hånden i stedet for at spille.","Nimmt den ganzen Stapel auf die Hand, statt zu spielen.","Recoge toda la pila en tu mano en lugar de jugar.",
 "Nostaa koko pinon käteesi pelaamisen sijaan.","Ramasse toute la pile dans votre main au lieu de jouer.","चलने के बजाय पूरा ढेर आपके हाथ में ले लेता है।",
 "Raccoglie tutta la pila nella tua mano invece di giocare.","カードを出す代わりに、場札をすべて手札に取ります。","카드를 내는 대신 더미 전체를 손으로 가져옵니다.",
 "Tar hele bunken opp på hånden i stedet for å spille.","Pakt de hele stapel op in je hand in plaats van te spelen.","Bierze cały stos na rękę zamiast zagrywać.",
 "Pega a pilha toda para a sua mão em vez de jogar.","Apanha a pilha toda para a tua mão em vez de jogar.","Забирает всю стопку в руку вместо хода.",
 "Tar upp hela högen på handen i stället för att spela.","Oynamak yerine yığının tamamını eline alır.","Nhặt cả chồng bài lên tay thay vì đánh.",
 "不出牌，改为把整个牌堆拿到手里。","不出牌，改為把整個牌堆拿到手裡。"),
 "يأخذ الكومة بأكملها إلى يدك بدلًا من اللعب.")

DEAL = "Everyone gets 3 face-down cards, each with a face-up card on top, and 3 cards in hand. Before play, you may swap your hand cards with your face-up cards."
add(DEAL, "Vändtia (Swedish Idiot) rules page: the deal (3 face-down cards each covered by a face-up card, 3 in hand) and the pre-play swap", by20(
 "Alle får 3 kort med billedsiden nedad, hver med et kort med billedsiden opad ovenpå, og 3 kort på hånden. Før spillet starter kan du bytte dine håndkort med dine kort med billedsiden opad.",
 "Alle bekommen 3 verdeckte Karten mit je einer offenen Karte darauf und 3 Handkarten. Vor dem Spiel darfst du deine Handkarten gegen deine offenen Karten tauschen.",
 "Todos reciben 3 cartas boca abajo, cada una con una carta boca arriba encima, y 3 cartas en la mano. Antes de jugar, puedes intercambiar las cartas de tu mano con las que están boca arriba.",
 "Jokainen saa 3 korttia kuvapuoli alaspäin, jokaisen päälle kortin kuvapuoli ylöspäin, sekä 3 korttia käteen. Ennen peliä voit vaihtaa käsikorttisi kuvapuoli ylöspäin oleviin kortteihisi.",
 "Chacun reçoit 3 cartes face cachée, chacune recouverte d'une carte face visible, et 3 cartes en main. Avant de jouer, vous pouvez échanger les cartes de votre main avec vos cartes face visible.",
 "सभी को 3 उल्टे कार्ड मिलते हैं, हर एक के ऊपर एक सीधा कार्ड, और हाथ में 3 कार्ड। खेल शुरू होने से पहले आप अपने हाथ के कार्ड को अपने सीधे कार्ड से बदल सकते हैं।",
 "Ognuno riceve 3 carte coperte, ciascuna con sopra una carta scoperta, e 3 carte in mano. Prima di giocare puoi scambiare le carte della tua mano con quelle scoperte.",
 "全員に、伏せ札3枚（それぞれの上に表向きの札が1枚ずつ）と手札3枚が配られます。プレイ前に、手札と表向きの札を交換できます。",
 "모두에게 뒤집힌 카드 3장(각각 위에 앞면 카드 1장씩)과 손에 든 카드 3장이 나눠집니다. 플레이 전에 손에 든 카드와 앞면 카드를 서로 바꿀 수 있습니다.",
 "Alle får 3 kort med bildesiden ned, hvert med et kort med bildesiden opp oppå, og 3 kort på hånden. Før spillet starter kan du bytte håndkortene dine med kortene med bildesiden opp.",
 "Iedereen krijgt 3 dichte kaarten met op elk een open kaart, en 3 kaarten in de hand. Voor het spelen mag je je handkaarten ruilen met je open kaarten.",
 "Każdy dostaje 3 karty zakryte, na każdej z nich kartę odkrytą, oraz 3 karty na ręce. Przed grą możesz wymienić karty z ręki na swoje karty odkryte.",
 "Todos recebem 3 cartas viradas para baixo, cada uma coberta por uma carta virada para cima, e 3 cartas na mão. Antes de jogar, você pode trocar as cartas da sua mão pelas cartas viradas para cima.",
 "Todos recebem 3 cartas viradas para baixo, cada uma coberta por uma carta virada para cima, e 3 cartas na mão. Antes de jogar, podes trocar as cartas da tua mão pelas cartas viradas para cima.",
 "Каждому раздают по 3 закрытые карты, на каждую из которых кладут открытую, и 3 карты в руку. Перед игрой можно поменять карты из руки на свои открытые карты.",
 "Alla får 3 kort med framsidan nedåt, vart och ett med ett uppvänt kort ovanpå, och 3 kort på handen. Innan spelet börjar kan du byta dina handkort mot dina uppvända kort.",
 "Herkese 3 kapalı kart, her birinin üstüne birer açık kart ve elde 3 kart verilir. Oyundan önce eldeki kartlarını açık kartlarınla değiştirebilirsin.",
 "Mọi người nhận 3 lá úp, mỗi lá có một lá ngửa đặt lên trên, và 3 lá trên tay. Trước khi chơi, bạn có thể đổi các lá trên tay với các lá ngửa của mình.",
 "每人发 3 张扣着的牌，每张上面各压一张亮出的牌，另有 3 张手牌。开始前，你可以用手牌与亮出的牌互换。",
 "每人發 3 張蓋著的牌，每張上面各壓一張亮出的牌，另有 3 張手牌。開始前，你可以用手牌與亮出的牌互換。"),
 "يحصل كل لاعب على 3 بطاقات مقلوبة، فوق كل منها بطاقة مكشوفة، و3 بطاقات في اليد. قبل بدء اللعب، يمكنك تبديل بطاقات يدك مع بطاقاتك المكشوفة.")

PLAY = "Play one or more cards of the same rank that are equal to or higher than the top of the pile, or pick up the whole pile instead. If you can't play, you must pick it up. Keep 3 cards in hand while there are cards left to draw."
add(PLAY, "Vändtia (Swedish Idiot) rules page: play equal-or-higher cards of one rank or pick up the pile by choice; picking up is forced when nothing plays; refill the hand to 3 while drawing", by20(
 "Spil et eller flere kort af samme værdi, der er lig med eller højere end det øverste kort i bunken, eller tag hele bunken op i stedet. Kan du ikke spille, skal du tage den op. Behold 3 kort på hånden, så længe der er kort tilbage at trække.",
 "Spiele eine oder mehrere Karten gleichen Rangs, die mindestens so hoch sind wie die oberste Karte des Stapels, oder nimm stattdessen den ganzen Stapel auf. Wenn du nicht spielen kannst, musst du ihn aufnehmen. Behalte 3 Karten auf der Hand, solange noch Karten zum Nachziehen da sind.",
 "Juega una o más cartas del mismo valor que igualen o superen la carta de arriba de la pila, o recoge toda la pila en su lugar. Si no puedes jugar, tienes que recogerla. Mantén 3 cartas en la mano mientras queden cartas por robar.",
 "Pelaa yksi tai useampi samanarvoinen kortti, joka on vähintään yhtä korkea kuin pinon päällimmäinen, tai nosta sen sijaan koko pino. Jos et voi pelata, sinun on nostettava se. Pidä kädessäsi 3 korttia, kunhan nostettavaa on vielä jäljellä.",
 "Jouez une ou plusieurs cartes de même rang, égales ou supérieures à celle du dessus de la pile, ou ramassez plutôt toute la pile. Si vous ne pouvez pas jouer, vous devez la ramasser. Gardez 3 cartes en main tant qu'il reste des cartes à piocher.",
 "एक ही रैंक के एक या अधिक कार्ड चलें, जो ढेर के सबसे ऊपर वाले कार्ड के बराबर या उससे ऊँचे हों, या इसके बजाय पूरा ढेर उठा लें। अगर न चल सकें, तो ढेर उठाना ही होगा। जब तक उठाने के लिए कार्ड बचे हों, हाथ में 3 कार्ड रखें।",
 "Gioca una o più carte dello stesso valore, uguali o superiori a quella in cima alla pila, oppure raccogli tutta la pila. Se non puoi giocare, devi raccoglierla. Tieni 3 carte in mano finché ci sono carte da pescare.",
 "場札の一番上と同じか、それより大きい同じランクのカードを1枚以上プレイするか、代わりに場札をすべて取ります。出せないときは場札を取らなければなりません。引くカードが残っている間は、手札を3枚に保ちます。",
 "더미 맨 위 카드와 같거나 더 높은 같은 숫자의 카드를 한 장 이상 내거나, 대신 더미 전체를 가져올 수 있습니다. 낼 수 없으면 더미를 가져와야 합니다. 뽑을 카드가 남아 있는 동안에는 손에 3장을 유지하세요.",
 "Spill ett eller flere kort av samme verdi som er lik eller høyere enn det øverste kortet i bunken, eller ta opp hele bunken i stedet. Kan du ikke spille, må du ta den opp. Behold 3 kort på hånden så lenge det er kort igjen å trekke.",
 "Speel een of meer kaarten van dezelfde waarde die gelijk zijn aan of hoger zijn dan de bovenste kaart van de stapel, of pak in plaats daarvan de hele stapel op. Kun je niet spelen, dan moet je hem oppakken. Houd 3 kaarten in de hand zolang er nog kaarten te trekken zijn.",
 "Zagraj jedną lub więcej kart tej samej wartości, równych lub wyższych od wierzchniej karty stosu, albo zamiast tego weź cały stos. Jeśli nie możesz zagrać, musisz go wziąć. Trzymaj na ręce 3 karty, dopóki zostały karty do dobrania.",
 "Jogue uma ou mais cartas do mesmo valor, iguais ou maiores que a carta do topo da pilha, ou pegue a pilha toda em vez disso. Se não puder jogar, você tem que pegá-la. Mantenha 3 cartas na mão enquanto houver cartas para comprar.",
 "Joga uma ou mais cartas do mesmo valor, iguais ou superiores à carta do topo da pilha, ou apanha antes a pilha toda. Se não puderes jogar, tens de a apanhar. Mantém 3 cartas na mão enquanto houver cartas para comprar.",
 "Сыграйте одну или несколько карт одного ранга, равных верхней карте стопки или выше, или вместо этого возьмите всю стопку. Если не можете сыграть, стопку нужно взять. Пока в колоде остаются карты, держите в руке 3 карты.",
 "Spela ett eller flera kort av samma valör som är lika höga som eller högre än det översta kortet i högen, eller ta upp hela högen i stället. Kan du inte spela måste du ta upp den. Behåll 3 kort på handen så länge det finns kort kvar att dra.",
 "Aynı değerde bir veya daha fazla kart oyna; bunlar yığının üstündeki karta eşit ya da ondan yüksek olmalı. Ya da bunun yerine yığının tamamını al. Oynayamazsan yığını almak zorundasın. Çekilecek kart kaldığı sürece elinde 3 kart tut.",
 "Đánh một hoặc nhiều lá cùng hạng, bằng hoặc cao hơn lá trên cùng của chồng bài, hoặc nhặt cả chồng bài thay vì đánh. Nếu không đánh được, bạn phải nhặt chồng bài. Giữ 3 lá trên tay khi vẫn còn bài để rút.",
 "打出一张或多张点数相同、且不小于牌堆顶牌的牌，或者改为拿起整个牌堆。如果打不出，就必须拿起牌堆。只要还有牌可抽，手里就要保持 3 张牌。",
 "打出一張或多張點數相同、且不小於牌堆頂牌的牌，或者改為拿起整個牌堆。如果打不出，就必須拿起牌堆。只要還有牌可抽，手裡就要保持 3 張牌。"),
 "العب بطاقة واحدة أو أكثر من نفس الرتبة تساوي أو تزيد عن أعلى بطاقة في الكومة، أو التقط الكومة بأكملها بدلًا من ذلك. إذا لم تستطع اللعب، فعليك التقاطها. احتفظ بثلاث بطاقات في يدك ما دام هناك بطاقات متبقية للسحب.")

LOSE = "When your hand is gone, play your face-up cards. Each face-down card turns face up when the card on it is played. The last player with cards loses!"
add(LOSE, "Vändtia (Swedish Idiot) rules page: after the hand, play face-up cards; a face-down card turns face up once the card on it is played (no blind play); the last player holding cards loses", by20(
 "Når din hånd er tom, spiller du dine kort med billedsiden opad. Hvert skjult kort vendes, når kortet ovenpå det bliver spillet. Den sidste spiller med kort taber!",
 "Wenn deine Hand leer ist, spielst du deine offenen Karten aus. Jede verdeckte Karte wird aufgedeckt, sobald die Karte darauf gespielt ist. Wer als Letzter noch Karten hat, verliert!",
 "Cuando te quedes sin cartas en la mano, juega las que están boca arriba. Cada carta boca abajo se da la vuelta cuando se juega la que tiene encima. ¡El último jugador con cartas pierde!",
 "Kun kätesi on tyhjä, pelaa kuvapuoli ylöspäin olevat korttisi. Piilotettu kortti käännetään kuvapuoli ylöspäin, kun sen päällä oleva kortti pelataan. Viimeinen pelaaja, jolla on kortteja, häviää!",
 "Quand votre main est vide, jouez vos cartes face visible. Chaque carte face cachée est retournée dès que la carte posée dessus est jouée. Le dernier joueur qui a encore des cartes perd !",
 "जब आपके हाथ के कार्ड खत्म हो जाएँ, तो अपने सीधे कार्ड चलें। किसी उल्टे कार्ड के ऊपर वाला कार्ड चलते ही वह सीधा हो जाता है। जिस खिलाड़ी के पास सबसे आखिर में कार्ड बचे हों, वह हार जाता है!",
 "Quando hai finito le carte in mano, gioca le carte scoperte. Ogni carta coperta si gira quando viene giocata la carta che ha sopra. L'ultimo giocatore con delle carte perde!",
 "手札がなくなったら、表向きの札を出します。伏せ札は、その上の札が出されると表向きになります。最後までカードが残ったプレイヤーの負けです！",
 "손에 든 카드가 없어지면 앞면 카드를 냅니다. 뒤집힌 카드는 그 위의 카드를 내면 앞면으로 뒤집힙니다. 마지막까지 카드가 남은 플레이어가 집니다!",
 "Når hånden din er tom, spiller du kortene med bildesiden opp. Hvert skjult kort snus når kortet oppå det blir spilt. Den siste spilleren med kort taper!",
 "Als je hand leeg is, speel je je open kaarten. Elke dichte kaart wordt omgedraaid zodra de kaart erop is gespeeld. De laatste speler met kaarten verliest!",
 "Gdy skończą Ci się karty z ręki, zagraj karty odkryte. Każda karta zakryta zostaje odwrócona, gdy zagrasz leżącą na niej kartę. Ostatni gracz z kartami przegrywa!",
 "Quando sua mão acabar, jogue suas cartas viradas para cima. Cada carta virada para baixo é revelada quando a carta em cima dela é jogada. O último jogador com cartas perde!",
 "Quando a tua mão acabar, joga as cartas viradas para cima. Cada carta virada para baixo é revelada quando a carta em cima dela é jogada. O último jogador com cartas perde!",
 "Когда карты в руке закончились, играйте открытые карты. Закрытая карта переворачивается, как только сыграна лежащая на ней карта. Последний игрок, у которого остались карты, проигрывает!",
 "När din hand är slut spelar du dina uppvända kort. Varje nedvänt kort vänds upp när kortet ovanpå det spelas. Den sista spelaren med kort förlorar!",
 "Elindeki kartlar bitince açık kartlarını oyna. Her kapalı kart, üstündeki kart oynandığında açılır. Elinde kart kalan son oyuncu kaybeder!",
 "Khi hết bài trên tay, hãy đánh các lá ngửa. Mỗi lá úp sẽ được lật ngửa khi lá đặt trên nó được đánh ra. Người cuối cùng còn bài sẽ thua!",
 "手牌打完后，打亮出的牌。每张扣着的牌在压在上面的牌打出后翻开。最后一个手里还有牌的玩家输！",
 "手牌打完後，打亮出的牌。每張蓋著的牌在壓在上面的牌打出後翻開。最後一個手裡還有牌的玩家輸！"),
 "عندما تنتهي بطاقات يدك، العب بطاقاتك المكشوفة. تُكشف كل بطاقة مقلوبة عندما تُلعب البطاقة التي فوقها. آخر لاعب يحتفظ ببطاقات يخسر!")

for key, entry in E.items():
    assert set(entry["localizations"]) == set(L), key
json.dump(E, open(os.path.join(HERE, "v1_entries.json"), "w", encoding="utf-8"), ensure_ascii=False, indent=1)
json.dump(AR, open(os.path.join(HERE, "v1_ar_entries.json"), "w", encoding="utf-8"), ensure_ascii=False, indent=1)
print(f"{len(E)} keys -> v1_entries.json, v1_ar_entries.json")

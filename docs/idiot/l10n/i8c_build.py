"""Builds i8c_entries.json (I8c: Idiot rules-page keys from RulesView.swift) for merge_strings.py.

Vocabulary is reused from I8b (pile = each language's `Pick up the pile` word, draw pile = `Draw pile`, face-down = `Face-down cards`),
Cribbage/Spades (hand, rank, "reset"), and Hearts/Euchre H8c/E8c (title shape `<game> Rules`, `How to Win` wording). The game name
"Idiot" stays untranslated, as in I8a. "Burn" (the pile) is each language's verb for setting fire to it; "reset" is "zero/restart".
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

add("Idiot Rules", "Rules screen title for Idiot", by20(
 "Idiot-regler","Idiot-Regeln","Reglas del Idiot","Idiotin säännöt","Règles de l'Idiot","Idiot के नियम","Regole dell'Idiot","Idiotのルール","Idiot 규칙","Idiot-regler","Spelregels Idiot","Zasady Idiota","Regras do Idiot","Regras do Idiot","Правила Idiot","Regler för Idiot","Idiot Kuralları","Luật Chơi Idiot","Idiot 规则","Idiot 規則"))

add("Special Cards", "Idiot rules page title: the 2 (reset) and 10 (burn) cards", by20(
 "Specialkort","Spezialkarten","Cartas especiales","Erikoiskortit","Cartes spéciales","विशेष कार्ड","Carte speciali","特殊カード","특수 카드","Spesialkort","Speciale kaarten","Karty specjalne","Cartas Especiais","Cartas Especiais","Особые карты","Specialkort","Özel Kartlar","Lá Bài Đặc Biệt","特殊牌","特殊牌"))

add("How to Lose", "Idiot rules page title: being the last player holding cards", by20(
 "Sådan taber du","Wie man verliert","Cómo perder","Näin häviät","Comment perdre","कैसे हारें","Come perdere","負け条件","패배 방법","Slik taper du","Hoe te verliezen","Jak przegrać","Como Perder","Como Perder","Как проиграть","Hur man förlorar","Nasıl Kaybedilir","Cách Thua Cuộc","失败方式","失敗方式"))

DEAL = "Everyone gets 3 face-down cards, 3 face-up cards, and 3 cards in hand. Before play, you may swap your hand cards with your face-up cards."
add(DEAL, "Idiot rules page: the deal (3 face-down, 3 face-up, 3 in hand) and the pre-play swap", by20(
 "Alle får 3 kort med billedsiden nedad, 3 kort med billedsiden opad og 3 kort på hånden. Før spillet starter kan du bytte dine håndkort med dine kort med billedsiden opad.",
 "Alle bekommen 3 verdeckte Karten, 3 offene Karten und 3 Handkarten. Vor dem Spiel darfst du deine Handkarten gegen deine offenen Karten tauschen.",
 "Todos reciben 3 cartas boca abajo, 3 cartas boca arriba y 3 cartas en la mano. Antes de jugar, puedes intercambiar las cartas de tu mano con las que están boca arriba.",
 "Jokainen saa 3 korttia kuvapuoli alaspäin, 3 korttia kuvapuoli ylöspäin ja 3 korttia käteen. Ennen peliä voit vaihtaa käsikorttisi kuvapuoli ylöspäin oleviin kortteihisi.",
 "Chacun reçoit 3 cartes face cachée, 3 cartes face visible et 3 cartes en main. Avant de jouer, vous pouvez échanger les cartes de votre main avec vos cartes face visible.",
 "सभी को 3 उल्टे कार्ड, 3 सीधे कार्ड और हाथ में 3 कार्ड मिलते हैं। खेल शुरू होने से पहले आप अपने हाथ के कार्ड को अपने सीधे कार्ड से बदल सकते हैं।",
 "Ognuno riceve 3 carte coperte, 3 carte scoperte e 3 carte in mano. Prima di giocare puoi scambiare le carte della tua mano con quelle scoperte.",
 "全員に、伏せ札3枚、表向きの札3枚、手札3枚が配られます。プレイ前に、手札と表向きの札を交換できます。",
 "모두에게 뒤집힌 카드 3장, 앞면 카드 3장, 손에 든 카드 3장이 나눠집니다. 플레이 전에 손에 든 카드와 앞면 카드를 서로 바꿀 수 있습니다.",
 "Alle får 3 kort med bildesiden ned, 3 kort med bildesiden opp og 3 kort på hånden. Før spillet starter kan du bytte håndkortene dine med kortene med bildesiden opp.",
 "Iedereen krijgt 3 dichte kaarten, 3 open kaarten en 3 kaarten in de hand. Voor het spelen mag je je handkaarten ruilen met je open kaarten.",
 "Każdy dostaje 3 karty zakryte, 3 karty odkryte i 3 karty na ręce. Przed grą możesz wymienić karty z ręki na swoje karty odkryte.",
 "Todos recebem 3 cartas viradas para baixo, 3 cartas viradas para cima e 3 cartas na mão. Antes de jogar, você pode trocar as cartas da sua mão pelas cartas viradas para cima.",
 "Todos recebem 3 cartas viradas para baixo, 3 cartas viradas para cima e 3 cartas na mão. Antes de jogar, podes trocar as cartas da tua mão pelas cartas viradas para cima.",
 "Каждому раздают по 3 закрытые карты, 3 открытые карты и 3 карты в руку. Перед игрой можно поменять карты из руки на свои открытые карты.",
 "Alla får 3 kort med framsidan nedåt, 3 kort med framsidan uppåt och 3 kort på handen. Innan spelet börjar kan du byta dina handkort mot dina uppvända kort.",
 "Herkese 3 kapalı kart, 3 açık kart ve elde 3 kart verilir. Oyundan önce eldeki kartlarını açık kartlarınla değiştirebilirsin.",
 "Mọi người nhận 3 lá úp, 3 lá ngửa và 3 lá trên tay. Trước khi chơi, bạn có thể đổi các lá trên tay với các lá ngửa của mình.",
 "每人发 3 张扣着的牌、3 张亮出的牌和 3 张手牌。开始前，你可以用手牌与亮出的牌互换。",
 "每人發 3 張蓋著的牌、3 張亮出的牌和 3 張手牌。開始前，你可以用手牌與亮出的牌互換。"))

PLAY = "Play one or more cards of the same rank that are equal to or higher than the top of the pile. If you can't, pick up the whole pile. Keep 3 cards in hand while there are cards left to draw."
add(PLAY, "Idiot rules page: play equal-or-higher cards of one rank, otherwise pick up the pile; refill the hand to 3 while drawing", by20(
 "Spil et eller flere kort af samme værdi, der er lig med eller højere end det øverste kort i bunken. Kan du ikke det, må du tage hele bunken op. Behold 3 kort på hånden, så længe der er kort tilbage at trække.",
 "Spiele eine oder mehrere Karten gleichen Rangs, die mindestens so hoch sind wie die oberste Karte des Stapels. Wenn du das nicht kannst, nimm den ganzen Stapel auf. Behalte 3 Karten auf der Hand, solange noch Karten zum Nachziehen da sind.",
 "Juega una o más cartas del mismo valor que igualen o superen la carta de arriba de la pila. Si no puedes, recoge toda la pila. Mantén 3 cartas en la mano mientras queden cartas por robar.",
 "Pelaa yksi tai useampi samanarvoinen kortti, joka on vähintään yhtä korkea kuin pinon päällimmäinen. Jos et voi, nosta koko pino. Pidä kädessäsi 3 korttia, kunhan nostettavaa on vielä jäljellä.",
 "Jouez une ou plusieurs cartes de même rang, égales ou supérieures à celle du dessus de la pile. Si vous ne pouvez pas, ramassez toute la pile. Gardez 3 cartes en main tant qu'il reste des cartes à piocher.",
 "एक ही रैंक के एक या अधिक कार्ड चलें, जो ढेर के सबसे ऊपर वाले कार्ड के बराबर या उससे ऊँचे हों। अगर न चल सकें, तो पूरा ढेर उठा लें। जब तक उठाने के लिए कार्ड बचे हों, हाथ में 3 कार्ड रखें।",
 "Gioca una o più carte dello stesso valore, uguali o superiori a quella in cima alla pila. Se non puoi, raccogli tutta la pila. Tieni 3 carte in mano finché ci sono carte da pescare.",
 "場札の一番上と同じか、それより大きい同じランクのカードを1枚以上プレイします。出せないときは場札をすべて取ります。引くカードが残っている間は、手札を3枚に保ちます。",
 "더미 맨 위 카드와 같거나 더 높은 같은 숫자의 카드를 한 장 이상 내세요. 낼 수 없으면 더미 전체를 가져와야 합니다. 뽑을 카드가 남아 있는 동안에는 손에 3장을 유지하세요.",
 "Spill ett eller flere kort av samme verdi som er lik eller høyere enn det øverste kortet i bunken. Kan du ikke det, må du ta opp hele bunken. Behold 3 kort på hånden så lenge det er kort igjen å trekke.",
 "Speel een of meer kaarten van dezelfde waarde die gelijk zijn aan of hoger zijn dan de bovenste kaart van de stapel. Kun je dat niet, dan pak je de hele stapel op. Houd 3 kaarten in de hand zolang er nog kaarten te trekken zijn.",
 "Zagraj jedną lub więcej kart tej samej wartości, równych lub wyższych od wierzchniej karty stosu. Jeśli nie możesz, weź cały stos. Trzymaj na ręce 3 karty, dopóki zostały karty do dobrania.",
 "Jogue uma ou mais cartas do mesmo valor, iguais ou maiores que a carta do topo da pilha. Se não puder, pegue a pilha toda. Mantenha 3 cartas na mão enquanto houver cartas para comprar.",
 "Joga uma ou mais cartas do mesmo valor, iguais ou superiores à carta do topo da pilha. Se não puderes, apanha a pilha toda. Mantém 3 cartas na mão enquanto houver cartas para comprar.",
 "Сыграйте одну или несколько карт одного ранга, равных верхней карте стопки или выше. Если не можете, возьмите всю стопку. Пока в колоде остаются карты, держите в руке 3 карты.",
 "Spela ett eller flera kort av samma valör som är lika höga som eller högre än det översta kortet i högen. Kan du inte det, ta upp hela högen. Behåll 3 kort på handen så länge det finns kort kvar att dra.",
 "Aynı değerde bir veya daha fazla kart oyna; bunlar yığının üstündeki karta eşit ya da ondan yüksek olmalı. Oynayamazsan yığının tamamını al. Çekilecek kart kaldığı sürece elinde 3 kart tut.",
 "Đánh một hoặc nhiều lá cùng hạng, bằng hoặc cao hơn lá trên cùng của chồng bài. Nếu không đánh được, hãy nhặt cả chồng bài. Giữ 3 lá trên tay khi vẫn còn bài để rút.",
 "打出一张或多张点数相同、且不小于牌堆顶牌的牌。如果打不出，就拿起整个牌堆。只要还有牌可抽，手里就要保持 3 张牌。",
 "打出一張或多張點數相同、且不小於牌堆頂牌的牌。如果打不出，就拿起整個牌堆。只要還有牌可抽，手裡就要保持 3 張牌。"))

SPECIAL = "A 2 resets the pile and can be played on anything. A 10 burns the pile and lets you go again. Four of a kind in a row also burns it."
add(SPECIAL, "Idiot rules page: a 2 resets the pile, a 10 burns it and gives another turn, four of a kind in a row burns it", by20(
 "Et 2-tal nulstiller bunken og kan lægges oven på alt. Et 10-tal brænder bunken og lader dig spille igen. Fire kort af samme værdi i træk brænder den også.",
 "Eine 2 setzt den Stapel zurück und darf auf alles gespielt werden. Eine 10 verbrennt den Stapel und du bist gleich noch einmal dran. Vier gleiche Karten in Folge verbrennen ihn ebenfalls.",
 "Un 2 reinicia la pila y se puede jugar sobre cualquier carta. Un 10 quema la pila y te deja jugar otra vez. Cuatro cartas iguales seguidas también la queman.",
 "Kakkonen nollaa pinon, ja sen voi pelata minkä tahansa päälle. Kymppi polttaa pinon ja antaa sinulle uuden vuoron. Neljä samanarvoista korttia peräkkäin polttaa pinon myös.",
 "Un 2 réinitialise la pile et peut se jouer sur n'importe quelle carte. Un 10 brûle la pile et vous fait rejouer. Quatre cartes identiques à la suite la brûlent aussi.",
 "2 ढेर को रीसेट कर देता है और किसी भी कार्ड पर चला जा सकता है। 10 ढेर को जला देता है और आपको फिर से चलने देता है। लगातार चार एक जैसे कार्ड भी उसे जला देते हैं।",
 "Un 2 azzera la pila e si può giocare su qualsiasi carta. Un 10 brucia la pila e ti fa giocare di nuovo. Anche quattro carte uguali di fila la bruciano.",
 "2は場札をリセットし、どのカードの上にも出せます。10は場札を燃やし、もう一度プレイできます。同じランクのカードが4枚続いても場札は燃えます。",
 "2는 더미를 초기화하며 어떤 카드 위에도 낼 수 있습니다. 10은 더미를 태우고 한 번 더 낼 수 있게 해 줍니다. 같은 숫자 카드 4장이 연달아 나와도 더미가 타 버립니다.",
 "En 2-er nullstiller bunken og kan spilles på hva som helst. En 10-er brenner bunken og lar deg spille igjen. Fire kort av samme verdi på rad brenner den også.",
 "Een 2 reset de stapel en mag op alles worden gespeeld. Een 10 verbrandt de stapel en je mag nog een keer. Vier gelijke kaarten achter elkaar verbranden hem ook.",
 "Dwójka resetuje stos i można ją zagrać na wszystko. Dziesiątka pali stos i pozwala zagrać jeszcze raz. Cztery karty tej samej wartości z rzędu też go palą.",
 "Um 2 reinicia a pilha e pode ser jogado sobre qualquer carta. Um 10 queima a pilha e deixa você jogar de novo. Quatro cartas iguais em sequência também a queimam.",
 "Um 2 reinicia a pilha e pode ser jogado sobre qualquer carta. Um 10 queima a pilha e deixa-te jogar de novo. Quatro cartas iguais seguidas também a queimam.",
 "Двойка обнуляет стопку и кладётся на любую карту. Десятка сжигает стопку и позволяет сходить ещё раз. Четыре одинаковые карты подряд тоже сжигают её.",
 "En tvåa nollställer högen och kan spelas på vad som helst. En tia bränner högen och låter dig spela igen. Fyra kort av samma valör i rad bränner den också.",
 "2, yığını sıfırlar ve her şeyin üstüne oynanabilir. 10, yığını yakar ve tekrar oynamana izin verir. Art arda dört aynı değerde kart da yığını yakar.",
 "Lá 2 đặt lại chồng bài và có thể đánh lên bất kỳ lá nào. Lá 10 đốt chồng bài và cho bạn đánh tiếp. Bốn lá cùng hạng liên tiếp cũng đốt chồng bài.",
 "2 会重置牌堆，可以压在任何牌上。10 会烧掉牌堆，并让你再出一次。连续出现四张同点数的牌也会烧掉牌堆。",
 "2 會重置牌堆，可以壓在任何牌上。10 會燒掉牌堆，並讓你再出一次。連續出現四張同點數的牌也會燒掉牌堆。"))

LOSE = "When your hand is gone, play your face-up cards, then your face-down cards blind. The last player with cards is the Idiot!"
add(LOSE, "Idiot rules page: after the hand, play face-up then face-down cards blind; the last player holding cards is the Idiot", by20(
 "Når din hånd er tom, spiller du dine kort med billedsiden opad og derefter dine skjulte kort i blinde. Den sidste spiller med kort er Idiot!",
 "Wenn deine Hand leer ist, spielst du deine offenen Karten aus, danach deine verdeckten Karten blind. Wer als Letzter noch Karten hat, ist der Idiot!",
 "Cuando te quedes sin cartas en la mano, juega las que están boca arriba y después las boca abajo, a ciegas. ¡El último jugador con cartas es el Idiot!",
 "Kun kätesi on tyhjä, pelaa kuvapuoli ylöspäin olevat korttisi ja sen jälkeen piilotetut korttisi sokkona. Viimeinen pelaaja, jolla on kortteja, on Idiot!",
 "Quand votre main est vide, jouez vos cartes face visible, puis vos cartes face cachée à l'aveugle. Le dernier joueur qui a encore des cartes est l'Idiot !",
 "जब आपके हाथ के कार्ड खत्म हो जाएँ, तो अपने सीधे कार्ड चलें, फिर बिना देखे अपने उल्टे कार्ड चलें। जिस खिलाड़ी के पास सबसे आखिर में कार्ड बचे हों, वह Idiot है!",
 "Quando hai finito le carte in mano, gioca le carte scoperte, poi quelle coperte alla cieca. L'ultimo giocatore con delle carte è l'Idiot!",
 "手札がなくなったら、表向きの札を出し、その後は伏せ札を見ずに出します。最後までカードが残ったプレイヤーが Idiot です！",
 "손에 든 카드가 없어지면 앞면 카드를 내고, 그다음에는 뒤집힌 카드를 보지 않고 냅니다. 마지막까지 카드가 남은 플레이어가 Idiot입니다!",
 "Når hånden din er tom, spiller du kortene med bildesiden opp, og deretter de skjulte kortene i blinde. Den siste spilleren med kort er Idiot!",
 "Als je hand leeg is, speel je je open kaarten en daarna je dichte kaarten blind. De laatste speler met kaarten is de Idiot!",
 "Gdy skończą Ci się karty z ręki, zagraj karty odkryte, a potem zakryte na ślepo. Ostatni gracz z kartami jest Idiotą!",
 "Quando sua mão acabar, jogue suas cartas viradas para cima e depois as viradas para baixo, às cegas. O último jogador com cartas é o Idiot!",
 "Quando a tua mão acabar, joga as cartas viradas para cima e depois as viradas para baixo, às cegas. O último jogador com cartas é o Idiot!",
 "Когда карты в руке закончились, играйте открытые карты, а затем закрытые вслепую. Последний игрок, у которого остались карты, — Idiot!",
 "När din hand är slut spelar du dina uppvända kort och sedan dina nedvända kort blint. Den sista spelaren med kort är Idiot!",
 "Elindeki kartlar bitince açık kartlarını, ardından kapalı kartlarını görmeden oyna. Elinde kart kalan son oyuncu Idiot olur!",
 "Khi hết bài trên tay, hãy đánh các lá ngửa, rồi đánh các lá úp mà không nhìn. Người cuối cùng còn bài là Idiot!",
 "手牌打完后，先打亮出的牌，再盲打扣着的牌。最后一个手里还有牌的玩家就是 Idiot！",
 "手牌打完後，先打亮出的牌，再盲打蓋著的牌。最後一個手裡還有牌的玩家就是 Idiot！"))

# de-CH: ss instead of ß everywhere
for e in E.values():
    e["localizations"]["de-CH"] = swiss(e["localizations"]["de-CH"])

json.dump(E, open(__file__.replace("_build.py", "_entries.json"), "w", encoding="utf-8"), ensure_ascii=False, indent=2)
print(len(E), "keys")

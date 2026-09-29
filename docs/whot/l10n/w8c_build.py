"""Builds w8c_entries.json (W8c: Whot rules-page keys from RulesView.swift) for merge_strings.py.

`Special Cards`/`How to Win`/`The Deal`/`The Play` are existing catalog titles (shared with other
games) and are reused as-is — not merged here. New here: the screen title `Whot Rules`, the page-3
title `Can't Play?`, and the four page BODIES.

Vocabulary reused from W8a (the five shape nouns Circle/Triangle/Cross/Square/Star, the untranslated
"Whot" with its established per-language grammar) and W8b ("market" translated literally per language,
the draw verb/noun already established there). "Whot Rules" follows Euchre's undeclined-proper-noun
title shape (`<game> Rules`), not Idiot's declined Polish/Russian forms — Whot, like Euchre, isn't a
real word in those languages. "Can't Play?" is a short rhetorical-question title distinct from the
existing full-sentence VoiceOver hint "Can't play this card" (reused loosely for verb choice, not
copied verbatim, since a heading needs different grammar than a hint sentence). No native-speaker
review, same standing caveat as every prior l10n batch — the pick-two/pick-three terms (kept as literal
English game-jargon, following how e.g. Euchre kept "euchred") are the most likely to want a second look.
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

add("Whot Rules", "Rules screen title for Whot", row(
 "Whot-regler","Whot-Regeln","Whot-Regeln","Reglas del Whot","Whotin säännöt","Règles du Whot","Whot के नियम","Regole del Whot","Whotのルール","Whot 규칙","Whot-regler","Spelregels Whot","Zasady Whot","Regras de Whot","Regras de Whot","Правила Whot","Regler för Whot","Whot Kuralları","Luật Chơi Whot","Whot 规则","Whot 規則"))

add("Can't Play?", "Whot rules page title: drawing from the market when you have no legal play", row(
 "Kan ikke spille?","Nicht spielbar?","Nicht spielbar?","¿No puedes jugar?","Et voi pelata?","Vous ne pouvez pas jouer ?","खेल नहीं सकते?","Non puoi giocare?","出せない？","낼 수 없나요?","Kan ikke spille?","Kun je niet spelen?","Nie możesz zagrać?","Não pode jogar?","Não podes jogar?","Нечем ходить?","Kan inte spela?","Oynayamıyor musun?","Không đánh được?","无法出牌？","無法出牌？"))

DEAL = "Everyone gets 6 cards from a 54-card Whot deck: five shapes — circles, triangles, crosses, squares and stars — plus five wild Whot cards. Match the shape or the number of the last card played, or play a Whot card on anything."
add(DEAL, "Whot rules page: the deal (6 cards from a 54-card deck of 5 shapes + wild Whot cards) and the match rule", row(
 "Alle får 6 kort fra et Whot-spil med 54 kort: fem former — cirkler, trekanter, kryds, firkanter og stjerner — plus fem vilde Whot-kort. Match formen eller tallet på det sidst spillede kort, eller spil et Whot-kort på hvad som helst.",
 "Jeder bekommt 6 Karten aus einem 54-Karten-Whot-Deck: fünf Formen — Kreise, Dreiecke, Kreuze, Quadrate und Sterne — plus fünf wilde Whot-Karten. Passe die Form oder die Zahl der zuletzt gespielten Karte an, oder spiele eine Whot-Karte auf alles.",
 "Jeder bekommt 6 Karten aus einem 54-Karten-Whot-Deck: fünf Formen — Kreise, Dreiecke, Kreuze, Quadrate und Sterne — plus fünf wilde Whot-Karten. Passe die Form oder die Zahl der zuletzt gespielten Karte an, oder spiele eine Whot-Karte auf alles.",
 "Todos reciben 6 cartas de una baraja Whot de 54 cartas: cinco formas — círculos, triángulos, cruces, cuadrados y estrellas — más cinco cartas Whot comodín. Iguala la forma o el número de la última carta jugada, o juega una carta Whot sobre cualquier cosa.",
 "Jokainen saa 6 korttia 54 kortin Whot-pakasta: viisi muotoa — ympyrät, kolmiot, ristit, neliöt ja tähdet — sekä viisi villiä Whot-korttia. Vastaa viimeksi pelatun kortin muotoa tai numeroa, tai pelaa Whot-kortti minkä tahansa päälle.",
 "Chacun reçoit 6 cartes d'un jeu Whot de 54 cartes : cinq formes — cercles, triangles, croix, carrés et étoiles — plus cinq cartes Whot joker. Faites correspondre la forme ou le numéro de la dernière carte jouée, ou jouez une carte Whot sur n'importe quoi.",
 "हर किसी को 54 पत्तों की Whot गड्डी से 6 पत्ते मिलते हैं: पाँच आकार — वृत्त, त्रिभुज, क्रॉस, वर्ग और तारे — साथ ही पाँच वाइल्ड Whot पत्ते। आख़िरी चले गए पत्ते के आकार या नंबर से मेल खाएँ, या किसी भी पत्ते पर Whot पत्ता चलें।",
 "Ognuno riceve 6 carte da un mazzo Whot di 54 carte: cinque forme — cerchi, triangoli, croci, quadrati e stelle — più cinque carte Whot jolly. Abbina la forma o il numero dell'ultima carta giocata, oppure gioca una carta Whot su qualsiasi cosa.",
 "各プレイヤーに54枚のWhotデッキから6枚のカードが配られます。5つの形——円、三角、十字、四角、星——に加えて、5枚のワイルドなWhotカードがあります。直前に出されたカードの形か数字を合わせるか、Whotカードはどんなカードの上にも出せます。",
 "각 플레이어는 54장짜리 Whot 덱에서 6장의 카드를 받습니다. 다섯 가지 모양 — 원, 삼각형, 십자, 사각형, 별 — 그리고 다섯 장의 와일드 Whot 카드가 있습니다. 마지막으로 낸 카드의 모양이나 숫자를 맞추거나, Whot 카드는 어떤 카드 위에도 낼 수 있습니다.",
 "Alle får 6 kort fra en Whot-kortstokk på 54 kort: fem former — sirkler, trekanter, kryss, firkanter og stjerner — pluss fem ville Whot-kort. Match formen eller tallet på det sist spilte kortet, eller spill et Whot-kort på hva som helst.",
 "Iedereen krijgt 6 kaarten uit een Whot-stapel van 54 kaarten: vijf vormen — cirkels, driehoeken, kruisen, vierkanten en sterren — plus vijf wilde Whot-kaarten. Match de vorm of het getal van de laatst gespeelde kaart, of speel een Whot-kaart op alles.",
 "Każdy dostaje 6 kart z talii Whot liczącej 54 karty: pięć kształtów — koła, trójkąty, krzyże, kwadraty i gwiazdy — plus pięć dzikich kart Whot. Dopasuj kształt lub liczbę ostatnio zagranej karty albo zagraj kartę Whot na cokolwiek.",
 "Cada jogador recebe 6 cartas de um baralho Whot de 54 cartas: cinco formas — círculos, triângulos, cruzes, quadrados e estrelas — mais cinco cartas Whot curinga. Combine a forma ou o número da última carta jogada, ou jogue uma carta Whot em qualquer coisa.",
 "Cada jogador recebe 6 cartas de um baralho Whot de 54 cartas: cinco formas — círculos, triângulos, cruzes, quadrados e estrelas — mais cinco cartas Whot curinga. Combina a forma ou o número da última carta jogada, ou joga uma carta Whot em qualquer coisa.",
 "Каждый игрок получает 6 карт из колоды Whot из 54 карт: пять фигур — круги, треугольники, кресты, квадраты и звёзды — плюс пять диких карт Whot. Кладите карту той же фигуры или того же числа, что и последняя сыгранная карта, либо сыграйте карту Whot на что угодно.",
 "Alla får 6 kort från en Whot-lek på 54 kort: fem former — cirklar, trianglar, kors, fyrkanter och stjärnor — plus fem vilda Whot-kort. Matcha formen eller talet på det senast spelade kortet, eller spela ett Whot-kort på vad som helst.",
 "Herkese 54 kartlık bir Whot destesinden 6 kart verilir: beş şekil — daireler, üçgenler, çarpılar, kareler ve yıldızlar — artı beş joker Whot kartı. Son oynanan kartın şeklini veya sayısını eşleştir, ya da bir Whot kartını herhangi bir kartın üzerine oyna.",
 "Mỗi người được chia 6 lá từ bộ bài Whot gồm 54 lá: năm hình dạng — hình tròn, hình tam giác, hình chữ thập, hình vuông và ngôi sao — cùng năm lá Whot hoang dã. Đánh lá cùng hình dạng hoặc cùng số với lá vừa đánh, hoặc đánh một lá Whot lên bất kỳ lá nào.",
 "每位玩家从 54 张的 Whot 牌组中抽取 6 张牌：五种形状——圆形、三角形、十字形、方形和星形——再加上五张百搭 Whot 牌。出牌需与上一张牌的形状或数字相同，或者用 Whot 牌压任何一张牌。",
 "每位玩家從 54 張的 Whot 牌組中抽取 6 張牌：五種形狀——圓形、三角形、十字形、方形和星形——再加上五張百搭 Whot 牌。出牌需與上一張牌的形狀或數字相同，或者用 Whot 牌壓任何一張牌。"))

SPECIAL = "1 holds your turn for another go. 2 makes the next player pick up two cards (or play another 2). 5 does the same with three cards. 8 skips the next player — a Star 8 skips two. 14 makes everyone else pick up a card. A Whot card lets you name the next shape."
add(SPECIAL, "Whot rules page: Hold On (1), Pick Two (2), Pick Three (5), Suspension (8, Star-8 doubles), General Market (14), and the wild Whot card naming a shape", row(
 "1 giver dig endnu et træk. 2 lader den næste spiller tage to kort (eller spille endnu en 2'er). 5 gør det samme med tre kort. 8 springer den næste spiller over — en stjerne-8 springer to over. 14 lader alle andre tage et kort. Et Whot-kort lader dig navngive den næste form.",
 "Eine 1 gibt dir noch einen Zug. Eine 2 lässt den nächsten Spieler zwei Karten aufnehmen (oder eine weitere 2 spielen). Eine 5 macht dasselbe mit drei Karten. Eine 8 überspringt den nächsten Spieler — ein Stern-8 überspringt zwei. Eine 14 lässt alle anderen eine Karte aufnehmen. Eine Whot-Karte lässt dich die nächste Form bestimmen.",
 "Eine 1 gibt dir noch einen Zug. Eine 2 lässt den nächsten Spieler zwei Karten aufnehmen (oder eine weitere 2 spielen). Eine 5 macht dasselbe mit drei Karten. Eine 8 überspringt den nächsten Spieler — ein Stern-8 überspringt zwei. Eine 14 lässt alle anderen eine Karte aufnehmen. Eine Whot-Karte lässt dich die nächste Form bestimmen.",
 "El 1 te da otro turno más. El 2 hace que el siguiente jugador robe dos cartas (o juegue otro 2). El 5 hace lo mismo con tres cartas. El 8 salta al siguiente jugador — una Estrella 8 salta a dos. El 14 hace que todos los demás roben una carta. Una carta Whot te permite nombrar la siguiente forma.",
 "Ykkönen antaa sinulle vielä yhden vuoron. Kakkonen saa seuraavan pelaajan nostamaan kaksi korttia (tai pelaamaan toisen kakkosen). Viitonen tekee saman kolmella kortilla. Kasi ohittaa seuraavan pelaajan — tähtikasi ohittaa kaksi. Nelitoista saa kaikki muut nostamaan kortin. Whot-kortti antaa sinun nimetä seuraavan muodon.",
 "Le 1 vous fait rejouer. Le 2 fait piocher deux cartes au joueur suivant (ou il peut jouer un autre 2). Le 5 fait de même avec trois cartes. Le 8 saute le joueur suivant — une Étoile 8 en saute deux. Le 14 fait piocher une carte à tous les autres joueurs. Une carte Whot vous permet de nommer la forme suivante.",
 "1 आपको एक और चाल देता है। 2 अगले खिलाड़ी को दो पत्ते उठाने पर मजबूर करता है (या वह एक और 2 चल सकता है)। 5 यही काम तीन पत्तों के साथ करता है। 8 अगले खिलाड़ी को छोड़ देता है — तारा 8 दो खिलाड़ियों को छोड़ता है। 14 बाकी सभी खिलाड़ियों को एक-एक पत्ता उठाने पर मजबूर करता है। Whot पत्ता आपको अगला आकार तय करने देता है।",
 "L'1 ti fa giocare di nuovo. Il 2 fa pescare due carte al giocatore successivo (oppure può giocare un altro 2). Il 5 fa lo stesso con tre carte. L'8 salta il giocatore successivo — una Stella 8 ne salta due. Il 14 fa pescare una carta a tutti gli altri. Una carta Whot ti permette di nominare la forma successiva.",
 "1はもう一度自分の番になります。2は次のプレイヤーに2枚のカードを引かせます（または別の2を出せます）。5は同じことを3枚で行います。8は次のプレイヤーを飛ばします——星の8は2人飛ばします。14はほかの全員に1枚ずつ引かせます。Whotカードは次の形を指定できます。",
 "1은 한 번 더 낼 수 있게 해줍니다. 2는 다음 플레이어가 카드 두 장을 뽑게 합니다(또는 다른 2를 낼 수 있습니다). 5는 같은 효과를 카드 세 장으로 냅니다. 8은 다음 플레이어를 건너뜁니다 — 별 8은 두 명을 건너뜁니다. 14는 나머지 모든 플레이어가 카드를 한 장씩 뽑게 합니다. Whot 카드는 다음 모양을 지정할 수 있게 해줍니다.",
 "En 1 gir deg ett nytt trekk. En 2 lar neste spiller ta opp to kort (eller spille en ny 2). En 5 gjør det samme med tre kort. En 8 hopper over neste spiller — en stjerne-8 hopper over to. En 14 lar alle andre ta opp ett kort. Et Whot-kort lar deg navngi neste form.",
 "Een 1 geeft je nog een beurt. Een 2 laat de volgende speler twee kaarten pakken (of een andere 2 spelen). Een 5 doet hetzelfde met drie kaarten. Een 8 slaat de volgende speler over — een Ster-8 slaat er twee over. Een 14 laat alle anderen één kaart pakken. Een Whot-kaart laat je de volgende vorm noemen.",
 "1 daje ci kolejny ruch. 2 sprawia, że następny gracz dobiera dwie karty (albo zagrywa kolejną 2). 5 robi to samo z trzema kartami. 8 pomija następnego gracza — Gwiazda 8 pomija dwóch. 14 sprawia, że wszyscy pozostali dobierają po jednej karcie. Karta Whot pozwala ci nazwać następny kształt.",
 "O 1 te dá mais uma jogada. O 2 faz o próximo jogador comprar duas cartas (ou jogar outro 2). O 5 faz o mesmo com três cartas. O 8 pula o próximo jogador — uma Estrela 8 pula dois. O 14 faz todos os outros comprarem uma carta. Uma carta Whot permite que você nomeie a próxima forma.",
 "O 1 dá-te mais uma jogada. O 2 faz o jogador seguinte comprar duas cartas (ou jogar outro 2). O 5 faz o mesmo com três cartas. O 8 salta o jogador seguinte — uma Estrela 8 salta dois. O 14 faz todos os outros comprarem uma carta. Uma carta Whot permite-te nomear a forma seguinte.",
 "Единица даёт вам ещё один ход. Двойка заставляет следующего игрока взять две карты (или сыграть ещё одну двойку). Пятёрка делает то же самое с тремя картами. Восьмёрка пропускает следующего игрока — Звезда-8 пропускает двоих. Четырнадцать заставляет всех остальных взять по одной карте. Карта Whot позволяет вам назвать следующую фигуру.",
 "En 1:a ger dig ännu ett drag. En 2:a får nästa spelare att dra två kort (eller spela en till 2:a). En 5:a gör samma sak med tre kort. En 8:a hoppar över nästa spelare — en Stjärn-8 hoppar över två. En 14:a får alla andra att dra ett kort var. Ett Whot-kort låter dig namnge nästa form.",
 "1, sana bir hamle daha kazandırır. 2, bir sonraki oyuncuyu iki kart çekmeye zorlar (ya da başka bir 2 oynayabilir). 5 aynı şeyi üç kartla yapar. 8, bir sonraki oyuncuyu atlar — bir Yıldız 8 ise iki oyuncuyu atlar. 14, diğer herkesi birer kart çekmeye zorlar. Bir Whot kartı, bir sonraki şekli belirlemeni sağlar.",
 "Lá 1 cho bạn đi thêm một lượt. Lá 2 buộc người chơi tiếp theo phải rút hai lá (hoặc đánh một lá 2 khác). Lá 5 làm điều tương tự với ba lá. Lá 8 bỏ qua người chơi tiếp theo — lá Ngôi Sao 8 bỏ qua hai người. Lá 14 buộc tất cả những người còn lại rút một lá. Một lá Whot cho phép bạn gọi tên hình dạng tiếp theo.",
 "1 让你再出一次牌。2 让下一位玩家抽两张牌（或再出一张 2）。5 的效果相同，但要抽三张牌。8 跳过下一位玩家——星形 8 跳过两位。14 让其他所有玩家各抽一张牌。Whot 牌可以让你指定下一个形状。",
 "1 讓你再出一次牌。2 讓下一位玩家抽兩張牌（或再出一張 2）。5 的效果相同，但要抽三張牌。8 跳過下一位玩家——星形 8 跳過兩位。14 讓其他所有玩家各抽一張牌。Whot 牌可以讓你指定下一個形狀。"))

CANT_PLAY = "If you have no legal card, draw one from the market. If you owe a pick-two or pick-three, draw that many instead — unless you can play another matching card to pass it on."
add(CANT_PLAY, "Whot rules page: drawing from the market with no legal card, or paying off a pending pick-two/pick-three unless passed on", row(
 "Har du intet lovligt kort, så træk et fra markedet. Skylder du en pick-two eller pick-three, så træk det antal i stedet — medmindre du kan spille endnu et matchende kort for at sende det videre.",
 "Hast du keine spielbare Karte, ziehe eine vom Markt. Schuldest du eine Pick-Two oder Pick-Three, ziehe stattdessen so viele Karten — es sei denn, du kannst eine weitere passende Karte spielen, um sie weiterzugeben.",
 "Hast du keine spielbare Karte, ziehe eine vom Markt. Schuldest du eine Pick-Two oder Pick-Three, ziehe stattdessen so viele Karten — es sei denn, du kannst eine weitere passende Karte spielen, um sie weiterzugeben.",
 "Si no tienes ninguna carta legal, roba una del mercado. Si debes un pick-two o un pick-three, roba esa cantidad en su lugar, a menos que puedas jugar otra carta que coincida para pasarlo.",
 "Jos sinulla ei ole laillista korttia, nosta yksi markkinoilta. Jos olet velkaa pick-two- tai pick-three-korttia, nosta sen verran kortteja sen sijaan — ellet voi pelata toista täsmäävää korttia siirtääksesi velan eteenpäin.",
 "Si vous n'avez aucune carte légale, piochez-en une dans le marché. Si vous devez un pick-two ou un pick-three, piochez plutôt ce nombre de cartes — à moins que vous puissiez jouer une autre carte correspondante pour le transmettre.",
 "अगर आपके पास कोई वैध पत्ता नहीं है, तो बाज़ार से एक पत्ता उठाएँ। अगर आप पर pick-two या pick-three बकाया है, तो उतने ही पत्ते उठाएँ — जब तक कि आप उसे आगे बढ़ाने के लिए कोई और मेल खाता पत्ता न चल सकें।",
 "Se non hai carte legali, pescane una dal mercato. Se devi un pick-two o un pick-three, pesca quel numero di carte al suo posto — a meno che tu non possa giocare un'altra carta corrispondente per passarlo avanti.",
 "出せるカードがない場合は、市場から1枚引きます。pick-twoやpick-threeを負っている場合は、代わりにその枚数を引きます——ただし、合う別のカードを出してそれを次に回せる場合は別です。",
 "낼 수 있는 카드가 없으면 시장에서 한 장을 뽑으세요. pick-two나 pick-three를 갚아야 한다면 대신 그만큼 뽑으세요 — 단, 맞는 카드를 내서 넘길 수 있다면 예외입니다.",
 "Har du ikke et lovlig kort, trekk ett fra markedet. Skylder du en pick-two eller pick-three, trekk det antallet i stedet — med mindre du kan spille et annet kort som matcher, for å sende det videre.",
 "Heb je geen geldige kaart, pak er dan een van de markt. Ben je een pick-two of pick-three verschuldigd, pak dan dat aantal kaarten in plaats daarvan — tenzij je een andere passende kaart kunt spelen om het door te geven.",
 "Jeśli nie masz legalnej karty, dobierz jedną z rynku. Jeśli jesteś winny pick-two lub pick-three, zamiast tego dobierz tyle kart — chyba że możesz zagrać inną pasującą kartę, by przekazać to dalej.",
 "Se você não tiver nenhuma carta válida, compre uma do mercado. Se você deve um pick-two ou pick-three, compre essa quantidade em vez disso — a menos que você possa jogar outra carta correspondente para repassá-lo.",
 "Se não tiveres nenhuma carta válida, compra uma do mercado. Se deves um pick-two ou pick-three, compra essa quantidade em vez disso — a menos que possas jogar outra carta correspondente para o repassar.",
 "Если у вас нет подходящей карты, возьмите одну с рынка. Если вы должны pick-two или pick-three, возьмите вместо этого столько карт — если только вы не можете сыграть другую подходящую карту, чтобы передать штраф дальше.",
 "Har du inget lagligt kort, dra ett från marknaden. Är du skyldig en pick-two eller pick-three, dra det antalet istället — om du inte kan spela ett annat matchande kort för att skicka det vidare.",
 "Oynanabilir bir kartın yoksa, pazardan bir kart çek. Bir pick-two ya da pick-three borcun varsa, bunun yerine o kadar kart çek — eşleşen başka bir kart oynayarak devretmediğin sürece.",
 "Nếu không có lá hợp lệ, hãy rút một lá từ chợ. Nếu bạn đang nợ một pick-two hoặc pick-three, hãy rút đúng số lá đó thay vào đó — trừ khi bạn có thể đánh một lá khớp khác để chuyển tiếp nó.",
 "如果你没有可出的牌，就从市场抽一张。如果你欠着 pick-two 或 pick-three，就改为抽相应数量的牌——除非你能出另一张匹配的牌把它转移出去。",
 "如果你沒有可出的牌，就從市場抽一張。如果你欠著 pick-two 或 pick-three，就改為抽相應數量的牌——除非你能出另一張符合的牌把它轉移出去。"))

WIN = "The first player to play their last card wins."
add(WIN, "Whot rules page: the win condition (first to empty their hand)", row(
 "Den første spiller, der spiller sit sidste kort, vinder.",
 "Wer als Erster seine letzte Karte spielt, gewinnt.",
 "Wer als Erster seine letzte Karte spielt, gewinnt.",
 "Gana el primer jugador que juegue su última carta.",
 "Ensimmäinen pelaaja, joka pelaa viimeisen korttinsa, voittaa.",
 "Le premier joueur à jouer sa dernière carte gagne.",
 "अपना आख़िरी पत्ता चलने वाला पहला खिलाड़ी जीतता है।",
 "Vince il primo giocatore che gioca la sua ultima carta.",
 "最後の1枚を先に出したプレイヤーの勝ちです。",
 "마지막 카드를 가장 먼저 내는 플레이어가 승리합니다.",
 "Den første spilleren som spiller sitt siste kort, vinner.",
 "De eerste speler die zijn laatste kaart speelt, wint.",
 "Wygrywa pierwszy gracz, który zagra swoją ostatnią kartę.",
 "O primeiro jogador a jogar sua última carta vence.",
 "O primeiro jogador a jogar a sua última carta vence.",
 "Побеждает первый игрок, который сыграет свою последнюю карту.",
 "Den första spelaren som spelar sitt sista kort vinner.",
 "Son kartını ilk oynayan oyuncu kazanır.",
 "Người chơi đầu tiên đánh hết lá bài trên tay sẽ thắng.",
 "最先出完手中最后一张牌的玩家获胜。",
 "最先出完手中最後一張牌的玩家獲勝。"))

# de-CH: ss instead of ß everywhere (no ß appears in this batch, kept for consistency with other games' scripts)
for e in E.values():
    e["localizations"]["de-CH"] = swiss(e["localizations"]["de-CH"])

json.dump(E, open(__file__.replace("_build.py", "_entries.json"), "w", encoding="utf-8"), ensure_ascii=False, indent=2)
print(len(E), "keys")

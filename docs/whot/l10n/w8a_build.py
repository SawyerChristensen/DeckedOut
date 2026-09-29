"""Builds w8a_entries.json (W8a: caption keys, Voice Control names, shape-suit names, card-name format)
for merge_strings.py.

The game name "Whot" stays untranslated everywhere (SPEC §8: same treatment as "Euchre"/"Scopa" — a
proper noun with no other-language equivalent). Unlike Euchre (vowel-initial, elides in French: "à
l'Euchre"), Whot starts with a consonant sound, so it follows Cribbage's non-eliding French forms
("au Whot", not "à l'Whot") and stays undeclined in Polish/Russian like Euchre/Cribbage rather than
Idiot's declined "Idiocie" (Idiot is a real Polish word; Whot isn't). Finnish/Turkish suffixes use back
vowel harmony (Whot's only vowel, "o", is back) — same forms Idiot's "-t" ending already established
(Whotia/Whotissa/Whotiin, Whot'ta/Whot'a).

The five shape-suit names (Circle/Triangle/Cross/Square/Star) are plain geometry nouns per SPEC §8 —
translated for meaning, not tied to any existing catalog usage since these are new keys. "%@ %lld" (a
Whot card's spoken name, e.g. "Circle 4") is kept as plain juxtaposition in every language: unlike the
standard-deck "%@ of %@" naming, a Whot card's shape+number reads as a label in every language checked,
so no language needed positional reordering here.
"""
import json
L = ["da","de","de-CH","es","fi","fr","hi","it","ja","ko","nb","nl","pl","pt-BR","pt-PT","ru","sv","tr","vi","zh-Hans","zh-Hant"]
def row(*vals):
    assert len(vals) == 21, len(vals)
    return dict(zip(L, vals))

E = {}
def add(key, comment, vals, manual=False):
    e = {"comment": comment, "localizations": vals}
    if manual: e["manual"] = True
    E[key] = e

add("Let's Play Whot!", "Whot invite caption/summary", row(
 "Lad os spille Whot!","Spielen wir Whot!","Spielen wir Whot!","¡Juguemos al Whot!","Pelataan Whotia!","Jouons au Whot !","चलो Whot खेलते हैं!","Giochiamo a Whot!","Whot で遊ぼう！","Whot 한 판 어때요?","La oss spille Whot!","Laten we Whot spelen!","Zagrajmy w Whot!","Vamos jogar Whot!","Vamos jogar Whot!","Сыграем в Whot!","Nu spelar vi Whot!","Haydi Whot Oynayalım!","Cùng chơi Whot nào!","来玩 Whot 吧！","來玩 Whot 吧！"), True)
add("Your turn in Whot!", "Whot template message caption", row(
 "Din tur i Whot!","Du bist am Zug bei Whot!","Du bist am Zug bei Whot!","¡Tu turno en Whot!","Sinun vuorosi Whotissa!","À vous de jouer au Whot !","Whot में आपकी बारी!","Tocca a te a Whot!","Whot であなたの番です！","Whot 당신의 차례입니다!","Din tur i Whot!","Jouw beurt in Whot!","Twoja tura w Whot!","Sua vez no Whot!","A tua vez no Whot!","Ваш ход в Whot!","Din tur i Whot!","Whot'ta sıra sende!","Đến lượt bạn trong Whot!","Whot 该你啦！","輪到您玩 Whot 了！"), True)
add("I won in Whot!", "Whot template win caption/summary", row(
 "Jeg vandt i Whot!","Ich habe bei Whot gewonnen!","Ich habe bei Whot gewonnen!","¡Gané en Whot!","Voitin Whotissa!","J'ai gagné au Whot !","मैं Whot में जीत गया!","Ho vinto a Whot!","Whot で勝利しました！","Whot에서 이겼습니다!","Jeg vant i Whot!","Ik heb gewonnen met Whot!","Wygrałem w Whot!","Eu ganhei no Whot!","Eu ganhei no Whot!","Я победил в Whot!","Jag vann i Whot!","Whot'ta kazandım!","Tôi đã thắng ván Whot!","我在 Whot 中赢啦！","我在 Whot 中贏啦！"), True)
add("You won in Whot!", "Whot template win caption/summary", row(
 "Du vandt i Whot!","Du hast bei Whot gewonnen!","Du hast bei Whot gewonnen!","¡Ganaste en Whot!","Voitit Whotissa!","Vous avez gagné au Whot !","आप Whot में जीत गए!","Hai vinto a Whot!","Whot であなたの勝ちです！","Whot에서 승리하셨습니다!","Du vant i Whot!","Je hebt gewonnen met Whot!","Wygrałeś w Whot!","Você venceu no Whot!","Venceste no Whot!","Вы победили в Whot!","Du vann i Whot!","Whot'ta sen kazandın!","Bạn đã thắng Whot!","你在 Whot 中赢啦！","您在 Whot 中獲勝！"), True)
add("Joined Whot!", "Whot join caption/summary", row(
 "Deltog i Whot!","Whot beigetreten!","Whot beigetreten!","¡Se unió a Whot!","Liityit Whotiin!","A rejoint Whot !","Whot में शामिल हुए!","Unito a Whot!","Whot に参加しました！","Whot에 참여했습니다!","Ble med i Whot!","Meegedaan aan Whot!","Dołączono do Whot!","Entrou no Whot!","Entrou no Whot!","Присоединился к Whot!","Gick med i Whot!","Whot'a katıldı!","Đã tham gia Whot!","已加入 Whot！","已加入 Whot！"), True)
add("Whot", "VoiceOver accessibility label / Voice Control input label / card-name for a wild Whot card (the game name is not translated)", row(
 "Whot","Whot","Whot","Whot","Whot","Whot","Whot","Whot","Whot","Whot","Whot","Whot","Whot","Whot","Whot","Whot","Whot","Whot","Whot","Whot","Whot"))
add("Whot!", "Win screen headline for Whot; the 'You won!'/'Your opponent won!' line follows underneath (the game name is not translated)", row(
 "Whot!","Whot!","Whot!","¡Whot!","Whot!","Whot !","Whot!","Whot!","Whot！","Whot!","Whot!","Whot!","Whot!","Whot!","Whot!","Whot!","Whot!","Whot!","Whot!","Whot！","Whot！"))
add("Whot game", "Voice Control input label – Whot game transcript bubble", row(
 "Whot-spil","Whot-Spiel","Whot-Spiel","Partida de Whot","Whot-peli","Partie de Whot","Whot गेम","Partita a Whot","Whotのゲーム","Whot 게임","Whot-spill","Whot-spel","Gra w Whot","Jogo de Whot","Jogo de Whot","Игра Whot","Whot-spel","Whot oyunu","Trò Whot","Whot 游戏","Whot 遊戲"))
add("Whot card game", "Voice Control input label – Whot game transcript bubble", row(
 "Whot kortspil","Whot-Kartenspiel","Whot-Kartenspiel","Juego de cartas Whot","Whot-korttipeli","Jeu de cartes Whot","Whot ताश का खेल","Gioco di carte Whot","Whotのカードゲーム","Whot 카드 게임","Whot kortspill","Whot kaartspel","Karciana gra Whot","Jogo de cartas Whot","Jogo de cartas Whot","Карточная игра Whot","Whot kortspel","Whot kart oyunu","Trò chơi bài Whot","Whot 纸牌游戏","Whot 紙牌遊戲"))
add("Whot Invite", "Voice Control input label – Whot game invite transcript bubble", row(
 "Whot invitation","Whot-Einladung","Whot-Einladung","Invitación de Whot","Whot-kutsu","Invitation Whot","Whot आमंत्रण","Invito Whot","Whot招待","Whot 초대","Whot invitasjon","Whot uitnodiging","Zaproszenie do Whot","Convite Whot","Convite Whot","Приглашение Whot","Whot inbjudan","Whot daveti","Mời Whot","Whot 邀请","Whot 邀請"))
add("Whot Game Invite", "Voice Control input label – Whot game invite transcript bubble", row(
 "Whot spilinvitation","Whot-Spieleinladung","Whot-Spieleinladung","Invitación a Whot","Whot-pelikutsu","Invitation à Whot","Whot गेम आमंत्रण","Invito a Whot","Whotの招待","Whot 게임 초대","Whot spillinvitasjon","Whot spel-uitnodiging","Zaproszenie do gry w Whot","Convite para Whot","Convite para Whot","Приглашение в Whot","Whot spelinbjudan","Whot oyun daveti","Lời mời chơi Whot","Whot 游戏邀请","Whot 遊戲邀請"))
add("Circle", "Whot card suit: a circle shape", row(
 "Cirkel","Kreis","Kreis","Círculo","Ympyrä","Cercle","वृत्त","Cerchio","円","원","Sirkel","Cirkel","Koło","Círculo","Círculo","Круг","Cirkel","Daire","Hình tròn","圆","圓"))
add("Triangle", "Whot card suit: a triangle shape", row(
 "Trekant","Dreieck","Dreieck","Triángulo","Kolmio","Triangle","त्रिभुज","Triangolo","三角","삼각형","Trekant","Driehoek","Trójkąt","Triângulo","Triângulo","Треугольник","Triangel","Üçgen","Hình tam giác","三角","三角"))
add("Cross", "Whot card suit: a cross shape", row(
 "Kryds","Kreuz","Kreuz","Cruz","Risti","Croix","क्रॉस","Croce","十字","십자","Kryss","Kruis","Krzyż","Cruz","Cruz","Крест","Kors","Çarpı","Hình chữ thập","十字","十字"))
add("Square", "Whot card suit: a square shape", row(
 "Firkant","Quadrat","Quadrat","Cuadrado","Neliö","Carré","वर्ग","Quadrato","四角","사각형","Firkant","Vierkant","Kwadrat","Quadrado","Quadrado","Квадрат","Fyrkant","Kare","Hình vuông","方形","方形"))
add("Star", "Whot card suit: a star shape", row(
 "Stjerne","Stern","Stern","Estrella","Tähti","Étoile","तारा","Stella","星","별","Stjerne","Ster","Gwiazda","Estrela","Estrela","Звезда","Stjärna","Yıldız","Ngôi sao","星形","星形"))
add("%@ %lld", "Voice Control/VoiceOver name for a Whot card, e.g. 'Circle 4'. %@ is the suit name (Circle/Triangle/Cross/Square/Star), %lld the number", row(
 "%@ %lld","%@ %lld","%@ %lld","%@ %lld","%@ %lld","%@ %lld","%@ %lld","%@ %lld","%@ %lld","%@ %lld","%@ %lld","%@ %lld","%@ %lld","%@ %lld","%@ %lld","%@ %lld","%@ %lld","%@ %lld","%@ %lld","%@ %lld","%@ %lld"))

json.dump(E, open(__file__.replace("_build.py", "_entries.json"), "w", encoding="utf-8"), ensure_ascii=False, indent=2)
print(len(E), "keys")

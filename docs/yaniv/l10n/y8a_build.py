"""Builds y8a_entries.json (Y8a: caption keys + Voice Control names) for merge_strings.py.

The game name "Yaniv" stays untranslated everywhere (SPEC §8: same treatment as
"Euchre"/"Scopa"/"Whot" — a proper noun with no other-language equivalent, kept in Latin
script even inside Cyrillic/Japanese/Hindi sentences, matching every prior untranslated-name
game's precedent exactly, e.g. ru "Сыграем в Euchre!"/"...в Scopa!"/"...в Whot!").

Sentence templates are Whot's (docs/whot/l10n/w8a_entries.json) with "Whot" swapped for
"Yaniv", since both names are consonant-initial (no French elision either way: "au Whot" /
"au Yaniv") and both stay undeclined in Polish/Russian ("w Whot"/"w Yaniv", "в Whot"/"в Yaniv" —
unlike Idiot's declined "Idiocie", Idiot being a real Polish word and Yaniv/Whot not). Two
languages needed real grammar changes, not just substitution:
- Finnish: Whot's suffixed forms (Whotia/Whotissa/Whotiin) already use back-vowel harmony
  ("-ia"/"-issa"/"-iin"), and Yaniv's own vowels (a, i) still contain a back "a", so it takes
  the same back-harmony suffixes — straight substitution is correct here.
- Turkish: Whot's suffixed forms (Whot'ta/Whot'a) use back-vowel harmony because Whot's last
  vowel "o" is back. Turkish harmony goes by a word's *last* vowel, and Yaniv's last vowel "i"
  is front — so Yaniv takes the front forms instead: Yaniv'te/Yaniv'e (not Yaniv'ta/Yaniv'a).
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

add("Let's Play Yaniv!", "Yaniv invite caption/summary", row(
 "Lad os spille Yaniv!","Spielen wir Yaniv!","Spielen wir Yaniv!","¡Juguemos al Yaniv!","Pelataan Yanivia!","Jouons au Yaniv !","चलो Yaniv खेलते हैं!","Giochiamo a Yaniv!","Yaniv で遊ぼう！","Yaniv 한 판 어때요?","La oss spille Yaniv!","Laten we Yaniv spelen!","Zagrajmy w Yaniv!","Vamos jogar Yaniv!","Vamos jogar Yaniv!","Сыграем в Yaniv!","Nu spelar vi Yaniv!","Haydi Yaniv Oynayalım!","Cùng chơi Yaniv nào!","来玩 Yaniv 吧！","來玩 Yaniv 吧！"), True)
add("Your turn in Yaniv!", "Yaniv template message caption", row(
 "Din tur i Yaniv!","Du bist am Zug bei Yaniv!","Du bist am Zug bei Yaniv!","¡Tu turno en Yaniv!","Sinun vuorosi Yanivissa!","À vous de jouer au Yaniv !","Yaniv में आपकी बारी!","Tocca a te a Yaniv!","Yaniv であなたの番です！","Yaniv 당신의 차례입니다!","Din tur i Yaniv!","Jouw beurt in Yaniv!","Twoja tura w Yaniv!","Sua vez no Yaniv!","A tua vez no Yaniv!","Ваш ход в Yaniv!","Din tur i Yaniv!","Yaniv'te sıra sende!","Đến lượt bạn trong Yaniv!","Yaniv 该你啦！","輪到您玩 Yaniv 了！"), True)
add("I won in Yaniv!", "Yaniv template win caption/summary", row(
 "Jeg vandt i Yaniv!","Ich habe bei Yaniv gewonnen!","Ich habe bei Yaniv gewonnen!","¡Gané en Yaniv!","Voitin Yanivissa!","J'ai gagné au Yaniv !","मैं Yaniv में जीत गया!","Ho vinto a Yaniv!","Yaniv で勝利しました！","Yaniv에서 이겼습니다!","Jeg vant i Yaniv!","Ik heb gewonnen met Yaniv!","Wygrałem w Yaniv!","Eu ganhei no Yaniv!","Eu ganhei no Yaniv!","Я победил в Yaniv!","Jag vann i Yaniv!","Yaniv'te kazandım!","Tôi đã thắng ván Yaniv!","我在 Yaniv 中赢啦！","我在 Yaniv 中贏啦！"), True)
add("You won in Yaniv!", "Yaniv template win caption/summary", row(
 "Du vandt i Yaniv!","Du hast bei Yaniv gewonnen!","Du hast bei Yaniv gewonnen!","¡Ganaste en Yaniv!","Voitit Yanivissa!","Vous avez gagné au Yaniv !","आप Yaniv में जीत गए!","Hai vinto a Yaniv!","Yaniv であなたの勝ちです！","Yaniv에서 승리하셨습니다!","Du vant i Yaniv!","Je hebt gewonnen met Yaniv!","Wygrałeś w Yaniv!","Você venceu no Yaniv!","Venceste no Yaniv!","Вы победили в Yaniv!","Du vann i Yaniv!","Yaniv'te sen kazandın!","Bạn đã thắng Yaniv!","你在 Yaniv 中赢啦！","您在 Yaniv 中獲勝！"), True)
add("Joined Yaniv!", "Yaniv join caption/summary", row(
 "Deltog i Yaniv!","Yaniv beigetreten!","Yaniv beigetreten!","¡Se unió a Yaniv!","Liityit Yaniviin!","A rejoint Yaniv !","Yaniv में शामिल हुए!","Unito a Yaniv!","Yaniv に参加しました！","Yaniv에 참여했습니다!","Ble med i Yaniv!","Meegedaan aan Yaniv!","Dołączono do Yaniv!","Entrou no Yaniv!","Entrou no Yaniv!","Присоединился к Yaniv!","Gick med i Yaniv!","Yaniv'e katıldı!","Đã tham gia Yaniv!","已加入 Yaniv！","已加入 Yaniv！"), True)
add("Yaniv", "VoiceOver accessibility label / Voice Control input label for the Yaniv game (the game name is not translated)", row(
 "Yaniv","Yaniv","Yaniv","Yaniv","Yaniv","Yaniv","Yaniv","Yaniv","Yaniv","Yaniv","Yaniv","Yaniv","Yaniv","Yaniv","Yaniv","Yaniv","Yaniv","Yaniv","Yaniv","Yaniv","Yaniv"))
add("Yaniv game", "Voice Control input label – Yaniv game transcript bubble", row(
 "Yaniv-spil","Yaniv-Spiel","Yaniv-Spiel","Partida de Yaniv","Yaniv-peli","Partie de Yaniv","Yaniv गेम","Partita a Yaniv","Yanivのゲーム","Yaniv 게임","Yaniv-spill","Yaniv-spel","Gra w Yaniv","Jogo de Yaniv","Jogo de Yaniv","Игра Yaniv","Yaniv-spel","Yaniv oyunu","Trò Yaniv","Yaniv 游戏","Yaniv 遊戲"))
add("Yaniv card game", "Voice Control input label – Yaniv game transcript bubble", row(
 "Yaniv kortspil","Yaniv-Kartenspiel","Yaniv-Kartenspiel","Juego de cartas Yaniv","Yaniv-korttipeli","Jeu de cartes Yaniv","Yaniv ताश का खेल","Gioco di carte Yaniv","Yanivのカードゲーム","Yaniv 카드 게임","Yaniv kortspill","Yaniv kaartspel","Karciana gra Yaniv","Jogo de cartas Yaniv","Jogo de cartas Yaniv","Карточная игра Yaniv","Yaniv kortspel","Yaniv kart oyunu","Trò chơi bài Yaniv","Yaniv 纸牌游戏","Yaniv 紙牌遊戲"))
add("Yaniv Invite", "Voice Control input label – Yaniv game invite transcript bubble", row(
 "Yaniv invitation","Yaniv-Einladung","Yaniv-Einladung","Invitación de Yaniv","Yaniv-kutsu","Invitation Yaniv","Yaniv आमंत्रण","Invito Yaniv","Yaniv招待","Yaniv 초대","Yaniv invitasjon","Yaniv uitnodiging","Zaproszenie do Yaniv","Convite Yaniv","Convite Yaniv","Приглашение Yaniv","Yaniv inbjudan","Yaniv daveti","Mời Yaniv","Yaniv 邀请","Yaniv 邀請"))
add("Yaniv Game Invite", "Voice Control input label – Yaniv game invite transcript bubble", row(
 "Yaniv spilinvitation","Yaniv-Spieleinladung","Yaniv-Spieleinladung","Invitación a Yaniv","Yaniv-pelikutsu","Invitation à Yaniv","Yaniv गेम आमंत्रण","Invito a Yaniv","Yanivの招待","Yaniv 게임 초대","Yaniv spillinvitasjon","Yaniv spel-uitnodiging","Zaproszenie do gry w Yaniv","Convite para Yaniv","Convite para Yaniv","Приглашение в Yaniv","Yaniv spelinbjudan","Yaniv oyun daveti","Lời mời chơi Yaniv","Yaniv 游戏邀请","Yaniv 遊戲邀請"))

json.dump(E, open(__file__.replace("_build.py", "_entries.json"), "w", encoding="utf-8"), ensure_ascii=False, indent=2)
print(len(E), "keys")

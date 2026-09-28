"""Builds i8a_entries.json (I8a: caption keys + Voice Control names) for merge_strings.py.

The game name stays "Idiot" everywhere, grammar-adapted only where the language inflects it (fi Idiotia/Idiotissa/Idiotiin,
tr Idiot'ta/Idiot'a, pl Idiota/Idiocie). Forms follow Euchre E8a's wording.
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

add("Let's Play Idiot!", "Idiot invite caption/summary", row(
 "Lad os spille Idiot!","Spielen wir Idiot!","Spielen wir Idiot!","¡Juguemos al Idiot!","Pelataan Idiotia!","Jouons à l'Idiot !","चलो Idiot खेलते हैं!","Giochiamo a Idiot!","Idiot で遊ぼう！","Idiot 한 판 어때요?","La oss spille Idiot!","Laten we Idiot spelen!","Zagrajmy w Idiota!","Vamos jogar Idiot!","Vamos jogar Idiot!","Сыграем в Idiot!","Nu spelar vi Idiot!","Haydi Idiot Oynayalım!","Cùng chơi Idiot nào!","来玩 Idiot 吧！","來玩 Idiot 吧！"), True)
add("Your turn in Idiot!", "Idiot template message caption", row(
 "Din tur i Idiot!","Du bist am Zug bei Idiot!","Du bist am Zug bei Idiot!","¡Tu turno en Idiot!","Sinun vuorosi Idiotissa!","À vous de jouer à l'Idiot !","Idiot में आपकी बारी!","Tocca a te a Idiot!","Idiot であなたの番です！","Idiot 당신의 차례입니다!","Din tur i Idiot!","Jouw beurt in Idiot!","Twoja tura w Idiocie!","Sua vez no Idiot!","A tua vez no Idiot!","Ваш ход в Idiot!","Din tur i Idiot!","Idiot'ta sıra sende!","Đến lượt bạn trong Idiot!","Idiot 该你啦！","輪到您玩 Idiot 了！"), True)
add("I won in Idiot!", "Idiot template win caption/summary", row(
 "Jeg vandt i Idiot!","Ich habe bei Idiot gewonnen!","Ich habe bei Idiot gewonnen!","¡Gané en Idiot!","Voitin Idiotissa!","J'ai gagné à l'Idiot !","मैं Idiot में जीत गया!","Ho vinto a Idiot!","Idiot で勝利しました！","Idiot에서 이겼습니다!","Jeg vant i Idiot!","Ik heb gewonnen met Idiot!","Wygrałem w Idiocie!","Eu ganhei no Idiot!","Eu ganhei no Idiot!","Я победил в Idiot!","Jag vann i Idiot!","Idiot'ta kazandım!","Tôi đã thắng ván Idiot!","我在 Idiot 中赢啦！","我在 Idiot 中贏啦！"), True)
add("You won in Idiot!", "Idiot template win caption/summary", row(
 "Du vandt i Idiot!","Du hast bei Idiot gewonnen!","Du hast bei Idiot gewonnen!","¡Ganaste en Idiot!","Voitit Idiotissa!","Vous avez gagné à l'Idiot !","आप Idiot में जीत गए!","Hai vinto a Idiot!","Idiot であなたの勝ちです！","Idiot에서 승리하셨습니다!","Du vant i Idiot!","Je hebt gewonnen met Idiot!","Wygrałeś w Idiocie!","Você venceu no Idiot!","Venceste no Idiot!","Вы победили в Idiot!","Du vann i Idiot!","Idiot'ta sen kazandın!","Bạn đã thắng Idiot!","你在 Idiot 中赢啦！","您在 Idiot 中獲勝！"), True)
add("Joined Idiot!", "Idiot join caption/summary", row(
 "Deltog i Idiot!","Idiot beigetreten!","Idiot beigetreten!","¡Se unió a Idiot!","Liityit Idiotiin!","A rejoint l'Idiot !","Idiot में शामिल हुए!","Unito a Idiot!","Idiot に参加しました！","Idiot에 참여했습니다!","Ble med i Idiot!","Meegedaan aan Idiot!","Dołączono do Idiota!","Entrou no Idiot!","Entrou no Idiot!","Присоединился к Idiot!","Gick med i Idiot!","Idiot'a katıldı!","Đã tham gia Idiot!","已加入 Idiot！","已加入 Idiot！"), True)
add("Idiot", "Idiot VoiceOver/Voice Control name of the game (stays untranslated)", row(
 "Idiot","Idiot","Idiot","Idiot","Idiot","Idiot","Idiot","Idiot","Idiot","Idiot","Idiot","Idiot","Idiot","Idiot","Idiot","Idiot","Idiot","Idiot","Idiot","Idiot","Idiot"))
add("Idiot game", "Voice Control input label – Idiot game transcript bubble", row(
 "Idiot-spil","Idiot-Spiel","Idiot-Spiel","Partida de Idiot","Idiot-peli","Partie d'Idiot","Idiot गेम","Partita a Idiot","Idiotのゲーム","Idiot 게임","Idiot-spill","Idiot-spel","Gra w Idiota","Jogo de Idiot","Jogo de Idiot","Игра Idiot","Idiot-spel","Idiot oyunu","Trò Idiot","Idiot 游戏","Idiot 遊戲"))
add("Idiot card game", "Voice Control input label – Idiot game transcript bubble", row(
 "Idiot kortspil","Idiot-Kartenspiel","Idiot-Kartenspiel","Juego de cartas Idiot","Idiot-korttipeli","Jeu de cartes Idiot","Idiot ताश का खेल","Gioco di carte Idiot","Idiotのカードゲーム","Idiot 카드 게임","Idiot kortspill","Idiot kaartspel","Karciana gra Idiot","Jogo de cartas Idiot","Jogo de cartas Idiot","Карточная игра Idiot","Idiot kortspel","Idiot kart oyunu","Trò chơi bài Idiot","Idiot 纸牌游戏","Idiot 紙牌遊戲"))
add("Idiot Invite", "Voice Control input label – Idiot game invite transcript bubble", row(
 "Idiot invitation","Idiot-Einladung","Idiot-Einladung","Invitación de Idiot","Idiot-kutsu","Invitation Idiot","Idiot आमंत्रण","Invito Idiot","Idiot招待","Idiot 초대","Idiot invitasjon","Idiot uitnodiging","Zaproszenie do Idiota","Convite Idiot","Convite Idiot","Приглашение Idiot","Idiot inbjudan","Idiot daveti","Mời Idiot","Idiot 邀请","Idiot 邀請"))
add("Idiot Game Invite", "Voice Control input label – Idiot game invite transcript bubble", row(
 "Idiot spilinvitation","Idiot-Spieleinladung","Idiot-Spieleinladung","Invitación a Idiot","Idiot-pelikutsu","Invitation à l'Idiot","Idiot गेम आमंत्रण","Invito a Idiot","Idiotの招待","Idiot 게임 초대","Idiot spillinvitasjon","Idiot spel-uitnodiging","Zaproszenie do gry w Idiota","Convite para Idiot","Convite para Idiot","Приглашение в Idiot","Idiot spelinbjudan","Idiot oyun daveti","Lời mời chơi Idiot","Idiot 游戏邀请","Idiot 遊戲邀請"))

json.dump(E, open(__file__.replace("_build.py", "_entries.json"), "w", encoding="utf-8"), ensure_ascii=False, indent=2)
print(len(E), "keys")

"""Builds s8a_entries.json (S8a: caption/Voice Control names + bid/trick UI vocabulary) for merge_strings.py."""
import json
L = ["da","de","de-CH","es","fi","fr","hi","it","ja","ko","nb","nl","pl","pt-BR","pt-PT","ru","sv","tr","vi","zh-Hans","zh-Hant"]
def row(*vals):
    vals = list(vals)
    # allow shorthand: de-CH / pt-PT / zh-Hant given as None to copy sibling
    assert len(vals) == 21, len(vals)
    return dict(zip(L, vals))

def same(d):  # fill de-CH from de
    return d

E = {}
def add(key, comment, vals, manual=False):
    e = {"comment": comment, "localizations": vals}
    if manual: e["manual"] = True
    E[key] = e

# --- caption keys (manual: MessagesViewController NSLocalizedString) ---
add("Let's Play Spades!", "Spades invite transcript caption text", row(
 "Lad os spille Spar!","Spielen wir Pik!","Spielen wir Pik!","¡Juguemos a Picas!","Pelataan Pataa!","Jouons au Pique !","चलो हुकुम खेलते हैं!","Giochiamo a Picche!","スペードで遊ぼう！","스페이드 한 판 어때요?","La oss spille Spar!","Laten we Schoppen spelen!","Zagrajmy w Pik!","Vamos jogar Espadas!","Vamos jogar Espadas!","Сыграем в Пики!","Nu spelar vi Spader!","Haydi Maça Oynayalım!","Cùng chơi Bài Bích nào!","来玩黑桃牌吧！","來玩黑桃牌吧！"), True)
add("Your turn in Spades!", "Spades template message caption", row(
 "Din tur i Spar!","Du bist am Zug bei Pik!","Du bist am Zug bei Pik!","¡Tu turno en Picas!","Sinun vuorosi Padassa!","À vous de jouer au Pique !","हुकुम में आपकी बारी!","Tocca a te a Picche!","スペードであなたの番です！","스페이드 당신의 차례입니다!","Din tur i Spar!","Jouw beurt in Schoppen!","Twoja tura w Pik!","Sua vez em Espadas!","A tua vez em Espadas!","Ваш ход в Пиках!","Din tur i Spader!","Maça'da sıra sende!","Đến lượt bạn trong Bài Bích!","黑桃牌该你啦！","輪到您玩黑桃牌了！"), True)
add("I won in Spades!", "Spades template win caption/summary", row(
 "Jeg vandt i Spar!","Ich habe in Pik gewonnen!","Ich habe in Pik gewonnen!","¡Gané en Picas!","Voitin Padassa!","J'ai gagné au Pique !","मैं हुकुम में जीत गया!","Ho vinto a Picche!","スペードで勝利しました！","스페이드에서 이겼습니다!","Jeg vant i Spar!","Ik heb gewonnen met Schoppen!","Wygrałem w Pik!","Eu ganhei em Espadas!","Eu ganhei em Espadas!","Я победил в Пиках!","Jag vann i Spader!","Maça'da kazandım!","Tôi đã thắng ván Bài Bích!","我在黑桃牌中赢啦！","我在黑桃牌中贏啦！"), True)
add("You won in Spades!", "Spades template win caption/summary", row(
 "Du vandt i Spar!","Du hast in Pik gewonnen!","Du hast in Pik gewonnen!","¡Ganaste en Picas!","Voitit Padassa!","Vous avez gagné au Pique !","आप हुकुम में जीत गए!","Hai vinto a Picche!","スペードであなたの勝ちです！","스페이드에서 승리하셨습니다!","Du vant i Spar!","Je hebt gewonnen met Schoppen!","Wygrałeś w Pik!","Você venceu em Espadas!","Venceste em Espadas!","Вы победили в Пиках!","Du vann i Spader!","Maça'da sen kazandın!","Bạn đã thắng Bài Bích!","你在黑桃牌中赢啦！","您在黑桃牌中獲勝！"), True)
add("Joined Spades!", "Spades join caption/summary", row(
 "Deltog i Spar!","Pik beigetreten!","Pik beigetreten!","¡Se unió a Picas!","Liityit Pataan!","A rejoint Pique !","हुकुम में शामिल हुए!","Unito a Picche!","スペードに参加しました！","스페이드에 참여했습니다!","Ble med i Spar!","Meegedaan aan Schoppen!","Dołączono do Pik!","Entrou em Espadas!","Entrou em Espadas!","Присоединился к Пикам!","Gick med i Spader!","Maça'ya katıldı!","Đã tham gia Bài Bích!","已加入黑桃牌！","已加入黑桃牌！"), True)

# --- Voice Control labels (extracted) ---
add("Spades game", "Voice Control input label – Spades game transcript bubble", row(
 "Spar-spil","Pik-Spiel","Pik-Spiel","Partida de Picas","Pata-peli","Partie de Pique","हुकुम गेम","Partita a Picche","スペードのゲーム","스페이드 게임","Spar-spill","Schoppen-spel","Gra w Pik","Jogo de Espadas","Jogo de Espadas","Игра Пики","Spader-spel","Maça oyunu","Trò Bài Bích","黑桃牌游戏","黑桃牌遊戲"))
add("Spades card game", "Voice Control input label – Spades game transcript bubble", row(
 "Spar kortspil","Pik-Kartenspiel","Pik-Kartenspiel","Juego de cartas Picas","Pata-korttipeli","Jeu de cartes Pique","हुकुम ताश का खेल","Gioco di carte Picche","スペードのカードゲーム","스페이드 카드 게임","Spar kortspill","Schoppen kaartspel","Karciana gra Pik","Jogo de cartas Espadas","Jogo de cartas Espadas","Карточная игра Пики","Spader kortspel","Maça kart oyunu","Trò chơi bài Bích","黑桃牌游戏","黑桃牌遊戲"))
add("Spades Invite", "Voice Control input label – Spades game invite transcript bubble", row(
 "Spar invitation","Pik-Einladung","Pik-Einladung","Invitación de Picas","Pata-kutsu","Invitation Pique","हुकुम आमंत्रण","Invito Picche","スペード招待","스페이드 초대","Spar invitasjon","Schoppen uitnodiging","Zaproszenie do Pik","Convite Espadas","Convite Espadas","Приглашение Пики","Spader inbjudan","Maça daveti","Mời Bài Bích","黑桃牌邀请","黑桃牌邀請"))
add("Spades Game Invite", "Voice Control input label – Spades game invite transcript bubble", row(
 "Spar spilinvitation","Pik-Spieleinladung","Pik-Spieleinladung","Invitación a Picas","Pata-pelikutsu","Invitation Pique","हुकुम गेम आमंत्रण","Invito a Picche","スペードの招待","스페이드 게임 초대","Spar spillinvitasjon","Schoppen spel-uitnodiging","Zaproszenie do gry w Pik","Convite para Espadas","Convite para Espadas","Приглашение в Пики","Spader spelinbjudan","Maça oyun daveti","Lời mời chơi Bài Bích","黑桃牌游戏邀请","黑桃牌遊戲邀請"))

# --- bid/trick vocabulary (extracted) ---
add("Bid", "Spades button that confirms the selected bid / Spades Voice Control input label", row(
 "Byd","Bieten","Bieten","Pujar","Tarjoa","Annoncer","बोली","Dichiara","ビッド","입찰","By","Bieden","Licytuj","Licitar","Licitar","Заказать","Buda","Teklif ver","Đặt cược","叫牌","叫牌"))
add("Bid %lld", "Spades label for what a seat bid this hand. %lld is the number of tricks, 1 to 13", row(
 "Bud %lld","Gebot %lld","Gebot %lld","Puja %lld","Tarjous %lld","Annonce %lld","बोली %lld","Dichiarazione %lld","ビッド %lld","입찰 %lld","Bud %lld","Bod %lld","Odzywka %lld","Lance %lld","Lance %lld","Заказ %lld","Bud %lld","Teklif %lld","Cược %lld","叫牌 %lld","叫牌 %lld"))
add("Nil", "Spades: a bid to take no tricks at all", row(
 "Nul","Null","Null","Nulo","Nolla","Nul","शून्य","Zero","ニル","닐","Nul","Nul","Zero","Nulo","Nulo","Ноль","Noll","Sıfır","Không","零墩","零墩"))
add("Confirm", "Spades Voice Control input label", row(
 "Bekræft","Bestätigen","Bestätigen","Confirmar","Vahvista","Confirmer","पुष्टि करें","Conferma","確定","확인","Bekreft","Bevestigen","Potwierdź","Confirmar","Confirmar","Подтвердить","Bekräfta","Onayla","Xác nhận","确认","確認"))
add("Confirm bid", "Spades Voice Control input label", row(
 "Bekræft bud","Gebot bestätigen","Gebot bestätigen","Confirmar puja","Vahvista tarjous","Confirmer l'annonce","बोली की पुष्टि करें","Conferma dichiarazione","ビッドを確定","입찰 확인","Bekreft bud","Bod bevestigen","Potwierdź odzywkę","Confirmar lance","Confirmar lance","Подтвердить заказ","Bekräfta bud","Teklifi onayla","Xác nhận cược","确认叫牌","確認叫牌"))
add("Confirms your bid.", "Spades VoiceOver hint for the confirm bid button", row(
 "Bekræfter dit bud.","Bestätigt dein Gebot.","Bestätigt dein Gebot.","Confirma tu puja.","Vahvistaa tarjouksesi.","Confirme votre annonce.","आपकी बोली की पुष्टि करता है।","Conferma la tua dichiarazione.","あなたのビッドを確定します。","입찰을 확인합니다.","Bekrefter budet ditt.","Bevestigt je bod.","Potwierdza twoją odzywkę.","Confirma seu lance.","Confirma o teu lance.","Подтверждает ваш заказ.","Bekräftar ditt bud.","Teklifini onaylar.","Xác nhận lượt cược của bạn.","确认你的叫牌。","確認您的叫牌。"))
add("Current trick", "Spades VoiceOver label for the cards played to the trick in progress", row(
 "Nuværende stik","Aktueller Stich","Aktueller Stich","Baza actual","Nykyinen lyönti","Pli en cours","मौजूदा चाल","Presa in corso","現在のトリック","현재 트릭","Nåværende stikk","Huidige slag","Bieżąca lewa","Vaza atual","Vaza atual","Текущая взятка","Aktuellt stick","Geçerli el","Lượt đánh hiện tại","当前这一墩","當前這一墩"))
add("No cards played", "Spades VoiceOver value for an empty trick", row(
 "Ingen kort spillet","Keine Karten gespielt","Keine Karten gespielt","Ninguna carta jugada","Ei pelattuja kortteja","Aucune carte jouée","कोई पत्ता नहीं खेला गया","Nessuna carta giocata","出されたカードはありません","낸 카드가 없습니다","Ingen kort spilt","Geen kaarten gespeeld","Nie zagrano żadnych kart","Nenhuma carta jogada","Nenhuma carta jogada","Карты не сыграны","Inga kort spelade","Oynanan kart yok","Chưa có lá bài nào được đánh","还没有出牌","還沒有出牌"))
add("Can't play this card", "Spades VoiceOver value for a card in hand that isn't allowed on the current trick", row(
 "Kan ikke spille dette kort","Diese Karte kann nicht gespielt werden","Diese Karte kann nicht gespielt werden","No se puede jugar esta carta","Tätä korttia ei voi pelata","Impossible de jouer cette carte","यह पत्ता नहीं खेला जा सकता","Impossibile giocare questa carta","このカードは出せません","이 카드는 낼 수 없습니다","Kan ikke spille dette kortet","Deze kaart kan niet worden gespeeld","Nie można zagrać tej karty","Não é possível jogar esta carta","Não é possível jogar esta carta","Эту карту нельзя сыграть","Det går inte att spela det här kortet","Bu kart oynanamaz","Không thể đánh lá bài này","无法打出这张牌","無法打出這張牌"))

json.dump(E, open(__file__.replace("_build.py", "_entries.json"), "w", encoding="utf-8"), ensure_ascii=False, indent=2)
print(len(E), "keys")

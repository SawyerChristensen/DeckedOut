"""Builds e8a_entries.json (E8a: caption/Voice Control names + bidding and discard vocabulary) for merge_strings.py.

The game name "Euchre" stays as-is in every language (SPEC §8). `euchre.pass` is an identifier key (English "Pass"),
kept apart from Hearts' "Pass" (hand cards over); merge it, then add its `en` value with the extra step below.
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

# --- caption keys (manual: MessagesViewController NSLocalizedString) ---
add("Let's Play Euchre!", "Euchre invite caption/summary", row(
 "Lad os spille Euchre!","Spielen wir Euchre!","Spielen wir Euchre!","¡Juguemos al Euchre!","Pelataan Euchrea!","Jouons à l'Euchre !","चलो Euchre खेलते हैं!","Giochiamo a Euchre!","Euchre で遊ぼう！","Euchre 한 판 어때요?","La oss spille Euchre!","Laten we Euchre spelen!","Zagrajmy w Euchre!","Vamos jogar Euchre!","Vamos jogar Euchre!","Сыграем в Euchre!","Nu spelar vi Euchre!","Haydi Euchre Oynayalım!","Cùng chơi Euchre nào!","来玩 Euchre 吧！","來玩 Euchre 吧！"), True)
add("Your turn in Euchre!", "Euchre template message caption", row(
 "Din tur i Euchre!","Du bist am Zug bei Euchre!","Du bist am Zug bei Euchre!","¡Tu turno en Euchre!","Sinun vuorosi Euchressa!","À vous de jouer à l'Euchre !","Euchre में आपकी बारी!","Tocca a te a Euchre!","Euchre であなたの番です！","Euchre 당신의 차례입니다!","Din tur i Euchre!","Jouw beurt in Euchre!","Twoja tura w Euchre!","Sua vez no Euchre!","A tua vez no Euchre!","Ваш ход в Euchre!","Din tur i Euchre!","Euchre'de sıra sende!","Đến lượt bạn trong Euchre!","Euchre 该你啦！","輪到您玩 Euchre 了！"), True)
add("I won in Euchre!", "Euchre template win caption/summary", row(
 "Jeg vandt i Euchre!","Ich habe bei Euchre gewonnen!","Ich habe bei Euchre gewonnen!","¡Gané en Euchre!","Voitin Euchressa!","J'ai gagné à l'Euchre !","मैं Euchre में जीत गया!","Ho vinto a Euchre!","Euchre で勝利しました！","Euchre에서 이겼습니다!","Jeg vant i Euchre!","Ik heb gewonnen met Euchre!","Wygrałem w Euchre!","Eu ganhei no Euchre!","Eu ganhei no Euchre!","Я победил в Euchre!","Jag vann i Euchre!","Euchre'de kazandım!","Tôi đã thắng ván Euchre!","我在 Euchre 中赢啦！","我在 Euchre 中贏啦！"), True)
add("You won in Euchre!", "Euchre template win caption/summary", row(
 "Du vandt i Euchre!","Du hast bei Euchre gewonnen!","Du hast bei Euchre gewonnen!","¡Ganaste en Euchre!","Voitit Euchressa!","Vous avez gagné à l'Euchre !","आप Euchre में जीत गए!","Hai vinto a Euchre!","Euchre であなたの勝ちです！","Euchre에서 승리하셨습니다!","Du vant i Euchre!","Je hebt gewonnen met Euchre!","Wygrałeś w Euchre!","Você venceu no Euchre!","Venceste no Euchre!","Вы победили в Euchre!","Du vann i Euchre!","Euchre'de sen kazandın!","Bạn đã thắng Euchre!","你在 Euchre 中赢啦！","您在 Euchre 中獲勝！"), True)
add("Joined Euchre!", "Euchre join caption/summary", row(
 "Deltog i Euchre!","Euchre beigetreten!","Euchre beigetreten!","¡Se unió a Euchre!","Liityit Euchreen!","A rejoint l'Euchre !","Euchre में शामिल हुए!","Unito a Euchre!","Euchre に参加しました！","Euchre에 참여했습니다!","Ble med i Euchre!","Meegedaan aan Euchre!","Dołączono do Euchre!","Entrou no Euchre!","Entrou no Euchre!","Присоединился к Euchre!","Gick med i Euchre!","Euchre'ye katıldı!","Đã tham gia Euchre!","已加入 Euchre！","已加入 Euchre！"), True)

# --- Voice Control / VoiceOver labels (extracted) ---
add("Euchre", "VoiceOver accessibility label for the Euchre game transcript bubble / Voice Control input label (the game name is not translated)", row(*["Euchre"] * 21))
add("Euchre game", "Voice Control input label – Euchre game transcript bubble", row(
 "Euchre-spil","Euchre-Spiel","Euchre-Spiel","Partida de Euchre","Euchre-peli","Partie d'Euchre","Euchre गेम","Partita a Euchre","Euchreのゲーム","Euchre 게임","Euchre-spill","Euchre-spel","Gra w Euchre","Jogo de Euchre","Jogo de Euchre","Игра Euchre","Euchre-spel","Euchre oyunu","Trò Euchre","Euchre 游戏","Euchre 遊戲"))
add("Euchre card game", "Voice Control input label – Euchre game transcript bubble", row(
 "Euchre kortspil","Euchre-Kartenspiel","Euchre-Kartenspiel","Juego de cartas Euchre","Euchre-korttipeli","Jeu de cartes Euchre","Euchre ताश का खेल","Gioco di carte Euchre","Euchreのカードゲーム","Euchre 카드 게임","Euchre kortspill","Euchre kaartspel","Karciana gra Euchre","Jogo de cartas Euchre","Jogo de cartas Euchre","Карточная игра Euchre","Euchre kortspel","Euchre kart oyunu","Trò chơi bài Euchre","Euchre 纸牌游戏","Euchre 紙牌遊戲"))
add("Euchre Invite", "Voice Control input label – Euchre game invite transcript bubble", row(
 "Euchre invitation","Euchre-Einladung","Euchre-Einladung","Invitación de Euchre","Euchre-kutsu","Invitation Euchre","Euchre आमंत्रण","Invito Euchre","Euchre招待","Euchre 초대","Euchre invitasjon","Euchre uitnodiging","Zaproszenie do Euchre","Convite Euchre","Convite Euchre","Приглашение Euchre","Euchre inbjudan","Euchre daveti","Mời Euchre","Euchre 邀请","Euchre 邀請"))
add("Euchre Game Invite", "Voice Control input label – Euchre game invite transcript bubble", row(
 "Euchre spilinvitation","Euchre-Spieleinladung","Euchre-Spieleinladung","Invitación a Euchre","Euchre-pelikutsu","Invitation à l'Euchre","Euchre गेम आमंत्रण","Invito a Euchre","Euchreの招待","Euchre 게임 초대","Euchre spillinvitasjon","Euchre spel-uitnodiging","Zaproszenie do gry w Euchre","Convite para Euchre","Convite para Euchre","Приглашение в Euchre","Euchre spelinbjudan","Euchre oyun daveti","Lời mời chơi Euchre","Euchre 游戏邀请","Euchre 遊戲邀請"))

# --- bidding vocabulary (extracted) ---
# same words as the existing "Go" key (skip-turn pass), not Hearts' "hand cards over" Pass
add("euchre.pass", "Euchre: decline the up-card or the chance to name trump (button, pill, Voice Control label). English is \"Pass\"; kept apart from Hearts' \"Pass\", which hands cards over", row(
 "Pas","Passen","Passen","Paso","Passi","Passe","पास","Passo","パス","패스","Pass","Passen","Pas","Passo","Passo","Пас","Pass","Pas","Bỏ lượt","过牌","過牌"))
add("Order up", "Euchre round 1 button that makes the up-card's suit trump and gives the dealer the card", row(
 "Tag op","Aufnehmen","Aufnehmen","Que la recoja","Ota käteen","Faire prendre","उठवाएँ","Fai prendere","拾わせる","가져가게 하기","Ta opp","Oppakken","Niech weźmie","Mandar pegar","Mandar pegar","Взять","Ta upp","Aldır","Bắt lấy","让庄家拿","讓莊家拿"))
add("Order it up", "Euchre Voice Control input label", row(
 "Lad giveren tage den","Geber nimmt auf","Geber nimmt auf","Que la recoja el repartidor","Jakaja ottaa","Le donneur prend","डीलर उठाए","Il mazziere prende","親が拾う","딜러가 가져가기","La giveren ta den","Gever pakt op","Rozdający bierze","Quem distribui pega","Quem distribui pega","Сдающий берёт","Kortgivaren tar upp","Dağıtan alsın","Người chia bài lấy","庄家拿牌","莊家拿牌"))
add("Order up %@", "Euchre VoiceOver label for the round 1 button. %@ is the up-card's suit", row(
 "Tag op: %@","Aufnehmen: %@","Aufnehmen: %@","Que la recoja: %@","Ota käteen: %@","Faire prendre : %@","उठवाएँ: %@","Fai prendere: %@","拾わせる: %@","가져가게 하기: %@","Ta opp: %@","Oppakken: %@","Niech weźmie: %@","Mandar pegar: %@","Mandar pegar: %@","Взять: %@","Ta upp: %@","Aldır: %@","Bắt lấy: %@","让庄家拿：%@","讓莊家拿：%@"))
add("Name %@", "Euchre VoiceOver label for a round 2 button that names this suit as trump. %@ is the suit", row(
 "Vælg %@ som trumf","%@ als Trumpf nennen","%@ als Trumpf nennen","Nombrar %@ como triunfo","Valitse valtiksi: %@","Nommer %@ comme atout","तुरुप घोषित करें: %@","Dichiara %@ come briscola","切り札に指定: %@","으뜸패 지정: %@","Velg %@ som trumf","Noem %@ als troef","Wybierz %@ jako atut","Escolher %@ como trunfo","Escolher %@ como trunfo","Козырь: %@","Välj %@ som trumf","Koz olarak belirle: %@","Chọn %@ làm chủ bài","指定%@为将牌","指定%@為將牌"))
add("Makes this suit trump.", "Euchre VoiceOver hint for a button that names trump", row(
 "Gør denne kulør til trumf.","Macht diese Farbe zum Trumpf.","Macht diese Farbe zum Trumpf.","Convierte este palo en triunfo.","Tekee tästä maasta valtin.","Fait de cette couleur l'atout.","इस सूट को तुरुप बनाता है।","Rende questo seme la briscola.","このスートを切り札にします。","이 무늬를 으뜸패로 정합니다.","Gjør denne fargen til trumf.","Maakt deze kleur troef.","Ustanawia ten kolor atutem.","Torna este naipe o trunfo.","Torna este naipe o trunfo.","Делает эту масть козырем.","Gör den här färgen till trumf.","Bu takımı koz yapar.","Chọn chất này làm chủ bài.","将此花色定为将牌。","將此花色定為將牌。"))
add("Go alone", "Euchre toggle: the caller plays without their partner for a bigger score / Voice Control input label", row(
 "Spil alene","Allein spielen","Allein spielen","Jugar solo","Pelaa yksin","Jouer seul","अकेले खेलें","Gioca da solo","一人で戦う","혼자 하기","Spill alene","Alleen spelen","Gra solo","Jogar sozinho","Jogar sozinho","Играть соло","Spela ensam","Tek başına oyna","Chơi một mình","单打","單打"))
add("Applies to your next call.", "Euchre VoiceOver hint for the go alone toggle", row(
 "Gælder dit næste kald.","Gilt für deine nächste Ansage.","Gilt für deine nächste Ansage.","Se aplica a tu próxima llamada.","Koskee seuraavaa ilmoitustasi.","S'applique à votre prochaine annonce.","आपकी अगली घोषणा पर लागू होता है।","Vale per la tua prossima chiamata.","次のコールに適用されます。","다음 선언에 적용됩니다.","Gjelder ditt neste kall.","Geldt voor je volgende call.","Dotyczy Twojego następnego zgłoszenia.","Vale para a sua próxima chamada.","Vale para a tua próxima chamada.","Действует на ваш следующий заказ.","Gäller ditt nästa anrop.","Bir sonraki çağrına uygulanır.","Áp dụng cho lần gọi tiếp theo của bạn.","适用于你的下一次叫牌。","適用於您的下一次叫牌。"))
add("Alone", "Euchre badge on the player who named trump and is playing without their partner / Voice Control input label", row(
 "Alene","Allein","Allein","Solo","Yksin","Seul","अकेला","Solo","一人","혼자","Alene","Alleen","Sam","Sozinho","Sozinho","Соло","Ensam","Tek","Một mình","单打","單打"))
add("No", "Euchre Voice Control input label for declining (same as Pass)", row(
 "Nej","Nein","Nein","No","Ei","Non","नहीं","No","いいえ","아니요","Nei","Nee","Nie","Não","Não","Нет","Nej","Hayır","Không","不","不"))
add("Up-card", "Euchre VoiceOver label for the face-up card the dealer may pick up during the first bidding round", row(
 "Åbent kort","Aufgedeckte Karte","Aufgedeckte Karte","Carta descubierta","Avattu kortti","Carte retournée","खुला कार्ड","Carta scoperta","めくり札","공개 카드","Åpent kort","Opgeslagen kaart","Odkryta karta","Carta virada","Carta virada","Открытая карта","Uppvänt kort","Açık kart","Lá bài lật ngửa","翻开的牌","翻開的牌"))
add("Turned down", "Euchre VoiceOver value for the up-card once every seat passed on it in the first bidding round", row(
 "Vendt om","Umgedreht","Umgedreht","Boca abajo","Käännetty alas","Retournée face cachée","उल्टा किया गया","Coperta","伏せ済み","뒤집힘","Snudd","Omgedraaid","Odwrócona","Virada para baixo","Virada para baixo","Перевёрнута","Nedvänt","Kapatıldı","Đã úp xuống","已扣下","已蓋下"))

# --- discard vocabulary (extracted) ---
add("Choose a card to discard", "Euchre prompt shown to the dealer after picking up the up-card", row(
 "Vælg et kort at kassere","Wähle eine Karte zum Abwerfen","Wähle eine Karte zum Abwerfen","Elige una carta para descartar","Valitse hylättävä kortti","Choisissez une carte à défausser","फेंकने के लिए एक कार्ड चुनें","Scegli una carta da scartare","捨てるカードを選んでください","버릴 카드를 선택하세요","Velg et kort å kaste","Kies een kaart om weg te gooien","Wybierz kartę do odrzucenia","Escolha uma carta para descartar","Escolhe uma carta para descartar","Выберите карту для сброса","Välj ett kort att slänga","Atılacak bir kart seç","Chọn một lá để bỏ","选择一张要弃的牌","選擇一張要棄的牌"))
add("Discard", "Euchre button that confirms the dealer's discard / Voice Control input label", row(
 "Kassér","Abwerfen","Abwerfen","Descartar","Hylkää","Défausser","फेंकें","Scarta","捨てる","버리기","Kast","Weggooien","Odrzuć","Descartar","Descartar","Сбросить","Släng","At","Bỏ bài","弃牌","棄牌"))
add("Discards the selected card.", "Euchre VoiceOver hint for the confirm discard button", row(
 "Kasserer det valgte kort.","Wirft die ausgewählte Karte ab.","Wirft die ausgewählte Karte ab.","Descarta la carta seleccionada.","Hylkää valitun kortin.","Défausse la carte sélectionnée.","चुने हुए कार्ड को फेंकता है।","Scarta la carta selezionata.","選んだカードを捨てます。","선택한 카드를 버립니다.","Kaster det valgte kortet.","Gooit de geselecteerde kaart weg.","Odrzuca wybraną kartę.","Descarta a carta selecionada.","Descarta a carta selecionada.","Сбрасывает выбранную карту.","Slänger det valda kortet.","Seçilen kartı atar.","Bỏ lá bài đã chọn.","弃掉所选的牌。","棄掉所選的牌。"))
add("Confirm discard", "Euchre Voice Control input label", row(
 "Bekræft kassering","Abwurf bestätigen","Abwurf bestätigen","Confirmar descarte","Vahvista hylkäys","Confirmer la défausse","फेंकने की पुष्टि करें","Conferma scarto","捨てるカードを確定","버리기 확인","Bekreft kasting","Weggooien bevestigen","Potwierdź odrzucenie","Confirmar descarte","Confirmar descarte","Подтвердить сброс","Bekräfta slängning","Atmayı onayla","Xác nhận bỏ bài","确认弃牌","確認棄牌"))
add("Dealer is discarding…", "Euchre note shown to everyone but the dealer while the dealer picks a card to discard", row(
 "Giveren kasserer…","Geber wirft ab…","Geber wirft ab…","El repartidor descarta…","Jakaja hylkää…","Le donneur défausse…","डीलर पत्ता फेंक रहा है…","Il mazziere scarta…","親が捨てています…","딜러가 버리는 중…","Giveren kaster…","De gever gooit weg…","Rozdający odrzuca…","Quem distribui está descartando…","Quem distribui está a descartar…","Сдающий сбрасывает…","Kortgivaren slänger…","Kağıt dağıtan atıyor…","Người chia bài đang bỏ bài…","庄家正在弃牌…","莊家正在棄牌…"))
add("Everyone passed", "Euchre banner shown when every seat passed in both bidding rounds and the hand is redealt", row(
 "Alle passede","Alle haben gepasst","Alle haben gepasst","Todos pasaron","Kaikki passasivat","Tout le monde a passé","सभी ने पास किया","Tutti hanno passato","全員パスしました","모두 패스했습니다","Alle passet","Iedereen heeft gepast","Wszyscy spasowali","Todos passaram","Todos passaram","Все спасовали","Alla passade","Herkes pas geçti","Mọi người đều bỏ lượt","所有人都过牌了","所有人都過牌了"))
add("Selected", "Euchre VoiceOver value for the card picked to discard", row(
 "Valgt","Ausgewählt","Ausgewählt","Seleccionada","Valittu","Sélectionnée","चुना गया","Selezionata","選択済み","선택됨","Valgt","Geselecteerd","Wybrana","Selecionada","Selecionada","Выбрана","Vald","Seçildi","Đã chọn","已选择","已選擇"))

json.dump(E, open(__file__.replace("_build.py", "_entries.json"), "w", encoding="utf-8"), ensure_ascii=False, indent=2)
print(len(E), "keys")

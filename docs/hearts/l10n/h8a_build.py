"""Builds h8a_entries.json (H8a: caption/Voice Control names + passing UI vocabulary) for merge_strings.py."""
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
add("Let's Play Hearts!", "Hearts invite caption/summary", row(
 "Lad os spille Hjerter!","Spielen wir Herz!","Spielen wir Herz!","¡Juguemos a Corazones!","Pelataan Herttaa!","Jouons aux Cœurs !","चलो पान खेलते हैं!","Giochiamo a Cuori!","ハートで遊ぼう！","하트 한 판 어때요?","La oss spille Hjerter!","Laten we Harten spelen!","Zagrajmy w Kierki!","Vamos jogar Copas!","Vamos jogar Copas!","Сыграем в Червы!","Nu spelar vi Hjärter!","Haydi Kupa Oynayalım!","Cùng chơi Bài Cơ nào!","来玩红桃牌吧！","來玩紅心牌吧！"), True)
add("Your turn in Hearts!", "Hearts template message caption", row(
 "Din tur i Hjerter!","Du bist am Zug bei Herz!","Du bist am Zug bei Herz!","¡Tu turno en Corazones!","Sinun vuorosi Hertassa!","À vous de jouer aux Cœurs !","पान में आपकी बारी!","Tocca a te a Cuori!","ハートであなたの番です！","하트 당신의 차례입니다!","Din tur i Hjerter!","Jouw beurt in Harten!","Twoja tura w Kierkach!","Sua vez em Copas!","A tua vez em Copas!","Ваш ход в Червах!","Din tur i Hjärter!","Kupa'da sıra sende!","Đến lượt bạn trong Bài Cơ!","红桃牌该你啦！","輪到您玩紅心牌了！"), True)
add("I won in Hearts!", "Hearts template win caption/summary", row(
 "Jeg vandt i Hjerter!","Ich habe in Herz gewonnen!","Ich habe in Herz gewonnen!","¡Gané en Corazones!","Voitin Hertassa!","J'ai gagné aux Cœurs !","मैं पान में जीत गया!","Ho vinto a Cuori!","ハートで勝利しました！","하트에서 이겼습니다!","Jeg vant i Hjerter!","Ik heb gewonnen met Harten!","Wygrałem w Kierki!","Eu ganhei em Copas!","Eu ganhei em Copas!","Я победил в Червах!","Jag vann i Hjärter!","Kupa'da kazandım!","Tôi đã thắng ván Bài Cơ!","我在红桃牌中赢啦！","我在紅心牌中贏啦！"), True)
add("You won in Hearts!", "Hearts template win caption/summary", row(
 "Du vandt i Hjerter!","Du hast in Herz gewonnen!","Du hast in Herz gewonnen!","¡Ganaste en Corazones!","Voitit Hertassa!","Vous avez gagné aux Cœurs !","आप पान में जीत गए!","Hai vinto a Cuori!","ハートであなたの勝ちです！","하트에서 승리하셨습니다!","Du vant i Hjerter!","Je hebt gewonnen met Harten!","Wygrałeś w Kierki!","Você venceu em Copas!","Venceste em Copas!","Вы победили в Червах!","Du vann i Hjärter!","Kupa'da sen kazandın!","Bạn đã thắng Bài Cơ!","你在红桃牌中赢啦！","您在紅心牌中獲勝！"), True)
add("Joined Hearts!", "Hearts join caption/summary", row(
 "Deltog i Hjerter!","Herz beigetreten!","Herz beigetreten!","¡Se unió a Corazones!","Liityit Herttaan!","A rejoint les Cœurs !","पान में शामिल हुए!","Unito a Cuori!","ハートに参加しました！","하트에 참여했습니다!","Ble med i Hjerter!","Meegedaan aan Harten!","Dołączono do Kierek!","Entrou em Copas!","Entrou em Copas!","Присоединился к Червам!","Gick med i Hjärter!","Kupa'ya katıldı!","Đã tham gia Bài Cơ!","已加入红桃牌！","已加入紅心牌！"), True)

# --- Voice Control labels (extracted) ---
add("Hearts game", "Voice Control input label – Hearts game transcript bubble", row(
 "Hjerter-spil","Herz-Spiel","Herz-Spiel","Partida de Corazones","Hertta-peli","Partie de Cœurs","पान गेम","Partita a Cuori","ハートのゲーム","하트 게임","Hjerter-spill","Harten-spel","Gra w Kierki","Jogo de Copas","Jogo de Copas","Игра Червы","Hjärter-spel","Kupa oyunu","Trò Bài Cơ","红桃牌游戏","紅心牌遊戲"))
add("Hearts card game", "Voice Control input label – Hearts game transcript bubble", row(
 "Hjerter kortspil","Herz-Kartenspiel","Herz-Kartenspiel","Juego de cartas Corazones","Hertta-korttipeli","Jeu de cartes Cœurs","पान ताश का खेल","Gioco di carte Cuori","ハートのカードゲーム","하트 카드 게임","Hjerter kortspill","Harten kaartspel","Karciana gra Kierki","Jogo de cartas Copas","Jogo de cartas Copas","Карточная игра Червы","Hjärter kortspel","Kupa kart oyunu","Trò chơi bài Cơ","红桃牌游戏","紅心牌遊戲"))
add("Hearts Invite", "Voice Control input label – Hearts game invite transcript bubble", row(
 "Hjerter invitation","Herz-Einladung","Herz-Einladung","Invitación de Corazones","Hertta-kutsu","Invitation Cœurs","पान आमंत्रण","Invito Cuori","ハート招待","하트 초대","Hjerter invitasjon","Harten uitnodiging","Zaproszenie do Kierek","Convite Copas","Convite Copas","Приглашение Червы","Hjärter inbjudan","Kupa daveti","Mời Bài Cơ","红桃牌邀请","紅心牌邀請"))
add("Hearts Game Invite", "Voice Control input label – Hearts game invite transcript bubble", row(
 "Hjerter spilinvitation","Herz-Spieleinladung","Herz-Spieleinladung","Invitación a Corazones","Hertta-pelikutsu","Invitation aux Cœurs","पान गेम आमंत्रण","Invito a Cuori","ハートの招待","하트 게임 초대","Hjerter spillinvitasjon","Harten spel-uitnodiging","Zaproszenie do gry w Kierki","Convite para Copas","Convite para Copas","Приглашение в Червы","Hjärter spelinbjudan","Kupa oyun daveti","Lời mời chơi Bài Cơ","红桃牌游戏邀请","紅心牌遊戲邀請"))

# --- passing vocabulary (extracted) ---
add("Pass", "Hearts button that confirms the 3 cards picked to pass / Hearts Voice Control input label", row(
 "Giv videre","Weitergeben","Weitergeben","Pasar","Anna","Donner","दें","Passa","渡す","넘기기","Gi videre","Doorgeven","Przekaż","Passar","Passar","Передать","Ge","Ver","Chuyển","传牌","傳牌"))
add("Pass 3 cards left", "Hearts prompt: choose 3 cards to pass to the player on your left", row(
 "Giv 3 kort til venstre","3 Karten nach links weitergeben","3 Karten nach links weitergeben","Pasa 3 cartas a la izquierda","Anna 3 korttia vasemmalle","Donnez 3 cartes à gauche","3 पत्ते बाईं ओर दें","Passa 3 carte a sinistra","3枚のカードを左に渡す","카드 3장을 왼쪽으로 넘기세요","Gi 3 kort til venstre","Geef 3 kaarten door naar links","Przekaż 3 karty w lewo","Passe 3 cartas para a esquerda","Passa 3 cartas para a esquerda","Передайте 3 карты налево","Ge 3 kort åt vänster","3 kartı sola ver","Chuyển 3 lá bài sang trái","向左传 3 张牌","向左傳 3 張牌"))
add("Pass 3 cards right", "Hearts prompt: choose 3 cards to pass to the player on your right", row(
 "Giv 3 kort til højre","3 Karten nach rechts weitergeben","3 Karten nach rechts weitergeben","Pasa 3 cartas a la derecha","Anna 3 korttia oikealle","Donnez 3 cartes à droite","3 पत्ते दाईं ओर दें","Passa 3 carte a destra","3枚のカードを右に渡す","카드 3장을 오른쪽으로 넘기세요","Gi 3 kort til høyre","Geef 3 kaarten door naar rechts","Przekaż 3 karty w prawo","Passe 3 cartas para a direita","Passa 3 cartas para a direita","Передайте 3 карты направо","Ge 3 kort åt höger","3 kartı sağa ver","Chuyển 3 lá bài sang phải","向右传 3 张牌","向右傳 3 張牌"))
add("Pass 3 cards across", "Hearts prompt: choose 3 cards to pass to the player across the table", row(
 "Giv 3 kort over bordet","3 Karten gegenüber weitergeben","3 Karten gegenüber weitergeben","Pasa 3 cartas al oponente de enfrente","Anna 3 korttia vastapäätä","Donnez 3 cartes en face","3 पत्ते सामने वाले को दें","Passa 3 carte di fronte","3枚のカードを向かいに渡す","카드 3장을 맞은편으로 넘기세요","Gi 3 kort over bordet","Geef 3 kaarten door aan de overkant","Przekaż 3 karty naprzeciw","Passe 3 cartas para o oponente à frente","Passa 3 cartas para o oponente da frente","Передайте 3 карты напротив","Ge 3 kort över bordet","3 kartı karşıya ver","Chuyển 3 lá bài sang đối diện","向对面传 3 张牌","向對面傳 3 張牌"))
add("Confirm pass", "Hearts Voice Control input label", row(
 "Bekræft videregivelse","Weitergabe bestätigen","Weitergabe bestätigen","Confirmar pase","Vahvista antaminen","Confirmer l'échange","देने की पुष्टि करें","Conferma passaggio","渡すカードを確定","넘기기 확인","Bekreft videregivelse","Doorgeven bevestigen","Potwierdź przekazanie","Confirmar passe","Confirmar passe","Подтвердить передачу","Bekräfta överlämning","Vermeyi onayla","Xác nhận chuyển bài","确认传牌","確認傳牌"))
add("Passes the selected cards.", "Hearts VoiceOver hint for the confirm pass button", row(
 "Giver de valgte kort videre.","Gibt die ausgewählten Karten weiter.","Gibt die ausgewählten Karten weiter.","Pasa las cartas seleccionadas.","Antaa valitut kortit.","Donne les cartes sélectionnées.","चुने हुए पत्ते दे देता है।","Passa le carte selezionate.","選んだカードを渡します。","선택한 카드를 넘깁니다.","Gir de valgte kortene videre.","Geeft de geselecteerde kaarten door.","Przekazuje wybrane karty.","Passa as cartas selecionadas.","Passa as cartas selecionadas.","Передаёт выбранные карты.","Ger de valda korten vidare.","Seçilen kartları verir.","Chuyển các lá bài đã chọn.","传出所选的牌。","傳出所選的牌。"))
add("%lld of 3 selected", "Hearts VoiceOver value for the pass button. First %lld is how many cards are raised for the pass, the number 3 is how many are needed", row(
 "%lld af 3 valgt","%lld von 3 ausgewählt","%lld von 3 ausgewählt","%lld de 3 seleccionadas","%lld/3 valittu","%lld sur 3 sélectionnées","3 में से %lld चुने गए","%lld di 3 selezionate","3枚中%lld枚を選択","3장 중 %lld장 선택됨","%lld av 3 valgt","%lld van 3 geselecteerd","Wybrano %lld z 3","%lld de 3 selecionadas","%lld de 3 selecionadas","Выбрано %lld из 3","%lld av 3 valda","3 karttan %lld tanesi seçildi","Đã chọn %lld trên 3","已选 %lld / 3 张","已選 %lld / 3 張"))
add("Selected to pass", "Hearts VoiceOver value for a card in hand that is raised to be passed to another player", row(
 "Valgt til videregivelse","Zum Weitergeben ausgewählt","Zum Weitergeben ausgewählt","Seleccionada para pasar","Valittu annettavaksi","Sélectionnée pour l'échange","देने के लिए चुना गया","Selezionata da passare","渡すカードとして選択済み","넘길 카드로 선택됨","Valgt til videregivelse","Geselecteerd om door te geven","Wybrana do przekazania","Selecionada para passar","Selecionada para passar","Выбрана для передачи","Vald att ge vidare","Vermek için seçildi","Đã chọn để chuyển","已选择传出","已選擇傳出"))
add("Received in the pass", "Hearts VoiceOver value for a card in hand that came from another player in the pass", row(
 "Modtaget ved videregivelsen","Beim Weitergeben erhalten","Beim Weitergeben erhalten","Recibida en el pase","Saatu vaihdossa","Reçue lors de l'échange","देने के दौरान मिला","Ricevuta nel passaggio","受け取ったカード","받은 카드","Mottatt i videregivelsen","Ontvangen bij het doorgeven","Otrzymana w przekazaniu","Recebida no passe","Recebida no passe","Получена при передаче","Mottagen vid överlämningen","Verilen kartlardan geldi","Nhận được khi chuyển bài","传牌时收到","傳牌時收到"))
add("Waiting to pass…", "Hearts status shown while the other players choose their 3 cards to pass", row(
 "Venter på videregivelse…","Warten aufs Weitergeben…","Warten aufs Weitergeben…","Esperando el pase…","Odotetaan korttien antamista…","En attente de l'échange…","पास का इंतज़ार…","In attesa del passaggio…","カードを渡すのを待っています…","카드 넘기기를 기다리는 중…","Venter på videregivelse…","Wachten op doorgeven…","Oczekiwanie na przekazanie…","Aguardando o passe…","A aguardar o passe…","Ожидание передачи…","Väntar på överlämning…","Kart verme bekleniyor…","Đang chờ chuyển bài…","等待传牌…","等待傳牌…"))

json.dump(E, open(__file__.replace("_build.py", "_entries.json"), "w", encoding="utf-8"), ensure_ascii=False, indent=2)
print(len(E), "keys")

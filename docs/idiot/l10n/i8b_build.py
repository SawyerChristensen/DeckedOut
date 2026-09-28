"""Builds i8b_entries.json (I8b: Idiot game-term keys) for merge_strings.py.

Vocabulary: "pile" (the shared discard/play pile) reuses each language's existing `Discard pile` word family, "draw pile" the
`Deck` word family; Ready/Done are Voice Control alternates of one button. `Waiting for %@…` uses a colon in languages that
would have to inflect the seat name (fi/pl/ru/tr). Game name "Idiot" stays untranslated, as in I8a.
"""
import json
L = ["da","de","de-CH","es","fi","fr","hi","it","ja","ko","nb","nl","pl","pt-BR","pt-PT","ru","sv","tr","vi","zh-Hans","zh-Hant"]
def row(*vals):
    assert len(vals) == 21, len(vals)
    return dict(zip(L, vals))

E = {}
def add(key, comment, vals):
    E[key] = {"comment": comment, "localizations": vals}

add("Ready", "Idiot button that ends a seat's swap turn", row(
 "Klar","Bereit","Bereit","Listo","Valmis","Prêt","तैयार","Pronto","準備完了","준비 완료","Klar","Klaar","Gotowe","Pronto","Pronto","Готов","Klar","Hazır","Sẵn sàng","准备好了","準備好了"))
add("Done", "Idiot Voice Control input label", row(
 "Færdig","Fertig","Fertig","Hecho","Tehty","Terminé","हो गया","Fatto","完了","완료","Ferdig","Gereed","Zrobione","Concluído","Concluído","Готово","Färdig","Bitti","Xong","完成","完成"))
add("Pick up", "Idiot Voice Control input label", row(
 "Tag op","Aufnehmen","Aufnehmen","Recoger","Nosta","Ramasser","उठाएँ","Raccogli","取る","가져오기","Ta opp","Oppakken","Weź","Pegar","Apanhar","Взять","Ta upp","Al","Nhặt","拿牌","拿牌"))
add("Pick up the pile", "Idiot button shown when the seat has no legal play and must take the whole pile into its hand", row(
 "Tag bunken op","Stapel aufnehmen","Stapel aufnehmen","Recoger la pila","Nosta pino","Ramasser la pile","ढेर उठाएँ","Raccogli la pila","場札を取る","더미 가져오기","Ta opp bunken","Stapel oppakken","Weź stos","Pegar a pilha","Apanhar a pilha","Взять стопку","Ta upp högen","Yığını al","Nhặt chồng bài","拿起牌堆","拿起牌堆"))
add("Play %lld cards", "Idiot button that plays the raised cards. %lld is how many cards are raised", row(
 "Spil %lld kort","%lld Karten spielen","%lld Karten spielen","Jugar %lld cartas","Pelaa kortit: %lld","Jouer %lld cartes","%lld कार्ड खेलें","Gioca %lld carte","%lld枚をプレイ","%lld장 내기","Spill %lld kort","Speel %lld kaarten","Zagraj karty: %lld","Jogar %lld cartas","Jogar %lld cartas","Сыграть карт: %lld","Spela %lld kort","%lld kart oyna","Chơi %lld lá","出 %lld 张牌","出 %lld 張牌"))
add("Plays the raised cards.", "Idiot VoiceOver hint for the Play button", row(
 "Spiller de hævede kort.","Spielt die angehobenen Karten.","Spielt die angehobenen Karten.","Juega las cartas elevadas.","Pelaa nostetut kortit.","Joue les cartes levées.","उठाए गए कार्ड खेलता है।","Gioca le carte sollevate.","持ち上げたカードをプレイします。","올린 카드를 냅니다.","Spiller de hevede kortene.","Speelt de opgeheven kaarten.","Zagrywa podniesione karty.","Joga as cartas levantadas.","Joga as cartas levantadas.","Разыгрывает поднятые карты.","Spelar de upphöjda korten.","Yükseltilen kartları oynar.","Chơi các lá bài đã nâng lên.","打出抬起的牌。","打出抬起的牌。"))
add("Ends your swap turn.", "Idiot VoiceOver hint for the Ready button", row(
 "Afslutter din bytterunde.","Beendet deinen Tauschzug.","Beendet deinen Tauschzug.","Termina tu turno de intercambio.","Päättää vaihtovuorosi.","Termine votre tour d'échange.","आपकी अदला-बदली की बारी खत्म करता है।","Termina il tuo turno di scambio.","交換のターンを終了します。","교환 차례를 끝냅니다.","Avslutter bytteturen din.","Beëindigt je ruilbeurt.","Kończy twoją turę wymiany.","Encerra sua vez de troca.","Termina a tua vez de troca.","Завершает ваш ход обмена.","Avslutar din bytestur.","Değiştirme sıranı bitirir.","Kết thúc lượt đổi bài của bạn.","结束你的换牌回合。","結束您的換牌回合。"))
add("Swap cards, then Ready", "Idiot prompt shown to the seat swapping hand cards with face-up cards before play begins", row(
 "Byt kort, og tryk så Klar","Karten tauschen, dann Bereit","Karten tauschen, dann Bereit","Intercambia cartas y pulsa Listo","Vaihda kortteja ja paina Valmis","Échangez des cartes, puis Prêt","कार्ड बदलें, फिर तैयार दबाएँ","Scambia le carte, poi Pronto","カードを交換して準備完了","카드를 교환한 뒤 준비 완료","Bytt kort, så Klar","Ruil kaarten, dan Klaar","Wymień karty, potem Gotowe","Troque cartas e toque em Pronto","Troca cartas e toca em Pronto","Обменяйте карты, затем «Готов»","Byt kort, tryck sedan Klar","Kartları değiştir, sonra Hazır","Đổi bài, rồi nhấn Sẵn sàng","先换牌，再点“准备好了”","先換牌，再點「準備好了」"))
add("Tap a face-down card", "Idiot prompt shown once the seat's hand and face-up cards are gone and it must play a face-down card blind", row(
 "Tryk på et skjult kort","Tippe auf eine verdeckte Karte","Tippe auf eine verdeckte Karte","Toca una carta boca abajo","Napauta piilotettua korttia","Touchez une carte face cachée","उल्टे कार्ड पर टैप करें","Tocca una carta coperta","伏せたカードをタップ","뒤집힌 카드를 탭하세요","Trykk på et skjult kort","Tik op een dichte kaart","Dotknij zakrytej karty","Toque em uma carta virada para baixo","Toca numa carta virada para baixo","Нажмите на закрытую карту","Tryck på ett dolt kort","Kapalı bir karta dokun","Chạm vào lá bài úp","点一张扣着的牌","點一張蓋著的牌"))
add("Waiting for %@…", "Idiot note in the utility row while another seat is swapping or playing. %@ is that seat's name, e.g. Left Opponent", row(
 "Venter på %@…","Warten auf %@…","Warten auf %@…","Esperando a %@…","Odotetaan: %@…","En attente de %@…","%@ का इंतज़ार है…","In attesa di %@…","%@を待っています…","%@ 대기 중…","Venter på %@…","Wachten op %@…","Oczekiwanie: %@…","Aguardando %@…","A aguardar %@…","Ожидание: %@…","Väntar på %@…","Bekleniyor: %@…","Đang chờ %@…","等待 %@…","等待 %@…"))
add("Face-down cards", "Idiot VoiceOver label for a seat's 3 blind cards, under its face-up cards", row(
 "Skjulte kort","Verdeckte Karten","Verdeckte Karten","Cartas boca abajo","Piilotetut kortit","Cartes face cachée","उल्टे कार्ड","Carte coperte","伏せ札","뒤집힌 카드","Skjulte kort","Dichte kaarten","Zakryte karty","Cartas viradas para baixo","Cartas viradas para baixo","Закрытые карты","Dolda kort","Kapalı kartlar","Bài úp","扣着的牌","蓋著的牌"))
add("Draw pile", "Idiot VoiceOver label for the face-down stock cards are drawn from during play", row(
 "Trækbunke","Nachziehstapel","Nachziehstapel","Mazo de robo","Nostopakka","Pioche","ड्रॉ की गड्डी","Mazzo da pescare","山札","뽑을 패","Trekkbunke","Trekstapel","Stos do dobierania","Monte de compra","Monte de compra","Колода","Dragbunke","Çekme destesi","Chồng bài rút","抽牌堆","抽牌堆"))
add("Any card", "Idiot pile requirement label: any card may be played, either the pile is empty or a 2 was just played", row(
 "Ethvert kort","Beliebige Karte","Beliebige Karte","Cualquier carta","Mikä tahansa kortti","N'importe quelle carte","कोई भी कार्ड","Qualsiasi carta","どのカードでも","아무 카드나","Hvilket som helst kort","Elke kaart","Dowolna karta","Qualquer carta","Qualquer carta","Любая карта","Vilket kort som helst","Herhangi bir kart","Lá bài bất kỳ","任意牌","任意牌"))
add("%lld or higher", "Idiot pile requirement label: the minimum card strength the next play must reach. %lld is that number (3-10 for plain cards, 11-14 for Jack-Ace)", row(
 "%lld eller højere","%lld oder höher","%lld oder höher","%lld o más","%lld tai enemmän","%lld ou plus","%lld या ऊपर","%lld o più","%lld以上","%lld 이상","%lld eller høyere","%lld of hoger","%lld lub wyżej","%lld ou mais","%lld ou mais","%lld или выше","%lld eller högre","%lld veya üstü","%lld trở lên","%lld 及以上","%lld 及以上"))
add("Place %lld", "Idiot finished-seat badge: the order this seat went out in, 1 = first out (Idiot's own seat is always last). %lld is the place number", row(
 "Plads %lld","Platz %lld","Platz %lld","Puesto %lld","Sija %lld","Place %lld","स्थान %lld","Posto %lld","%lld位","%lld위","Plass %lld","Plaats %lld","Miejsce %lld","Lugar %lld","Lugar %lld","Место %lld","Plats %lld","%lld. sıra","Hạng %lld","第 %lld 名","第 %lld 名"))
add("Pile %lld · Draw %lld", "Idiot transcript line under the hand. The first %lld is how many cards are in the discard pile, the second how many are left in the face-down draw pile", row(
 "Bunke %lld · Træk %lld","Stapel %lld · Nachziehen %lld","Stapel %lld · Nachziehen %lld","Pila %lld · Mazo %lld","Pino %lld · Pakka %lld","Pile %lld · Pioche %lld","ढेर %lld · गड्डी %lld","Pila %lld · Mazzo %lld","場札 %lld · 山札 %lld","더미 %lld · 뽑기 %lld","Bunke %lld · Trekk %lld","Stapel %lld · Trek %lld","Stos %lld · Talia %lld","Pilha %lld · Monte %lld","Pilha %lld · Monte %lld","Стопка %lld · Колода %lld","Hög %lld · Dra %lld","Yığın %lld · Çekme %lld","Chồng %lld · Rút %lld","牌堆 %lld · 抽牌 %lld","牌堆 %lld · 抽牌 %lld"))
add("You're the Idiot!", "Idiot win screen message when the local player finished last and is the Idiot", row(
 "Du er Idiot!","Du bist der Idiot!","Du bist der Idiot!","¡Eres el Idiot!","Olet Idiot!","Vous êtes l'Idiot !","आप Idiot हैं!","Sei l'Idiot!","あなたが Idiot です！","당신이 Idiot입니다!","Du er Idiot!","Jij bent de Idiot!","Jesteś Idiotą!","Você é o Idiot!","És o Idiot!","Вы Idiot!","Du är Idiot!","Idiot sensin!","Bạn là Idiot!","你是 Idiot！","您是 Idiot！"))
add("You made it out!", "Idiot win screen message when the local player isn't the Idiot; their finishing place shows beneath it", row(
 "Du slap fri!","Du bist entkommen!","Du bist entkommen!","¡Te salvaste!","Pääsit pakoon!","Vous vous en êtes sorti !","आप बच निकले!","Ti sei salvato!","あがりです！","탈출 성공!","Du slapp unna!","Je bent ontsnapt!","Udało ci się uciec!","Você escapou!","Escapaste!","Вы выбрались!","Du klarade dig!","Kurtuldun!","Bạn đã thoát!","你逃出来啦！","您逃出來了！"))

json.dump(E, open(__file__.replace("_build.py", "_entries.json"), "w", encoding="utf-8"), ensure_ascii=False, indent=2)
print(len(E), "keys")

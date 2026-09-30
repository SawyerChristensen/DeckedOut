"""Builds y8b_entries.json (Y8b: game-term keys) for merge_strings.py.

Spelling: "Asaf" (not "Assaf") — SPEC §8 leaves it open, but YanivText.swift:63's key is
literally "+30 Asaf", so that's already the code's committed choice; this batch just keeps it.

Call-word decision: "Yaniv!"/"Asaf" stay untranslated loanwords in every language, the same
treatment "Yaniv" itself already got at Y8a (kept in Latin script even inside Cyrillic/
Japanese/Hindi text). Unlike "Crib"/"Skunk!"/"Nobs" (Cribbage) or "bags" (Spades/Hearts),
which all have some describable in-language meaning to translate, "Asaf" is a Hebrew proper
call-word with nothing to translate *as* — Yaniv/Pagat sources in other languages keep both
call words as-is too. This is the most consistent choice but, per SPEC §8's own flag, is the
one most worth a native speaker's second opinion: some languages may prefer a localized
exclamation for a word that's actually shouted in play, unlike a bare game name.

Vocabulary reused from the existing catalog rather than re-coined:
- "hand"/"round"/"score" nouns and the ": %lld" colon-label punctuation pattern (French space
  before colon, etc.) come straight from Cribbage's "Total: %lld" and Scopa's
  "Round %lld · First to %lld" (which supplies each language's word for a Yaniv-style "round" —
  notably it "Mano", da/nb "Runde", es "Ronda", fr "Manche", pt-BR "Rodada"/pt-PT "Ronda",
  ja/zh using a counter-word construction) and the existing "Score"/"Your Hand" keys.
- "Take %@" reuses each language's "Pick up" verb (Idiot/Whot's pickup action), inflected as an
  imperative/object-first construction natural for a button+card-name label (e.g. de "Nimm %@",
  ja "%@を取る" object-first, tr "%@ Al" object-first).
- "Call Yaniv" and "Calls Yaniv, ending the round." mirror Gin's "Call knock" Voice Control
  label pattern verb-for-verb (da "Meld", de "X ansagen", es "Cantar X", ja "Xをコール", …) and
  Spades' "Confirms your bid." VoiceOver-hint sentence pattern (3rd-person verb + object +
  period, with the Hindi danda / CJK fullwidth "。" swapped in only where English has a period —
  "The game has ended"/"Not a valid combo"/"Pick cards to discard" have none in source, so those
  stay unpunctuated in every language, matching "No cards played"'s precedent exactly).
- "Pick cards to discard" is "Choose a card to discard"'s established per-language "discard"
  verb, pluralized for Yaniv's multi-card combos (most languages don't inflect the verb for
  this; a few adjust the noun/article).

New coinages with no prior catalog precedent: "Eliminated" (elimination has no earlier game to
crib from — used each language's own board/card-game "eliminated/out" term, e.g. ja 脱落,
ko 탈락, ru Выбыл), "Joker" (the joker-card noun — loanword in most languages, it "Jolly" (the
real Italian card-game term, not a literal translation), pt split BR "Coringa"/PT "Joker"
matching each region's actual common usage), and "Not a valid combo" (no prior "combo"
vocabulary anywhere in the catalog since Yaniv is the first game with rank/suit-run combos).
None of these have had native-speaker review, same standing caveat as every prior l10n batch.
"""
import json
L = ["da","de","de-CH","es","fi","fr","hi","it","ja","ko","nb","nl","pl","pt-BR","pt-PT","ru","sv","tr","vi","zh-Hans","zh-Hant"]
def row(*vals):
    assert len(vals) == 21, len(vals)
    return dict(zip(L, vals))

E = {}
def add(key, comment, vals):
    E[key] = {"comment": comment, "localizations": vals}

add("+30 Asaf", "Yaniv round results tag on the caller's row: their Yaniv call failed (someone tied or beat their hand total), so they take a 30-point penalty instead of scoring 0", row(
 "+30 Asaf","+30 Asaf","+30 Asaf","+30 Asaf","+30 Asaf","+30 Asaf","+30 Asaf","+30 Asaf","+30 Asaf","+30 Asaf","+30 Asaf","+30 Asaf","+30 Asaf","+30 Asaf","+30 Asaf","+30 Asaf","+30 Asaf","+30 Asaf","+30 Asaf","+30 Asaf","+30 Asaf"))

add("Yaniv!", "Yaniv button that calls Yaniv, ending the round early once the viewer's hand is low enough", row(
 "Yaniv!","Yaniv!","Yaniv!","¡Yaniv!","Yaniv!","Yaniv !","Yaniv!","Yaniv!","Yaniv！","Yaniv!","Yaniv!","Yaniv!","Yaniv!","Yaniv!","Yaniv!","Yaniv!","Yaniv!","Yaniv!","Yaniv!","Yaniv！","Yaniv！"))

add("Call Yaniv", "Yaniv Voice Control input label", row(
 "Meld Yaniv","Yaniv ansagen","Yaniv ansagen","Cantar Yaniv","Sano Yaniv","Annoncer Yaniv","Yaniv बोलें","Annuncia Yaniv","Yanivをコール","Yaniv 외치기","Meld Yaniv","Yaniv aankondigen","Ogłoś Yaniv","Anunciar Yaniv","Anunciar Yaniv","Заявить Yaniv","Anmäl Yaniv","Yaniv'i çağır","Hô Yaniv","叫Yaniv","叫Yaniv"))

add("Calls Yaniv, ending the round.", "Yaniv VoiceOver hint for the Yaniv! button", row(
 "Kalder Yaniv og afslutter runden.","Ruft Yaniv aus und beendet die Runde.","Ruft Yaniv aus und beendet die Runde.","Llama Yaniv y termina la ronda.","Kutsuu Yanivin ja päättää kierroksen.","Annonce Yaniv et termine la manche.","Yaniv बोलता है और राउंड समाप्त करता है।","Annuncia Yaniv e termina la mano.","Yanivをコールしてラウンドを終了します。","Yaniv를 외치고 라운드를 종료합니다.","Kaller Yaniv og avslutter runden.","Roept Yaniv en beëindigt de ronde.","Ogłasza Yaniv i kończy rundę.","Chama Yaniv e encerra a rodada.","Chama Yaniv e termina a ronda.","Объявляет Yaniv и завершает раунд.","Ropar Yaniv och avslutar rundan.","Yaniv'i çağırır ve turu bitirir.","Hô Yaniv và kết thúc ván.","喊出 Yaniv 并结束本轮。","喊出 Yaniv 並結束本輪。"))

add("Joker", "Voice Control/VoiceOver name for a Yaniv joker card", row(
 "Joker","Joker","Joker","Comodín","Jokeri","Joker","जोकर","Jolly","ジョーカー","조커","Joker","Joker","Dżoker","Coringa","Joker","Джокер","Joker","Joker","Joker","鬼牌","鬼牌"))

add("Eliminated", "Yaniv round results tag: this seat's cumulative score crossed the elimination threshold this round", row(
 "Elimineret","Eliminiert","Eliminiert","Eliminado","Eliminoitu","Éliminé","बाहर","Eliminato","脱落","탈락","Eliminert","Uitgeschakeld","Wyeliminowany","Eliminado","Eliminado","Выбыл","Eliminerad","Elendi","Bị loại","已淘汰","已淘汰"))

add("Hand: %lld", "Yaniv round results: the point value of a seat's hand when the round ended. %lld is the total", row(
 "Hånd: %lld","Hand: %lld","Hand: %lld","Mano: %lld","Käsi: %lld","Main : %lld","हाथ: %lld","Mano: %lld","手札: %lld","패: %lld","Hånd: %lld","Hand: %lld","Ręka: %lld","Mão: %lld","Mão: %lld","Рука: %lld","Hand: %lld","El: %lld","Bài: %lld","手牌: %lld","手牌: %lld"))

add("Round %lld", "Yaniv caption showing the current round number, 1-based. %lld is the round", row(
 "Runde %lld","Runde %lld","Runde %lld","Ronda %lld","Kierros %lld","Manche %lld","राउंड %lld","Mano %lld","ラウンド%lld","%lld라운드","Runde %lld","Ronde %lld","Runda %lld","Rodada %lld","Ronda %lld","Раунд %lld","Runda %lld","Tur %lld","Ván %lld","第%lld轮","第%lld輪"))

add("Score: %lld", "Yaniv VoiceOver value for a seat's plate: their current cumulative score", row(
 "Score: %lld","Punktestand: %lld","Punktestand: %lld","Puntuación: %lld","Pisteet: %lld","Score : %lld","स्कोर: %lld","Punteggio: %lld","スコア: %lld","점수: %lld","Poengsum: %lld","Score: %lld","Wynik: %lld","Pontuação: %lld","Pontuação: %lld","Счёт: %lld","Poäng: %lld","Skor: %lld","Điểm số: %lld","分数: %lld","分數: %lld"))

add("Take %@", "Yaniv pickup button, e.g. 'Take Queen of Hearts'. %@ is the card's name", row(
 "Tag %@","Nimm %@","Nimm %@","Recoge %@","Ota %@","Prendre %@","%@ उठाएँ","Prendi %@","%@を取る","%@ 가져오기","Ta %@","Neem %@","Weź %@","Pegar %@","Apanhar %@","Взять %@","Ta %@","%@ Al","Lấy %@","拿 %@","拿 %@"))

add("Not a valid combo", "Yaniv hint shown when the raised cards don't form a single card, a matching-rank set, or a same-suit run", row(
 "Ikke en gyldig kombination","Keine gültige Kombination","Keine gültige Kombination","No es una combinación válida","Ei kelvollinen yhdistelmä","Combinaison non valide","मान्य संयोजन नहीं","Combinazione non valida","無効な組み合わせです","유효하지 않은 조합입니다","Ikke en gyldig kombinasjon","Geen geldige combinatie","Nieprawidłowy układ","Combinação inválida","Combinação inválida","Недопустимая комбинация","Ingen giltig kombination","Geçersiz kombinasyon","Tổ hợp không hợp lệ","无效的组合","無效的組合"))

add("Pick cards to discard", "Yaniv prompt shown on the player's turn before any hand card is raised", row(
 "Vælg kort at kassere","Wähle Karten zum Abwerfen","Wähle Karten zum Abwerfen","Elige cartas para descartar","Valitse hylättävät kortit","Choisissez des cartes à défausser","फेंकने के लिए कार्ड चुनें","Scegli le carte da scartare","捨てるカードを選んでください","버릴 카드를 선택하세요","Velg kort å kaste","Kies kaarten om weg te gooien","Wybierz karty do odrzucenia","Escolha cartas para descartar","Escolhe cartas para descartar","Выберите карты для сброса","Välj kort att slänga","Atılacak kartları seç","Chọn các lá để bỏ","选择要弃的牌","選擇要棄的牌"))

add("The game has ended", "Yaniv win screen headline for the rare case where every remaining seat is eliminated in the same round and nobody wins", row(
 "Spillet er slut","Das Spiel ist beendet","Das Spiel ist beendet","La partida ha terminado","Peli on päättynyt","La partie est terminée","खेल समाप्त हो गया","La partita è terminata","ゲームが終了しました","게임이 종료되었습니다","Spillet er over","Het spel is afgelopen","Gra się zakończyła","O jogo terminou","O jogo terminou","Игра завершена","Spelet är slut","Oyun sona erdi","Trò chơi đã kết thúc","游戏已结束","遊戲已結束"))

json.dump(E, open(__file__.replace("_build.py", "_entries.json"), "w", encoding="utf-8"), ensure_ascii=False, indent=2)
print(len(E), "keys")

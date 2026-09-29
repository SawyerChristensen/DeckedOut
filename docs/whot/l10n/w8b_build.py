"""Builds w8b_entries.json (W8b: game-term keys — the draw button/hint, the suit-picker hint,
the transcript's per-opponent card count, and the empty-pile VoiceOver value) for merge_strings.py.

"Market" (the Whot-specific name for the stock/draw pile, per SPEC and the engine/manager/view code)
is translated literally per language rather than reusing another game's "deck"/"draw pile" word — Whot
is the only game here that calls its stock a market, so there's no prior catalog term to collide with.
The draw verb/noun and the word for "card(s)" are pulled straight from the already-merged Crazy 8s keys
("Draws a card.", "Draw from the deck", "Draw from the discard pile") so "Draw"/"Draw %lld"/"Draw a
card" read as the same action players already know from that game. "Name a shape"/"Names this shape as
the next card to match." reuse the imperative-hint phrasing already established by Cribbage's discard
hints ("Choose 2 cards for your crib") and Euchre's "Makes this suit trump." pattern. "Cards left: %lld"
follows the "Tricks: %lld"/"Total: %lld" noun-colon-count shape (French space-before-colon, halfwidth
colon in ja/zh, matching those keys). "Empty" reuses each language's bare adjective from the already-
merged "Empty discard pile." (agreeing in gender with the implied "pile" noun where the language marks
it). No native-speaker review, same standing caveat as every prior l10n batch.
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

add("Draw", "Whot Voice Control input label", row(
 "Træk","Ziehen","Ziehen","Robar","Nosta","Piocher","उठाएँ","Pesca","引く","뽑기","Trekk","Trek","Dobierz","Comprar","Comprar","Взять","Dra","Çek","Rút","抽","抽"))
add("Draw %lld", "Whot mode-bar draw button while a Pick Two/Three penalty is pending, %lld is the number of cards to draw", row(
 "Træk %lld","Ziehen %lld","Ziehen %lld","Robar %lld","Nosta %lld","Piocher %lld","उठाएँ %lld","Pesca %lld","引く %lld","뽑기 %lld","Trekk %lld","Trek %lld","Dobierz %lld","Comprar %lld","Comprar %lld","Взять %lld","Dra %lld","Çek %lld","Rút %lld","抽 %lld","抽 %lld"))
add("Draw a card", "Whot mode-bar button that draws one card, shown when the viewer has no legal play and no pick penalty is pending", row(
 "Træk et kort","Karte ziehen","Karte ziehen","Robar una carta","Nosta kortti","Piocher une carte","एक कार्ड उठाएँ","Pesca una carta","カードを引く","카드 뽑기","Trekk et kort","Kaart trekken","Dobierz kartę","Comprar uma carta","Comprar uma carta","Взять карту","Dra ett kort","Bir kart çek","Rút một lá bài","抽一张牌","抽一張牌"))
add("Draws from the market.", "Whot VoiceOver hint for the draw button", row(
 "Trækker et kort fra markedet.","Zieht eine Karte vom Markt.","Zieht eine Karte vom Markt.","Roba una carta del mercado.","Nostaa kortin markkinoilta.","Pioche une carte du marché.","बाज़ार से एक कार्ड उठाता है।","Pesca una carta dal mercato.","市場からカードを1枚引きます。","시장에서 카드 한 장을 뽑습니다.","Trekker et kort fra markedet.","Trekt een kaart van de markt.","Dobiera kartę z rynku.","Compra uma carta do mercado.","Compra uma carta do mercado.","Берёт карту с рынка.","Drar ett kort från marknaden.","Pazardan bir kart çeker.","Rút một lá bài từ chợ.","从市场抽一张牌。","從市場抽一張牌。"))
add("Name a shape", "Whot mode-bar hint shown while a raised Whot card is waiting for its called suit", row(
 "Navngiv en form","Nenne eine Form","Nenne eine Form","Nombra una forma","Nimeä muoto","Nommez une forme","एक आकार बताएँ","Nomina una forma","形を指定してください","모양을 선언하세요","Navngi en form","Noem een vorm","Nazwij kształt","Nomeie uma forma","Nomeia uma forma","Назовите фигуру","Namnge en form","Bir şekil belirt","Gọi tên một hình","指定一个形状","指定一個形狀"))
add("Names this shape as the next card to match.", "Whot VoiceOver hint for a suit-picker button, shown while a raised Whot card is waiting for its called suit", row(
 "Angiver denne form som den, næste kort skal matche.","Legt diese Form als die fest, mit der die nächste Karte übereinstimmen muss.","Legt diese Form als die fest, mit der die nächste Karte übereinstimmen muss.","Establece esta forma como la que debe coincidir la siguiente carta.","Määrittää tämän muodon, jota seuraavan kortin on vastattava.","Définit cette forme comme celle que la prochaine carte doit correspondre.","इस आकार को अगले कार्ड के मेल के लिए तय करता है।","Imposta questa forma come quella a cui la prossima carta dovrà corrispondere.","この形を次に出すカードが合わせるべき形にします。","이 모양을 다음 카드가 맞춰야 할 모양으로 지정합니다.","Angir denne formen som den neste kortet må matche.","Stelt deze vorm in als de vorm waarmee de volgende kaart moet overeenkomen.","Ustawia ten kształt jako ten, z którym musi być zgodna następna karta.","Define esta forma como a que a próxima carta deve corresponder.","Define esta forma como a que a próxima carta tem de corresponder.","Назначает эту фигуру той, с которой должна совпадать следующая карта.","Anger den här formen som den nästa kortet måste matcha.","Bu şekli, bir sonraki kartın eşleşmesi gereken şekil olarak belirler.","Đặt hình này thành hình mà lá bài tiếp theo phải khớp.","将此形状指定为下一张牌必须匹配的形状。","將此形狀指定為下一張牌必須符合的形狀。"))
add("Cards left: %lld", "Whot transcript: how many cards an opponent has left. %lld is the count", row(
 "Kort tilbage: %lld","Verbleibende Karten: %lld","Verbleibende Karten: %lld","Cartas restantes: %lld","Kortteja jäljellä: %lld","Cartes restantes : %lld","बचे कार्ड: %lld","Carte rimanenti: %lld","残りカード: %lld","남은 카드: %lld","Kort igjen: %lld","Kaarten over: %lld","Pozostałe karty: %lld","Cartas restantes: %lld","Cartas restantes: %lld","Осталось карт: %lld","Kort kvar: %lld","Kalan kart: %lld","Lá bài còn lại: %lld","剩余牌数: %lld","剩餘牌數: %lld"))
add("Empty", "Whot VoiceOver value for the discard pile before any card has been played", row(
 "Tom","Leer","Leer","Vacía","Tyhjä","Vide","खाली","Vuota","空","비어 있음","Tom","Leeg","Pusty","Vazia","Vazia","Пусто","Tom","Boş","Trống","空","空"))

json.dump(E, open(__file__.replace("_build.py", "_entries.json"), "w", encoding="utf-8"), ensure_ascii=False, indent=2)
print(len(E), "keys")

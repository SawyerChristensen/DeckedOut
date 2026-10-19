"""Builds ar13_entries.json (AR12c + AR13: the last 71 translatable keys missing `ar`) for
add_language.py.

Found with `add_language.py --list-missing` after AR12b: 74 keys, minus the three emoji keys
(shouldTranslate=false), leaves 71. They are the shared RulesView chrome and page titles, the
Golf/Gin Rummy/Crazy 8s rules bodies, the leftover Cribbage rules sentences, the card-back
theme names and the country-flag names. This closes the Arabic catalog: `--list-missing`
should report only the three emoji keys afterwards.
"""
import json

E = {}

# Rules window chrome. Reuses the established words: Rules = القواعد, Dismiss = إغلاق (so
# "Close" shares it), Exit = خروج. The three Voice Control phrasings for the same button
# are kept distinct, as in every other language, so each is a different thing to say.
E.update({
    "%@ Rules": "قواعد %@",
    "Close": "إغلاق",
    "Close rules": "إغلاق القواعد",
    "Dismiss rules": "إخفاء القواعد",
    "Exit rules": "الخروج من القواعد",
    "Closes the rules window": "يغلق نافذة القواعد",
    "No rules available for this game.": "لا توجد قواعد متاحة لهذه اللعبة.",
    "Unknown Game": "لعبة غير معروفة",
    "Start Game!": "ابدأ اللعبة!",
})

# Rules page titles shared by several games. "Your Turn" matches the existing "دورك!";
# "The Deal" follows "ترتيب التوزيع" (Dealt order); "Melds" is "التشكيلات" (formations),
# the word the Gin pages below keep using for a set or a run.
E.update({
    "The Deal": "التوزيع",
    "The Layout": "التخطيط",
    "Your Turn": "دورك",
    "Scoring": "احتساب النقاط",
    "How to Win": "كيف تفوز",
    "Melds": "التشكيلات",
})

# Gin Rummy, Golf and Crazy 8s rules bodies. Vocabulary reused from the earlier batches:
# كومة السحب / كومة الرمي (draw / discard pile), الطرق (knock), التفوق على الطارق
# (undercut, AR12a), الولد / الملكة / الملك / الآس (Jack / Queen / King / Ace, AR3b),
# الاثنان (dual "two of them") for the rank two. Instructions are masculine singular
# imperative, the same register as "اختر نوعًا" and the other hints.
E.update({
    "Each player is dealt a hand of cards. The remaining cards form the draw pile, and the top card starts the discard pile.":
        "يُوزَّع على كل لاعب يد من البطاقات. تشكّل البطاقات المتبقية كومة السحب، وتبدأ البطاقة العليا كومة الرمي.",
    "Draw one card from either the deck or the discard pile, then discard one card from your hand.":
        "اسحب بطاقة واحدة من كومة السحب أو كومة الرمي، ثم اطرح بطاقة واحدة من يدك.",
    "Arrange your cards into sets (same rank) or runs (consecutive cards of the same suit) of 3 or more.":
        "رتّب بطاقاتك في مجموعات (الرتبة نفسها) أو تتابعات (بطاقات متسلسلة من النوع نفسه) من 3 بطاقات أو أكثر.",
    "Once all your cards form valid melds, you win! The fewer turns it takes, the better.":
        "عندما تشكّل جميع بطاقاتك تشكيلات صحيحة، تفوز! وكلما قلّت الأدوار التي تحتاجها، كان ذلك أفضل.",
    "Once all your cards form valid melds, you win! You can also knock with 10 or less deadwood to end the round early. If you do, your opponent may undercut you.":
        "عندما تشكّل جميع بطاقاتك تشكيلات صحيحة، تفوز! ويمكنك أيضًا الطرق إذا كانت نقاطك الميتة 10 أو أقل لإنهاء الجولة مبكرًا. وإن فعلت، فقد يتفوّق عليك خصمك.",
    "Each player gets 6 cards arranged in a grid. Most start face down, with 2 cards randomly revealed.":
        "يحصل كل لاعب على 6 بطاقات مرتبة في شبكة. معظمها تبدأ مقلوبة، مع كشف بطاقتين عشوائيًا.",
    "Draw a card from the deck or the discard pile, then swap it with any card in your grid. The swapped card is discarded.":
        "اسحب بطاقة من كومة السحب أو كومة الرمي، ثم بدّلها بأي بطاقة في شبكتك. تُطرح البطاقة المُبدَّلة.",
    "Aces are 1 point, number cards are face value, Jacks and Queens are 10, and Kings are 0. Matching pairs in the same column cancel out!":
        "الآسات بنقطة واحدة، والبطاقات الرقمية بقيمتها، والأولاد والملكات بـ 10 نقاط، والملوك بصفر. الأزواج المتطابقة في العمود نفسه تُلغي بعضها!",
    "The player with the lowest total score wins. If there is a tie, the player who went out first loses.":
        "يفوز اللاعب صاحب أقل مجموع نقاط. وفي حالة التعادل، يخسر اللاعب الذي أنهى أولًا.",
    "Discard a card that matches the discard's rank or suit. If you can't, draw from the deck. If you draw three cards and still can't discard, your turn is skipped.":
        "اطرح بطاقة تطابق رتبة أو نوع البطاقة العليا في كومة الرمي. إذا لم تستطع، فاسحب من كومة السحب. وإذا سحبت ثلاث بطاقات ولا تزال لا تستطيع الطرح، يُتخطّى دورك.",
    "Be the first player to get rid of all of your cards!":
        "كن أول لاعب يتخلص من جميع بطاقاته!",
    "Eights are wild! Twos make the next opponent draw two, Queens skip, Aces reverse the direction of play.":
        "الثمانيات جوكر! الاثنان يجعلان الخصم التالي يسحب بطاقتين، والملكات تتخطى دور اللاعب التالي، والآسات تعكس اتجاه اللعب.",
    "Jacks are wild! Sevens make the next opponent draw two, Eights skip, Nines reverse the direction of play.":
        "الأولاد جوكر! السبعات تجعل الخصم التالي يسحب بطاقتين، والثمانيات تتخطى دور اللاعب التالي، والتسعات تعكس اتجاه اللعب.",
    "Jacks are wild! Twos make the next opponent draw two, Sevens let you play again, Eights skip, Aces reverse the direction of play.":
        "الأولاد جوكر! الاثنان يجعلان الخصم التالي يسحب بطاقتين، والسبعات تتيح لك اللعب مرة أخرى، والثمانيات تتخطى دور اللاعب التالي، والآسات تعكس اتجاه اللعب.",
    "Aces are wild! Twos make the next opponent draw two, and black Jacks make them draw five — unless a red Jack cancels it. Eights skip, Kings reverse the direction of play.":
        "الآسات جوكر! الاثنان يجعلان الخصم التالي يسحب بطاقتين، والولدان الأسودان يجعلانه يسحب خمس بطاقات — ما لم يلغِ ذلك ولد أحمر. الثمانيات تتخطى دور اللاعب التالي، والملوك تعكس اتجاه اللعب.",
})

# Cribbage sentences left over from AR4 (they live in RulesView, which the per-game
# extractors never see). Reuse AR4a/b: الكريب (crib), البادئة (starter), الموزّع (dealer),
# التتابعات (runs), الفلاش (flush), العدّ (the pegging count), مرور (Go).
E.update({
    "Each player is dealt 6 cards (5 with 3 or 4 players) and discards to the crib, a bonus hand for the dealer. A starter card is then cut. If it's a Jack, the dealer scores 2.":
        "يُوزَّع على كل لاعب 6 بطاقات (5 عند اللعب بثلاثة أو أربعة لاعبين) ويطرح منها في الكريب، وهو يد إضافية للموزّع. ثم تُقطع بطاقة بادئة. إذا كانت ولدًا، يسجّل الموزّع نقطتين.",
    "Take turns playing cards without letting the count go over 31. Score 2 for making 15 or 31, plus points for pairs and runs. If you can't play, it's a Go and the last player to play scores 1.":
        "تناوبوا على لعب البطاقات دون أن يتجاوز العدّ 31. تحصل على نقطتين عند بلوغ 15 أو 31، إضافة إلى نقاط الأزواج والتتابعات. إذا لم تستطع اللعب فهذا «مرور»، ويسجّل آخر لاعب لعب نقطة واحدة.",
    "Each hand scores with the starter: 2 for every 15 and every pair, plus points for runs, flushes, and a Jack matching the starter's suit. The dealer scores the crib last.":
        "تُحتسب كل يد مع البادئة: نقطتان لكل 15 ولكل زوج، إضافة إلى نقاط التتابعات والفلاش والولد المطابق لنوع البادئة. يحتسب الموزّع الكريب في النهاية.",
    "Be the first to reach 121 points! With 4 players, partners sitting across from each other score together.":
        "كن أول من يصل إلى 121 نقطة! عند اللعب بأربعة لاعبين، يحتسب الشريكان الجالسان متقابلين نقاطهما معًا.",
})

# Card-back theme names. The other languages put the theme's emoji after the name for
# these five (and "Beginner's Luck" already has its clover in `ar`), so the same is done
# here. Classic colours: the adjective follows the colour in Arabic ("أزرق كلاسيكي").
E.update({
    "Classic Blue": "أزرق كلاسيكي",
    "Classic Purple": "أرجواني كلاسيكي",
    "Classic Red": "أحمر كلاسيكي",
    "Enchanted": "مسحور 🦊",
    "Koi": "سمك الكوي 🎏",
    "Ocean": "المحيط 🌊",
    "Spiderweb": "شبكة العنكبوت 🕸️",
    "Sunset": "الغروب 🌅",
})

# Country-flag themes: "العلم" (the flag) + the nisba adjective, the standard form.
E.update({
    "American Flag": "العلم الأمريكي",
    "Australian Flag": "العلم الأسترالي",
    "Austrian Flag": "العلم النمساوي",
    "Brazilian Flag": "العلم البرازيلي",
    "British Flag": "العلم البريطاني",
    "Canadian Flag": "العلم الكندي",
    "Danish Flag": "العلم الدنماركي",
    "Dutch Flag": "العلم الهولندي",
    "Finnish Flag": "العلم الفنلندي",
    "French Flag": "العلم الفرنسي",
    "German Flag": "العلم الألماني",
    "Indian Flag": "العلم الهندي",
    "Indonesian Flag": "العلم الإندونيسي",
    "Irish Flag": "العلم الأيرلندي",
    "Italian Flag": "العلم الإيطالي",
    "Japanese Flag": "العلم الياباني",
    "Korean Flag": "العلم الكوري",
    "Mexican Flag": "العلم المكسيكي",
    "Norwegian Flag": "العلم النرويجي",
    "Polish Flag": "العلم البولندي",
    "Portuguese Flag": "العلم البرتغالي",
    "Russian Flag": "العلم الروسي",
    "Spanish Flag": "العلم الإسباني",
    "Swedish Flag": "العلم السويدي",
    "Swiss Flag": "العلم السويسري",
    "Taiwanese Flag": "العلم التايواني",
    "Turkish Flag": "العلم التركي",
    "Ukrainian Flag": "العلم الأوكراني",
    "Vietnamese Flag": "العلم الفيتنامي",
})

json.dump(E, open(__file__.replace("_build.py", "_entries.json"), "w", encoding="utf-8"), ensure_ascii=False, indent=2)
print(len(E), "keys")

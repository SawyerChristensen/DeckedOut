# DeckedOut asset audit (Assets.xcassets, Fonts, Audio)

Scope: `/Users/sawyerchristensen/Documents/DeckedOut/DeckedOut MessagesExtension/Assets.xcassets`, `Fonts/`, `Audio/`, branch `auto-dev`, 2026-12-24. Nothing in the repo was modified.

Paths below are relative to `DeckedOut MessagesExtension/` unless they start with `/`. "MVC" is `MessagesViewController.swift`.

## 0. How the numbers were produced

- **Source bytes**: every file in the catalog, read by `/private/tmp/claude-501/s/612126696182/scratchpad/work/assets/inventory.py` (PNG chunk parser plus Pillow for alpha, bounding box and colour counts).
- **Compiled bytes**: `assetutil --info` on the newest local build, `/Users/sawyerchristensen/Documents/DeckedOut/build/agent-dd/Build/Products/Debug-iphonesimulator/DeckedOut MessagesExtension.appex/Assets.car` (22 Dec, 48,083,496 B). It contains every imageset that is in the catalog today.
- **What-if numbers**: I copied the catalog into the scratchpad and ran `actool` on the copies (not `xcodebuild`, nothing written to the repo). An untouched copy compiles to 48,107,464 B, which matches the 22 Dec build, so the method is sound. Variants compiled: every imageset flagged `"compression-type": "lossy"`, and every PNG quantised to a 256-colour palette.
- **Limits of the what-ifs**:
  - The palette pass used Pillow's octree quantiser with Floyd-Steinberg dither. A real pass with pngquant/libimagequant should look better at about the same size, so my PSNR figures are pessimistic.
  - I could not decode the HEVC renditions actool writes for `lossy`, so their quality is unjudged. I looked at only two side-by-side crops (King of Cups Tarot at 2x zoom, Ocean back at 1:1); both palette versions were indistinguishable from the originals to my eye.
  - Draw sizes are read from code, not measured on a device.

## 1. Headline

- The catalog is 62.30 MB on disk and compiles to **48.0 MB** of `Assets.car`.
- Every image is a single universal 1x slot, so app thinning removes nothing: every device gets the full 48 MB.
- The car does not compress (gzip leaves 47.6 MB of 48.1), so it lands almost byte for byte in the App Store download.
- The last release archive in the repo (`build/archive-dd`, 21 Oct) had a 30.66 MB car in a 43.8 MB extension. The next release as it stands is about **62 MB** installed, +17.4 MB, mostly the 52 Tarot fronts (13.87 MB).
- Two paid full-deck themes are **61% of the car**: Tarot 15.55 MB, Enchanted 14.05 MB.
- Pixel dimensions are mostly right for the largest draw. The waste is in encoding (lossless RGBA for everything) and in dead or held-back art, not in resolution.
- Measured ceilings: all `lossy` gives a 24.96 MB car; all palette-256 gives 17.38 MB. A conservative mix (section 9, items 1 to 6) gets to roughly **26 MB** without touching the Enchanted art, and about 17.5 MB if Enchanted is also flagged lossy.

## 2. Size by group

| Group | Sets | PNGs | Source bytes | Compiled bytes | Share of car |
|---|---:|---:|---:|---:|---:|
| `cardFrontsTarot` | 52 | 52 | 19,061,489 | 13,873,178 | 28.9% |
| `cardBacks` (20 main backs incl. 7 `…Base`) | 20 | 20 | 11,870,490 | 9,886,985 | 20.6% |
| `cardFrontsEnchanted` | 52 | 52 | 6,762,180 | 5,425,074 | 11.3% |
| `CardFaces` (drawn-face parts) | 51 | 51 | 6,289,191 | 5,106,205 | 10.6% |
| `Transcript` | 13 | 15 | 3,977,473 | 4,025,347 | 8.4% |
| `jokerCards` | 16 | 16 | 3,529,398 | 2,685,238 | 5.6% |
| `gameCardArtElements` | 28 | 49 | 2,824,409 | 1,853,317 | 3.9% |
| `cardFrontsDefault` | 52 | 52 | 2,433,934 | 1,731,637 | 3.6% |
| `feltTile` | 1 | 1 | 2,175,711 | 1,496,674 | 3.1% |
| `cardBacks/Countries` (31 flags + 2 `…Base`) | 33 | 33 | 982,411 | 871,380 | 1.8% |
| `cardBacks/Foil` | 8 | 8 | 629,621 | 498,175 | 1.0% |
| `cardBacks/Foil/Countries` | 20 | 20 | 513,743 | 362,995 | 0.8% |
| `iMessage App Icon.stickersiconset` | 1 | 13 | 874,276 | not in car | n/a |
| `customSymbols` (8 SVG) | 8 | 0 | 208,188 | 60,379 | 0.1% |
| `spades` (2 themed aces) | 2 | 2 | 81,001 | 66,063 | 0.1% |
| `!Card` (Holtzschue "!" overlay) | 1 | 1 | 13,238 | 6,269 | 0.0% |
| `customColors` | 4 | 0 | 1,286 | 1,040 | 0.0% |
| **Total** | 362 | 385 | 62,302,888 | 47,967,921 | |

Finer cuts:

- **By theme, compiled**:
  - Tarot: fronts 13.87 MB, back 0.89, jokers 0.20, faces 0.59. Total 15.55 MB.
  - Enchanted: fronts 5.43 MB, faces 4.52 (26 rank drawings alone are 1.26), jokers 1.34, back plus Base 2.75. Total 14.05 MB.
  - Themes with only jokers or an ace: America 0.31 MB, Prism 0.20, Web 0.18, Koi 0.17, Beginner's Luck 0.14.
- **Largest single renditions**: `feltTile` 1.50 MB, `cardBackEnchantedBase` 1.38, `cardBackEnchanted` 1.37, `cardBackTheTest` 1.29, `cardBackTarot` 0.89, `cardBackHilma` 0.86, `cardBackKoi` 0.76, `cardBackBeginnersLuck` 0.76, `jokerRedEnchanted` 0.71, `jokerBlackEnchanted` 0.64.
- **Menu art by game, source**: Crazy 8s 969 KB (14 PNGs: spider art 175 KB, knight art 604 KB, 12 title texts), Gin Rummy 773 KB, Golf 554 KB, Cribbage 379 KB, each of the other seven 16 to 29 KB, `blankCard` 9.5 KB.
- **Title text by locale, source**: base 15 files 195 KB, ru 4 / 73 KB, ko 4 / 36 KB, vi 3 / 36 KB, zh-Hant 2 / 33 KB, zh-Hans 2 / 33 KB, fr 2 / 33 KB, zh 2 / 29 KB, it 1 / 19 KB, nl 1 / 14 KB. All 36 title-text renditions compile to 266 KB together.
- **Transcript by locale, source**: base 13 files 3.03 MB, zh 1 (Gin) 522 KB, zh-Hans 1 (Crazy 8s) 427 KB.

## 3. Pixel size against the largest draw

The host only ever scales screens down (`min(1, …)`, MVC:827), so the layout point sizes below are upper bounds. iPhones are 3x, iPads 2x.

Where cards are drawn:

- **Hands, decks, discards, transcripts**: 150 pt tall at most (`HandMetrics.fullHeight`, `Views/ViewComponents/HandMetrics.swift:29`; `CardView.cardHeight`, `Views/ViewComponents/CardView.swift:18`). Golf uses 130, transcript hands 110 to 120. A dragged card scales 1.1x (`Games/Gin/UI/GinPlayerHandView.swift:91`). Peak is 165 pt, 495 px at 3x.
- **Menu submenu**: deck and joker at 200 pt expanded, 150 compact (`Views/MainMenuView.swift:2113-2116`, `2148-2152`). Hand-size picker cards 150 pt x 1.1 (`:2265-2278`).
- **Menu wheel**: card height 200 pt at rest, 250 while a game is being selected (`Views/ViewComponents/MenuCardWheel.swift:66-67`), times `cardWheelScale` 1.4 expanded or 1.1 compact (`Views/MainMenuView.swift:1399`, `1405`). At rest in the expanded menu that is 280 pt, 840 px at 3x. The selection rise is 350 pt, 1050 px, and is transient (the wheel is hidden afterwards, `:1468`).
- **Theme picker and deck preview** use the same wheel at 280 pt: theme backs and foil, a joker "peek", and for full decks the painted fronts (`Views/ViewComponents/MenuFlipCard.swift:143-160`).

| Asset family | Pixels | Largest draw | Needed at 3x | Verdict |
|---|---|---|---|---|
| Card backs and foils | 700x1000 | 280 pt wheel rest, 350 pt transient | 840 / 1050 px | Right-sized (1.19x over rest, 0.95x transient). 2.2x oversampled in hands, but it is the same file. |
| Game logo layers (`blankCard`, art, title text) | 682x1023 | centre wheel card, 280 / 350 pt | 840 / 1050 px | Right-sized. Wrong aspect ratio, see 7.3. |
| Default fronts | 315x450 (card 313x448) | 165 pt in hand | 495 px | Exactly 3x at 150 pt, 10% soft while dragged. Never drawn in the wheel (only full decks are previewed). |
| Enchanted and Tarot fronts | 350x500 | 280 pt deck preview | 840 px | **Undersized 1.68x** in the deck preview, the screen that sells the $2.99 decks. Fine in hands (1.11x over). |
| Jokers, 12 of 16 | 350x500 | 280 pt peek, 200 pt submenu deck | 840 / 600 px | Undersized 1.68x in the peek, 1.2x in the expanded submenu. |
| Jokers, 4 of 16 (`jokerBlack`, `jokerRed`, both Enchanted) | 700x1000 | same | 840 px | Right-sized. This is the inconsistency behind "Shrink Joker card assets", see 8.2. |
| `aceSpadesAmerica`, `aceSpadesWeb` | 700x1000 | 165 pt in hand only | 495 px | 2x oversized, but 38 and 43 KB, not worth touching. |
| Enchanted/Tarot big suits (`…Large…`, `…Medium…`) | about 600 px tall | 0.64 x card height (`CardFace.swift:299`): 96 pt in hand, 179 pt in preview | 288 / 537 px | Right-sized for the preview. |
| Enchanted rank drawings | about 150x240 | `rankHeight` 0.4 x corner (`CardFace.swift:94`, `116`): 29 pt hand, 55 pt preview | 88 / 165 px | 1.45x over the peak. 56 KB each as lossless RGBA is the real cost. |
| Index suits | about 160x160 | `smallSuitSize` 0.25 x corner (`:126`): 18 / 34 pt | 55 / 103 px | 1.5x over the peak. Fine. |
| `feltTile` | 1024x1024 | tiled at 0.4 pt per pixel (`FeltBackgroundView.swift:50`), so 2.5 px per pt | n/a | Slightly under 3x, over 2x. Resolution is fine. |
| Transcript templates | 1080x720 | fallback bubble image only | about 900 px wide | 1.2x over for an image most players never see, see 8.3. |

So nothing large is grossly oversized in pixels. The two quality gaps run the other way: full-deck fronts and 12 jokers are upscaled 1.68x in the menu wheel on a 3x phone.

## 4. Formats

- **385 PNGs, no JPEG, HEIC or PDF.** 8 SVGs, all symbol sets.
- **Colour type**: 356 RGBA, 8 RGB (feltTile and the 7 placeholder transcripts), 8 palette (the 8 real transcript images). All 8-bit, none interlaced, none 16-bit.
- **Alpha**: every RGBA file genuinely uses it (rounded corners or transparent overlays). No RGBA file is fully opaque. The 15 transcripts and the felt are opaque and correctly have no alpha.
- **Colour profiles**: none embedded and no `sRGB` chunk in any file. actool treats them as sRGB (`"Colorspace": "srgb"` on every rendition). Consistent and harmless.
- **Metadata**: 96,864 B in total across the catalog (60 files carry Adobe XMP, including all 52 Tarot fronts at 1,275 B each). actool strips it, so it costs nothing shipped.
- **Compiled storage**: 380 renditions `deepmap2` lossless (271 ARGB, 109 8-bit gray, which is the gray-plus-alpha title texts and foils), 16 opaque. No imageset sets `compression-type`; the only property in use is `localizable` on 17 sets.
- **Compiled against source**: lossless `deepmap2` comes out at 0.66 to 0.89 of the source PNG for RGBA art and 1.01 for the palette transcripts. Flat line art gets bigger: `cardBackRed` is 56 KB as PNG and 89 KB compiled.
- **Stray files**: 13 `.DS_Store` on disk in the catalog (2 inside sets). None are tracked by git (`.gitignore:88`).

## 5. Duplicates

- **Byte-identical**:
  - `gameCardArtElements/pestenTitleText.imageset/crazy8sTitleTextDutch.png` equals the `nl` variant in `crazy8sTitleText.imageset` (14,210 B).
  - `icon-ipad-29x29@2x.png` equals `icon-iphone-29x29@2x.png` (3,972 B).
  - Total waste 18 KB. Nothing else matches by file or pixel hash.
- **Near-duplicates, the `…Base` backs** (letter-card backs with the centre medallion removed, `LetterCardView.swift:119-123`, `CurrentTheme.swift:106-109`). 9 sets, 3,008,393 B source, 2,619,665 B compiled. Each differs from its full back in 1.2 to 5.5% of pixels, inside one centre rectangle:

| Back | Full | Base | Differing box | Box as its own PNG |
|---|---:|---:|---|---:|
| Enchanted | 1,618,939 | 1,637,891 | 184x185 | 90,995 |
| Sunset | 432,749 | 431,074 | 352x494 | 122,648 |
| Ocean | 422,492 | 420,322 | 352x494 | 120,406 |
| Web | 333,370 | 300,442 | 416x324 | 59,377 |
| Red / Blue / Purple | about 57,000 | about 54,000 | 352x494 | about 12,700 each |
| Brazil | 56,822 | 43,347 | 128x339 | 4,427 |
| Mexico | 124,865 | 13,920 | 286x258 | 695 |

  Shipping the nine boxes as overlay patches instead of nine whole second backs would be 436,544 B of source instead of 3,008,393 B, a lossless saving of about 2.2 MB compiled. It needs a small change in `LetterCardImage`.

## 6. References from code

I traced every name builder before calling anything unused:

- `Card.imageName` is rank plus suit (`Utility/CardDef.swift:7-9`).
- `themedFrontName` appends a theme's `fronts` suffix and falls back when the asset is missing (`Themes/CurrentTheme.swift:122-126`). Suffixes in live themes: `America`, `BeginnersLuck`, `Enchanted`, `Koi`, `Prism`, `Tarot`, `Web`. Jokers go through the same path (`Views/MainMenuView.swift:30`, `38-40`).
- Backs are `DeckTheme.logoCard`, plus `"Base"` (`CurrentTheme.swift:107`, `LetterCardView.swift:121`) and plus `"Foil"` (`CardFoil.swift:28`).
- Drawn faces: `enchRank{rank}{Red|Blue}`, `{ench|tarot}Index{Suit}`, `{ench|tarot}{Large|Medium}{Suit}` (`CardFace.swift:174`, `192-194`, `205`, `242-246`).
- `"\(character)Card"` resolves only to `!Card` (`LetterCardView.swift:164`).
- Menu layers come from `titleTextName` and `artName` (`MainMenuView.swift:2629-2668`) and `blankCard` (`:2690`).
- Transcript images are literals in MVC:936-985, 1050, 1127-1161, 1214-1247.
- Colours are used through generated symbols (`Color.salmonRed`, `.lossRed`, `.winYellow`, `.bookBrown`), all four referenced.

### 6.1 Never referenced

| Imageset | Source | Compiled | Evidence |
|---|---:|---:|---|
| `CardFaces/enchLargeSpadesSpecial` | 460,749 | 369,798 | No Swift file contains the name or builds it; `drawnArt` only produces `…Large{Suit}` and `…Medium{Suit}`. Came in with the PocketPoker mirror (commit `f59d142`). |
| `customSymbols/hand.knocking.fill` | 26,268 | about 7,600 | Only in commented-out lines, `Views/RulesView.swift:150`, `153`. |
| `customSymbols/person.fill.checkmark.and.xmark.mono` | 20,547 | about 7,600 | Only in a commented-out line, `Views/RulesView.swift:151`. |

### 6.2 Shipped for unreleased themes

Hilma and The Test are commented out of `DeckTheme.all` (`Themes/DeckTheme.swift:123-127`, `139-143`), so no player can equip or send them. Their art still ships:

| Imageset | Source | Compiled |
|---|---:|---:|
| `cardBackHilma` | 1,113,621 | 856,681 |
| `cardBackTheTest` | 1,659,086 | 1,293,896 |
| `cardBackHilmaFoil` | 167,037 | 135,124 |
| `cardBackTheTestFoil` | 355,720 | 274,030 |
| **Total** | **3,295,464** | **2,559,731** |

The two foils are the largest in the app by an order of magnitude (the median live foil is about 21 KB). Removing all four is safe at runtime: an unknown back name falls back to red (`CurrentTheme.swift:101-103`) and a missing foil is simply not drawn (`CardFoil.swift:26-32`). The two style entries in `LetterCardView.swift:69`, `71` can stay.

### 6.3 Shipped for the 8 unreleased games

The games are commented out of the menu at `Views/MainMenuView.swift:56-63`. Their assets total 1,212,312 B source and 1,020,238 B compiled, and Cribbage is 844 KB of that. The seven placeholder games together are about 176 KB compiled, so the TO DO item "exclude assets from unreleased games (see: transcript images)" is worth only about 1 MB, and about 0.18 MB if Cribbage ships next.

## 7. Placeholder art: what there is to draw

Only Cribbage has real art. For the other seven games every menu and transcript asset is a generated placeholder: a flat glyph, a Times-style serif title instead of the blackletter the released games use, and a flat green transcript with four small cards.

Specs the real art should match, taken from the released games:

- **Art overlay**: 682x1023 RGBA, transparent outside the artwork, drawn over `blankCard`. Released examples occupy boxes around 473x734 (Gin) to 597x777 (Golf).
- **Title text overlay**: 682x1023, gray plus alpha, 16 gray levels. The title runs down the left edge and again, rotated 180 degrees, up the right edge, inside roughly x 30-651, y 47-976.
- **Transcript template**: 1080x720, opaque, on the felt. Released ones are 256-colour palette PNGs.
- **Canvas ratio**: see 7.3 before drawing more at 682x1023.

### 7.1 Per game

| Game | Imageset | File | Pixels | Bytes | State |
|---|---|---|---|---:|---|
| Cribbage | `Transcript/CribbageDefault` | `CribbageDefault.png` | 1080x720 | 584,135 | Real art. No title lettering (Golf's has none either; Gin's and Crazy 8s' do). |
| Cribbage | `cribbageArt` | `cribbageArtOverlay.png` | 682x1023 | 319,849 | Real art (the bassinet). |
| Cribbage | `cribbageTitleText` | English (base), Chinese (`zh`), Korean (`ko`), Russian (`ru`) | 682x1023 | 59,514 | Real. |
| Spades | `Transcript/SpadesDefault` | `SpadesDefault.png` | 1080x720 | 9,910 | Placeholder |
| Spades | `spadesArt` | `spadesArtOverlay.png` | 682x1023 | 9,273 | Placeholder (flat spade) |
| Spades | `spadesTitleText` | `spadesTitleTextEnglish.png` | 682x1023 | 11,811 | Placeholder, base only |
| Hearts | `Transcript/HeartsDefault` | `HeartsDefault.png` | 1080x720 | 14,886 | Placeholder |
| Hearts | `heartsArt` | `heartsArtOverlay.png` | 682x1023 | 12,324 | Placeholder (flat heart) |
| Hearts | `heartsTitleText` | `heartsTitleTextEnglish.png` | 682x1023 | 9,144 | Placeholder, base only |
| Euchre | `Transcript/EuchreDefault` | `EuchreDefault.png` | 1080x720 | 15,686 | Placeholder |
| Euchre | `euchreArt` | `euchreArtOverlay.png` | 682x1023 | 6,615 | Placeholder (letter J) |
| Euchre | `euchreTitleText` | `euchreTitleTextEnglish.png` | 682x1023 | 10,299 | Placeholder, base only |
| Idiot | `Transcript/IdiotDefault` | `IdiotDefault.png` | 1080x720 | 22,256 | Placeholder |
| Idiot | `idiotArt` | `idiotArtOverlay.png` | 682x1023 | 10,478 | Placeholder (numeral 2). Also used for Vändtia; there is no separate Vändtia art. |
| Idiot | `idiotTitleText` | `idiotTitleTextEnglish.png` | 682x1023 | 8,189 | Placeholder, base only |
| Idiot (Vändtia) | `vandtiaTitleText` | `vandtiaTitleTextSwedish.png` | 682x1023 | 10,594 | Placeholder, base only |
| Scopa | `Transcript/ScopaDefault` | `ScopaDefault.png` | 1080x720 | 17,325 | Placeholder |
| Scopa | `scopaArt` | `scopaArtOverlay.png` | 682x1023 | 5,048 | Placeholder (flat diamond) |
| Scopa | `scopaTitleText` | `scopaTitleTextEnglish.png` | 682x1023 | 13,254 | Placeholder, base only |
| Whot | `Transcript/WhotDefault` | `WhotDefault.png` | 1080x720 | 11,955 | Placeholder |
| Whot | `whotArt` | `whotArtOverlay.png` | 682x1023 | 5,885 | Placeholder (flat star) |
| Whot | `whotTitleText` | `whotTitleTextEnglish.png` | 682x1023 | 10,152 | Placeholder, base only |
| Yaniv | `Transcript/YanivDefault` | `YanivDefault.png` | 1080x720 | 17,213 | Placeholder |
| Yaniv | `yanivArt` | `yanivArtOverlay.png` | 682x1023 | 4,177 | Placeholder (exclamation mark) |
| Yaniv | `yanivTitleText` | `yanivTitleTextEnglish.png` | 682x1023 | 12,340 | Placeholder, base only |

That is 22 placeholder imagesets (7 transcript templates, 7 art overlays, 8 title texts) across seven games.

### 7.2 Locale variants that exist today

| Title text set | Variants |
|---|---|
| `crazy8sTitleText` | base, fr, it, nl, ko, ru, vi, zh-Hans, zh-Hant |
| `mauMauTitleText`, `switchTitleText`, `pestenTitleText` | base only (region variants picked in code, `MainMenuView.swift:2641-2647`) |
| `ginRummyTitleText` | base, fr, ko, ru, vi, zh |
| `golfTitleText` | base, ko, ru, vi, zh-Hans, zh-Hant |
| `cribbageTitleText` | base, ko, ru, zh |
| Transcript `GinDefault` | base, zh |
| Transcript `Crazy8sDefault` | base, zh-Hans |

For each new game, the set that matches Cribbage is base plus ko, ru and Chinese; vi exists for Gin, Golf and Crazy 8s; fr, it and nl exist only where the name changes in that language.

Two things to settle before drawing more:

- **Chinese is tagged two ways.** Gin and Cribbage title text and the Gin transcript use the parent `zh`. Golf and Crazy 8s use `zh-Hans` and `zh-Hant`. The Crazy 8s transcript has `zh-Hans` only, so Traditional Chinese has no localized version of it. I did not test on a device which variant a zh-Hans or zh-Hant phone resolves for the `zh`-tagged sets; this is the same question as the TO DO line "review the parent chinese local".
- **Project regions with no title-text variant in any game**: ar, de, de-CH, hi, ja, pt-BR, pt-PT, es, tr, sv, da, nb, nn, pl, fi, he, th, ms, id. German is covered for Crazy 8s only through the Mau-Mau region variant.

### 7.3 The menu logo canvas is 2:3, every other card is 7:10

`blankCard` and every art and title layer are 682x1023 (ratio 0.6667). `GameLogoCard.bake` composites them at that size (`MainMenuView.swift:2701-2717`), and the result is drawn with `.resizable().aspectRatio(0.7, contentMode: .fit)` (`MenuFlipCard.swift:134-136`, `CardView.swift:99-101`). A resizable image given an explicit ratio is stretched to it, so each game card is drawn 5% wider than it was painted (0.7 / 0.6667 = 1.05). Round art such as the 8-ball on the spider becomes slightly oval. Traced in code, not confirmed on a device. New art is better drawn on a 700x1000 canvas, with the existing layers re-exported to match, or the draw changed to 2:3.

## 8. The three TO DO items

### 8.1 "Dark felt via overlay (save 1.4 MB)" is stale

There is no dark felt any more. Commit `2acf554` (15 Nov, "…the Light Felt for Good") deleted `feltBackgroundDark` and `feltBackgroundLight` and replaced them with one tile, `feltTile.imageset/feltTile.png`: 1024x1024 opaque RGB, 2,175,711 B source, 1,496,674 B compiled, the largest single rendition in the app. It is laid as a pattern colour on the page layer (`FeltBackgroundView.swift:47-51`).

The saving that is still available is the tile's encoding. It is a noisy green weave (mean RGB 20/129/86), which lossless compression handles badly:

| Option | Compiled | Saves | Note |
|---|---:|---:|---|
| Today, lossless PNG | 1,496,674 | | |
| JPEG quality 90 source | 491,928 (file; a JPEG source is stored as-is, see 8.4) | 1.00 MB | Opaque, so no alpha problem. 1024 is a multiple of 8, so block edges align at the tile seam. |
| 256-colour palette PNG | 315,250 | 1.18 MB | PSNR 34.6 dB with my quantiser; all the colours are greens. |
| `compression-type: lossy` | 1,059,003 | 0.44 MB | actool stores opaque images as 15-bit RGB555, not HEVC. Banding risk. Do not use. |

A 512x512 crop is not an option: the tile wraps cleanly at 1024 (seam difference 17.4 against 16.4 between neighbouring columns), and a crop would not.

### 8.2 "Shrink Joker card assets"

The 16 jokers are 3,529,398 B source, 2,685,238 B compiled, in two sizes:

- **700x1000**: `jokerBlack` 130,647 B, `jokerRed` 130,001 B, `jokerBlackEnchanted` 808,112 B, `jokerRedEnchanted` 888,673 B. The two Enchanted jokers are half the group: 1,344,204 B compiled.
- **350x500**: the other 12, 97 to 182 KB each.

Halving the Enchanted jokers to 350x500 would save about 1.0 MB compiled. It would also make them soft where jokers are seen largest: the theme-picker peek draws a joker at 280 pt, 840 px on a 3x phone (section 3). The 700x1000 jokers are the correctly sized ones; the other 12 are the ones that are too small. Better to keep the pixels and change the encoding: the two Enchanted jokers measured 1,344,204 B lossless, 456,120 B with `lossy`, 394,127 B as palette-256 (PSNR about 35 dB). That saves 0.89 to 0.95 MB with no loss of resolution.

### 8.3 Transcript images

- 15 PNGs, 1080x720, 3,977,473 B source, 4,025,347 B compiled (8.4% of the car).
- They are the `MSMessageTemplateLayout` fallback inside an `MSMessageLiveLayout` (MVC:936, 1015, 1198, 1281). A player with the extension installed sees the live SwiftUI bubble; the PNG shows only where live layout is not available.
- Real art: `CardGameWon` 588,587 B, `CribbageDefault` 584,135, `CardGamesDefault` 532,071, `GinDefault` 521,460 plus zh 521,864, `Crazy8sDefault` 424,834 plus zh-Hans 426,939, `GolfDefault` 268,352.
- They are already palette PNGs. The felt texture in the background is what makes them large, and `lossy` makes them bigger (4.75 MB), not smaller.

| Option | Total | Saves |
|---|---:|---:|
| Today | 3,977,473 | |
| JPEG quality 80 at 1080x720 | 2,306,893 | 1.67 MB |
| 720x480, palette PNG | 2,207,824 | 1.77 MB |
| 720x480, JPEG quality 80 | 1,061,955 | 2.92 MB |
| 720x480, JPEG quality 70 | 848,007 | 3.13 MB |

`GolfDefault` is the exception: it is smaller as the PNG it is now than as a JPEG at full size, so pick per image.

### 8.4 What actool does with each encoding (measured on 14 sample images)

| Source and setting | Stored as | Example: one Tarot front (376,876 B PNG) |
|---|---|---:|
| PNG, default | `deepmap2`, lossless | 271,070 |
| PNG, `compression-type: lossy` | HEVC with alpha kept | 100,675 |
| PNG quantised to 256 colours | `deepmap2`, lossless of the quantised pixels | 71,855 |
| HEIC source (sips, quality 80, with alpha) | kept as HEIF | 70,806 |
| JPEG source (quality 85, no alpha) | kept as JPEG | 77,969 |
| PNG, `gpu-optimized-best` or `-smallest` | same bytes as `lossy` | 100,675 |

Cautions:

- `lossy` on an **opaque** image becomes 15-bit RGB555 and can grow (transcripts 4.03 to 4.75 MB).
- `lossy` on the **foil masks** grows them (0.86 to 1.24 MB).
- Flat line-art backs grow under `lossy` (`cardBackRed` 89 KB to 221 KB).
- `--optimization space` changed nothing (48,107,464 B either way).

Set `lossy` per imageset, on painterly RGBA art only.

## 9. Quality and consistency

- **Corner radius differs between backs and painted fronts.**
  - Backs and foils: a continuous corner at 10% of the width, cut by `scripts/round_card_backs.py` to match `CardOutline` (`CardFace.swift:329-335`). All 53 back PNGs measure identically (corner reaches 73 px in on a 700 px card).
  - Painted fronts, jokers, themed aces and `blankCard`: an older circular corner of about 8.2 to 8.9% of the width (25 px on 350, 52 px on 700).
  - So a card's silhouette changes slightly when it flips from back to painted front, and when a hand switches between drawn faces (10% continuous) and painted fronts. Running the same outline mask over the fronts would unify it; it only removes pixels.
- **Padding.** The 52 default fronts carry a 1 px transparent margin on every side (card 313x448 inside 315x450), so a default card is 0.6% smaller than an Enchanted or Tarot card at the same frame height. Nothing else is padded.
- **Resolution families**: backs 700x1000, default fronts 315x450, full-deck fronts 350x500, jokers mixed 350x500 and 700x1000, themed aces 700x1000, menu layers 682x1023. Three different ratios of "same card" pixels to one drawn size; the mixed jokers are the only visible inconsistency.
- **2x/3x coverage.** None of the 349 imagesets has scale variants. Every image is one universal slot, which Xcode treats as 1x. Because everything is drawn `.resizable()` into a frame this is harmless on screen. It does mean an iPad downloads the same pixels as a 3x iPhone. Adding @2x variants would save iPads some bytes and grow the repo; not worth it next to the encoding wins.
- **Vector.** I would not convert.
  - The flat art is already tiny as bitmaps (36 title texts compile to 266 KB in total; 33 flag backs to 871 KB, or 494 KB as palette).
  - Bitmaps are within 5% of the largest draw size, so vectors would not look sharper.
  - With "Preserve Vector Data" actool stores the vector and the rasters, which is larger. Without it, it rasterises to 1x/2x/3x at the PDF's point size, which only gains iPad thinning.
- **Compression settings.** Everything is `automatic` (lossless). There is no `ASSETCATALOG_COMPILER_OPTIMIZATION` in `project.pbxproj`, and setting it to `space` makes no difference.
- **Thinned size.**
  - Thinning removes nothing (all renditions scale 1, universal), and the car is incompressible.
  - Assets cost about 48 MB installed and about 47.6 MB of download on every device.
  - With the 21 Oct archive's other parts (binary 5.69 MB, music 5.73 MB, fonts 1.30 MB, strings 1.25 MB) the extension comes to about 62 MB, against 43.8 MB in that archive.
  - The binary will be larger now that eight more games compile in; I did not build, so that part is not measured.

## 10. Fonts and audio

- **`Fonts/` is 1,307,632 B, and 969,084 B of it is `Boecklins Universe.ttf`**: 1,670 glyphs covering Latin, Greek, Cyrillic, Vietnamese and symbols. It is used for one thing, the letters on Enchanted letter cards at 32 pt (`LetterCardView.swift:63`). The two Chinese fonts were already subset to 17 glyphs (6.7 KB and 10.9 KB). Subsetting Boecklins the same way, to the letters the invite chants use, should save 0.7 to 0.85 MB. Other fonts: Holtzschue 125,600 B (67 glyphs), SuperShake 102,616 B, Kingthings Widow 92,728 B.
- **`Audio/Background Music` is 5,729,313 B**: three mono MP3s at 96 kbps, 135 to 179 s (`bestElevator` 1.62 MB, `genericElevator` 1.97 MB, `jazzyElevator` 2.15 MB). Re-encoding to HE-AAC mono at about 48 kbps would roughly halve them, about 2.8 MB. This is an estimate, not a measurement.
- **Sound effects are 204 KB** in three formats (2 AAC, 1 uncompressed CAF at 73 KB, 2 MP3). Too small to matter; the TO DO already plans to move them to PocketPoker's format.

## 11. Prioritised changes

Savings are compiled bytes in `Assets.car`, measured unless marked estimated.

| # | Change | Saves | Effort | Risk |
|---|---|---:|---|---|
| 1 | Quantise the 52 Tarot fronts to 256-colour PNGs (pngquant). They are halftone print scans with few colours. | 10.45 MB (13.87 to 3.42) | Small, scripted, no code | Low. PSNR 34.0 to 36 dB with a weak quantiser; one crop checked at 2x. Owner should eyeball a few courts. Alternative: `lossy` saves 8.87 MB with no file changes. |
| 2 | Take Hilma and The Test (2 backs, 2 foils) out of the catalog; keep the art elsewhere. | 2.56 MB | Trivial | None at runtime. They have to be re-added before those themes are listed. |
| 3 | Delete `enchLargeSpadesSpecial` and the two commented-out symbols. | 0.38 MB | Trivial | None; unreferenced. |
| 4 | Quantise the flat art where the palette version measured 39 dB or better: 13 classic and gradient backs, 52 default fronts, 33 flag backs, 25 foils, Tarot suits, title texts, default and three other jokers (190 renditions). | 4.80 MB (7.65 to 2.85) | Small, scripted | Low. Foils and title texts come out effectively lossless. Check the Ocean and Sunset gradients for banding (the one Ocean crop I looked at was clean). |
| 5 | Shrink the transcript fallbacks: 720x480 JPEG quality 80, keeping Golf as PNG. | about 2.9 MB | Small | Low. Only seen where the live bubble is not. Confirm how it looks on a Mac. |
| 6 | Re-encode `feltTile` as JPEG quality 90 or palette-256. This replaces the stale "Dark felt" TO DO. | 1.00 to 1.18 MB | Trivial | Low. It is behind every screen, so compare on a device, in the dark areas especially. |
| 7 | Flag the Enchanted family `lossy` (52 fronts, 38 face drawings, 2 jokers, back and Base; 95 renditions). This also closes "Shrink Joker card assets" without losing resolution. | 8.42 MB (13.68 to 5.26) | Small, JSON only | Medium. HEVC quality could not be inspected here; this is hand-painted colour-pencil art and a $2.99 product. Needs the owner's eye on device. Palette saves more (9.33 MB) but dropped the Enchanted back to 29 dB; do not palette that back. |
| 8 | `lossy` on the remaining painterly pieces: Koi and Beginner's Luck backs, Gin and knight menu art, seven themed jokers. | 2.06 MB (3.14 to 1.08) | Small | Medium, same reason as 7. |
| 9 | Replace the nine `…Base` backs with centre patches drawn over the full back. | about 2.2 MB lossless; about 0.8 MB if 4 and 7 are done first | Medium, code in `LetterCardImage` | Low to medium. Patch must land pixel-exact. |
| 10 | Subset `Boecklins Universe.ttf`. | 0.7 to 0.85 MB (estimated) | Small | Low. Letters outside the subset fall back to the system serif. |
| 11 | Re-encode the three music tracks. | about 2.8 MB (estimated) | Small | Low; listen for artefacts. |
| 12 | Quality: re-export full-deck fronts and the 12 small jokers at 700x1000 if larger sources exist. | Costs bytes (about +3 to 5 MB after palette or lossy) | Depends on source art | None. Fixes the 1.68x upscale in the deck preview and peek. |
| 13 | Quality: move the menu logo layers to a 7:10 canvas (or draw them at 2:3). | 0 | Small | Low. Fixes the 5% stretch. Do before drawing the seven new games. |
| 14 | Quality: cut painted fronts, jokers, aces and `blankCard` to the same 10% continuous outline as the backs; drop the 1 px margin on default fronts. | 0 | Small, extend `round_card_backs.py` | Low. Thin border art near corners loses a few pixels. |
| 15 | Settle Chinese tagging (`zh` against `zh-Hans`/`zh-Hant`) and add the missing zh-Hant Crazy 8s transcript. | 0 | Small | Needs a device check first. |
| 16 | Drop the duplicate `pestenTitleText` PNG; exclude unreleased-game assets. | 0.006 MB; about 1.0 MB (0.18 MB once Cribbage ships) | Trivial | Low. Not worth doing for size alone. |

Totals: items 1 to 6 take the car from 48.0 MB to about 26 MB with no change to the Enchanted art. Adding 7 and 8 brings it to about 15 to 16 MB. Items 10 and 11 take about 3.5 MB more out of the extension outside the catalog.

## 12. Files

- This report: `/private/tmp/claude-501/s/612126696182/scratchpad/audit/assets.md`
- Per-file inventory: `/private/tmp/claude-501/s/612126696182/scratchpad/work/assets/inventory.json` and `/private/tmp/claude-501/s/612126696182/scratchpad/work/assets/table.tsv`
- Compiled renditions of the 22 Dec build: `/private/tmp/claude-501/s/612126696182/scratchpad/work/assets/car_dec22.json`
- Per-rendition sizes under each scenario (now, lossy, palette): `/private/tmp/claude-501/s/612126696182/scratchpad/work/assets/rend_compiled.json`
- Palette PSNR per file: `/private/tmp/claude-501/s/612126696182/scratchpad/work/assets/full/pal_stats.json`
- Contact sheets (menu cards, transcripts, backs, jokers, comparisons): `/private/tmp/claude-501/s/612126696182/scratchpad/work/assets/sheets/`
- Scripts: `inventory.py`, `summary.py`, `table.py`, `corners.py`, `refs.py`, `sheets.py`, `full_exp.py` in `/private/tmp/claude-501/s/612126696182/scratchpad/work/assets/`

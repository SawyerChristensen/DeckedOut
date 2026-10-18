# DeckedOut — Human To Do

Things only a person can do: artwork, App Store Connect, Apple accounts and devices, product decisions.
Each `##` heading matches a feature in `TO DO.md`. Check a box when it's done and auto-dev takes it from there.

---

## Cribbage
- [ ] Set up a way to actually send iMessage games: two simulators signed into sandbox Apple IDs with iMessage, or two real devices. Right now sending an invite fails with "Unable to Send", so nothing past the invite can be tested. Once it works, note how here.

## Spades (4 players)
- [ ] Replace the placeholder Spades menu art, title text, and transcript template (`spadesArt`, `spadesTitleText`, `SpadesDefault`) with final artwork; S7 landed English-only placeholders (`spadesArt` glyph, `spadesTitleText` plain serif). Also add zh/ko/ru title-text variants like Cribbage's.
- [ ] Set up a way to actually send iMessage games: two simulators signed into sandbox Apple IDs with iMessage, or two real devices — same blocker already logged under Cribbage. Needed for S9's full 4-player play-through.

## Others?
- [ ] Decide which additional Crazy 8s variants (if any) to add, and name them. Until then there is nothing for an agent to build.

## Hearts
- [ ] Replace the placeholder Hearts menu art, title text, and transcript template (`heartsArt`, `heartsTitleText`, `HeartsDefault`) with final artwork once they exist (H7 landed English-only placeholders: a red heart glyph and plain serif title). Also add zh/ko/ru title-text variants like Cribbage's.
- [ ] Create the `deckedout.first_win.hearts` (10 pts) achievement in App Store Connect and `GameCenterResources.gamekit`; H4a added the code side, and it does nothing until the achievement exists (Game Center is unsupported in iMessage for now, so low priority).
- [ ] Decide the game length: Hearts to 100 is ~5–10 hands and roughly 200–450 iMessage messages; 50 is the common short game and just changes one constant. Default stays 100 until you say otherwise.
- [ ] Set up a way to actually send iMessage games: two simulators signed into sandbox Apple IDs with iMessage, or two real devices — same blocker already logged under Cribbage. Needed for H9's full 4-player play-through.

## Euchre (4 players)
- [ ] Replace the placeholder Euchre menu art, title text, and transcript template (`euchreArt`, `euchreTitleText`, `EuchreDefault`) with final artwork once they exist (placeholders arrive in E7/E4a: English-only). Also add zh/ko/ru title-text variants like Cribbage's.
- [ ] Create the `deckedout.first_win.euchre` (10 pts) achievement in App Store Connect and `GameCenterResources.gamekit` once the code side lands (E4a); it does nothing until the achievement exists (Game Center is unsupported in iMessage for now, so low priority).
- [ ] Decide two house rules: "stick the dealer" (dealer must name trump if everyone passes in round 2; v1 throws the hand in instead) and whether games go to 10 (default) or a shorter 5.
- [ ] Set up a way to actually send iMessage games: two simulators signed into sandbox Apple IDs with iMessage, or two real devices — same blocker already logged under Cribbage. Needed for E9's full 4-player play-through.

## Idiot
- [ ] Replace the placeholder Idiot menu art, title text, and transcript template (`idiotArt`, `idiotTitleText`, `IdiotDefault`) with final artwork once they exist (placeholders arrive in I4a/I7: English-only). Also add zh/ko/ru title-text variants like Cribbage's.
- [ ] Create the `deckedout.first_win.idiot` (10 pts) achievement in App Store Connect and `GameCenterResources.gamekit` once the code side lands (I4a); it does nothing until the achievement exists (Game Center is unsupported in iMessage for now, so low priority).
- [ ] Decide the loss framing: v1 counts everyone except the last player ("the Idiot") as a winner for win tracking and shows "You're the Idiot!" to the loser. Say if you'd rather the win screen and captions be softer or only credit first place.
- [ ] Set up a way to actually send iMessage games: two simulators signed into sandbox Apple IDs with iMessage, or two real devices — same blocker already logged under Cribbage. Needed for I9's play-through.

## Vändtia
- [x] Decide what Vändtia should be in the app: decided 2026-10-18, it's Idiot's regional rules variant for Sweden (like Crazy 8s' Mau-Mau/Switch/Pesten). Built in V1.
- [ ] Replace the placeholder Vändtia menu title text (`vandtiaTitleText`, a stacked bold serif "Vändtia" like `idiotTitleText`) with final artwork. The menu art and transcript image stay Idiot's (`idiotArt`, `IdiotDefault`) unless you want Vändtia's own.
- [ ] Optional: say whether any region besides Sweden and Åland should default to Vändtia. No source names one.
- [ ] Set up a way to actually send iMessage games: two simulators signed into sandbox Apple IDs with iMessage, or two real devices — same blocker already logged under Cribbage. Needed for V2's play-through.

## Scopa?
- [ ] Replace the placeholder Scopa menu art, title text, and transcript template (`scopaArt`, `scopaTitleText`, `ScopaDefault`) with final artwork once they exist (placeholders arrive in SC4a/SC7: English-only). Also add zh/ko/ru title-text variants like Cribbage's.
- [ ] Create the `deckedout.first_win.scopa` (10 pts) achievement in App Store Connect and `GameCenterResources.gamekit` once the code side lands (SC4a); it does nothing until the achievement exists (Game Center is unsupported in iMessage for now, so low priority).
- [ ] Decide two Scopa calls: the game target (default 11 points, roughly 110-180 iMessage messages for two players; a shorter target is one constant) and whether French-suited cards are acceptable with ♦ standing in for coins (the alternative is Italian-suited card art, which is a bigger art job).
- [ ] Set up a way to actually send iMessage games: two simulators signed into sandbox Apple IDs with iMessage, or two real devices — same blocker already logged under Cribbage. Needed for SC9's play-through.

## Whot
- [ ] Decide whether `WhotCardFaceView`'s programmatic card faces (a drawn suit glyph + number, no raster art) should become the permanent style or be replaced by illustrated/licensed Whot card art. Nothing else is blocked on this.
- [ ] Replace the placeholder Whot menu art, title text, and transcript template (`whotArt`, `whotTitleText`, `WhotDefault`) with final artwork once they exist. Also add zh/ko/ru title-text variants like Cribbage's.
- [ ] Create the `deckedout.first_win.whot` (10 pts) achievement in App Store Connect and `GameCenterResources.gamekit` once the code side lands; it does nothing until the achievement exists (Game Center is unsupported in iMessage for now, so low priority).
- [ ] Set up a way to actually send iMessage games: two simulators signed into sandbox Apple IDs with iMessage, or two real devices — same blocker already logged under Cribbage. Needed for W9's play-through.

## Yaniv?
- [ ] Replace the placeholder Yaniv menu art, title text, and transcript template (`yanivArt`, `yanivTitleText`, `YanivDefault`) with final artwork once they exist (placeholders arrive in Y4a/Y7: English-only; no card-face art is needed, Yaniv reuses the shared deck). Also add zh/ko/ru title-text variants like Cribbage's.
- [ ] Create the `deckedout.first_win.yaniv` (10 pts) achievement in App Store Connect and `GameCenterResources.gamekit` once the code side lands (Y4a); it does nothing until the achievement exists (Game Center is unsupported in iMessage for now, so low priority).
- [ ] Set up a way to actually send iMessage games: two simulators signed into sandbox Apple IDs with iMessage, or two real devices — same blocker already logged under Cribbage. Needed for Y9's play-through.

## Verify shared IAP entitlements
- [ ] Sandbox-purchase an IAP and confirm the shared entitlement unlocks correctly in both the app and the extension.

## Verify App Store languages for CGFI
- [ ] Check that multiple languages show up on the Card Games for iMessage App Store listing.

## Game Center in iMessage (waiting on Apple)
- [x] Achievements set up in App Store Connect
- [x] Game Center enabled in App Store Connect
- [x] Entitlements in both the extension and the parent stub
- [x] Game Center capability enabled on the identifier
- [ ] Get official Game Center support for iMessage-only apps from Apple (Feedback Assistant report filed)

## Game Center win icons (sunset & ocean)
- [ ] Change the Game Center 1-win and 2-win achievement icons to sunset and ocean.

## More localized App Store listings
- [ ] Roll out more localized listings once the max-conversion design is confirmed.

## Voice Control can't send discards (Apple limitation)
- [ ] Follow up on the Feedback Assistant report: `send()` seems to require a real touch, so Voice Control can't send a discard.

## Test +2 stacking in Crazy 8s group chats
- [ ] Play a real group chat Crazy 8s game and stack +2 cards; note anything wrong here.

# Trick Door Studio Kit status

| Must-have | Status | Where |
|---|---|---|
| Review prompt | ✅ Own 5-star pre-prompt: 4-5 → Google Play, 1-3 → feedback email. After the **3rd cleared room** with ≥2 stars (0-8 deaths), then every 6 rooms, never after a skip or a painful 1-star clear, shown **instead of** the full-screen ad | `Studio.should_ask_review`, `GameScreen._after_level` |
| Ads | ✅ Real AdMob on Android (Poing Studios plugin 5.1), copied from Fuse Fort: GDPR consent, banner (menus only, from room 3), interstitial after a cleared room (from room 4, gap ≥60 s, ≤40/day, payers ad-free) + optional "breather" ad every `trickdoor.adEveryDeaths` deaths (only in the respawn pause), rewarded (show traps, watch the solution, skip room, x2 coins, free coins, x2 login), app open (after 4 h away). ⏳ **Google test ad units** until real IDs go into `REAL_UNITS` in `scripts/studio/AdMobAds.gd` and the app ID into `project.godot` → `[admob] general/android/app_id` | `Studio.gd`, `scripts/studio/AdMobAds.gd` |
| In-app purchases | ✅ `remove_ads` $2.99, `starter_pack` $1.99 (Golden One skin + 2,000 coins + 10 hints + 3 skips), `helper_pack` $1.99 (15 hints + 5 skips), `coins_small` 1,000 / `coins_medium` 6,000 / `coins_large` 15,000. Coin sinks: skins 400-2,000, hint 120, skip 300. ⏳ Test-purchase screen until the Play Billing plugin is added | `Studio.purchase`, `ShopScreen.gd`, `SkinsScreen.gd` |
| Firebase A/B testing | ✅ Live Ops `abKeys` step + `Studio.set_remote_config()`; self-test covers it. ⏳ Needs the Firebase plugin. First test ideas: `trickdoor.adEveryDeaths` 15 vs 0, `trickdoor.star3Deaths` 3 vs 5, `ads.interstitial.startLevel` 4 vs 6 | `LiveOps.resolve`, `Studio.firebase_remote_value` |
| Daily challenge + rewards | ✅ Daily Mirror Room (a known room flipped left-right, same for everyone each UTC day, from room 4), streak rewards on days 3/7/14/30 (+hints), 7-day login calendar (day 7 = 2 hints), x2 with video | `GameManager.gd`, `HomeScreen.gd` |
| Snug Live Ops | ✅ Client, resolver, cache, 5 s timeout, kill switch, maintenance / update / announcement, build stamp in Settings. ⏳ Add the card below to the dashboard | `autoload/LiveOps.gd` |

## Plugins still to add (same as Fuse Fort / BrainQuest)
Search `PLUGIN:` in `autoload/Studio.gd`: Play Billing, in-app review, Firebase Analytics + Remote Config.

## Live Ops dashboard entry (`snug-liveops` → `src/lib/blueprint/games.ts`)
```ts
{
  id: "trickdoor",
  name: "Trick Door: Troll Levels",
  family: "A",
  packageName: "com.snugpuzzle.trickdoor",
  status: "built",
  tagline: "Troll platformer: every door lies",
  color: "#FF8A3D",
  repo: "RaviSanchala01/Devil-style-troll",
  connected: ["liveops.*", "maintenance.*", "update.*", "announce.*", "ads.interstitial.*", "ads.graceLevels",
    "ads.payersNoInterstitials", "ads.rewardedResetsTimer", "ads.rewarded.*", "ads.banner.*", "ads.appOpen.*",
    "economy.startCoins", "economy.coinsPerWin", "economy.coinsPerStar", "economy.videoCoins",
    "shop.removeAdsProductId", "shop.notEnoughCoinsOpensShop", "shop.starterPack.enabled",
    "features.dailyChallenge", "features.loginCalendar", "daily.reward", "streak.rewards", "login.rewards",
    "rewards.doubleWithVideo", "rating.*", "difficulty.skipAfterLosses", "difficulty.hardEvery", "puzzle.hintFree", "puzzle.hintPrice",
    "trickdoor.*"],
  defaults: { "rating.firstLevel": 3, "rating.every": 6, "ads.interstitial.startLevel": 4, "ads.graceLevels": 3,
    "ads.banner.startLevel": 3, "ads.appOpen.startLevel": 5, "economy.startCoins": 100, "economy.coinsPerWin": 30,
    "economy.coinsPerStar": 10, "economy.videoCoins": 100, "daily.reward": 150, "difficulty.skipAfterLosses": 8, "difficulty.hardEvery": 7,
    "puzzle.hintFree": 3, "puzzle.hintPrice": 120, "login.rewards": [40, 60, 80, 100, 130, 160, 250] },
  extras: [{ id: "trickdoor", title: "Trick Door rooms", description: "Stars, deaths, skip/hint prices, breather ads",
    params: [
      p("trickdoor.star3Deaths", "Max deaths for 3 stars", "int", 3, "P1", ["retention", "rating"], { min: 0, max: 20, abTestable: true }),
      p("trickdoor.star2Deaths", "Max deaths for 2 stars", "int", 8, "P1", ["retention", "rating"], { min: 1, max: 40 }),
      p("trickdoor.skipPrice", "Skip a room (coins)", "int", 300, "P1", ["purchases"], { min: 50, max: 2000 }),
      p("trickdoor.tipAfterDeaths", "Show the room's tip after N deaths", "int", 3, "P1", ["retention"], { min: 1, max: 20 }),
      p("trickdoor.solutionAfterDeaths", "Offer 'watch how' video after N deaths", "int", 5, "P1", ["ads", "retention"], { min: 1, max: 30 }),
      p("trickdoor.adEveryDeaths", "Breather full-screen ad every N deaths (0 = off)", "int", 15, "P1", ["ads"], { min: 0, max: 100, abTestable: true, help: "Shown only in the respawn pause; 60 s gap and daily caps still apply" }),
      p("trickdoor.respawnDelay", "Respawn pause (s)", "number", 0.25, "P2", ["retention"], { min: 0.1, max: 2, step: 0.05 }),
      p("trickdoor.controlsSideDp", "Controls gap from side edge (dp)", "number", 34, "P2", ["retention"], { min: 8, max: 80, step: 2 }),
      p("trickdoor.controlsBottomDp", "Controls gap from bottom edge (dp)", "number", 30, "P2", ["retention"], { min: 8, max: 80, step: 2 }),
      p("trickdoor.dailyMinLevel", "Daily Mirror opens after room", "int", 3, "P1", ["retention"], { min: 1, max: 30 }),
      p("trickdoor.hardStart", "First hard (multi-story) room", "int", 15, "P1", ["retention"], { min: 5, max: 100 }),
      p("trickdoor.hardCoinsMultiplier", "Coins multiplier for a hard room", "int", 3, "P1", ["retention", "purchases"], { min: 1, max: 10 }),
      p("trickdoor.mercyAfterDeaths", "Drop 'first tries only' gotchas after N deaths", "int", 20, "P2", ["retention"], { min: 5, max: 100 }),
    ] }],
}
```
Hard rooms: room `trickdoor.hardStart`, then every `difficulty.hardEvery` rooms (default 15, 22, 29, 36 ...).
Check `difficulty.skipAfterLosses`, `puzzle.hintFree`, `puzzle.hintPrice`, `economy.startCoins` and the `announce.*` names against the blueprint; if a shared key doesn't exist yet, add it there first.
Built-in defaults live in `LiveOps.DEFAULTS` and must match.

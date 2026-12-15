# Trick Door: Troll Levels

A Snug Puzzle Studio troll platformer in the spirit of the "every room lies" genre: floors drop,
doors run away, spikes pop, blocks appear above your head. One-screen rooms, instant respawn,
a death counter you'll want to share. Godot 4.8, GDScript, Android (landscape).

- **Package:** `com.snugpuzzle.trickdoor` · **Live Ops id:** `trickdoor` (family A)
- **30 rooms** in 3 worlds (Trust Issues, Sweet Lies, Devil's Den) + a **Daily Mirror Room**
- Trap engine is data: rooms are 32×18 ASCII maps + traps (`scripts/game/Levels.gd`, format in `World.gd`)
- Some rooms change after you die (the trick you just learned stops working)

## Run the tests
```bash
godot --headless --path . -- --selftest --offline     # full self-test (CI runs this)
godot --headless --path . -s tests/Lab.gd -- 7         # one room: solution, troll, mirror
godot --headless --path . -s tests/Jitter.gd           # every room with sloppy human timing
godot --headless --path . -s tests/Trace.gd -- 7       # print the bot's path through a room
```
Every room has a `solve` bot script (proves it's beatable) and a `naive` script (proves the troll
gets a first-timer). The same bot powers the in-game "watch how" video reward.

## Adding a room
Add a dictionary to `RAW` in `scripts/game/Levels.gd`, then run `tests/Lab.gd` until it says `ok`
and `tests/Jitter.gd` shows 20/20.

## Studio Kit
Ads, IAP, review prompt, Firebase A/B and daily rewards: see `docs/STUDIO_KIT.md`.

## CI
Public repo → GitHub-hosted runner (free). Push to `main` → self-test → debug APK on
`releases/tag/test-build` (`trickdoor-test.apk`). No Actions artifacts except logs on failure (1 day).

# Trick Door: Troll Levels

A Snug Puzzle Studio troll platformer in the spirit of the "every room lies" genre: floors drop,
doors run away, spikes pop, blocks appear above your head. One-screen rooms, instant respawn,
a death counter you'll want to share. Godot 4.8, GDScript, Android (landscape).

- **Package:** `com.snugpuzzle.trickdoor` · **Live Ops id:** `trickdoor` (family A)
- **Endless.** 30 hand-made rooms (3 worlds), then rooms built by `scripts/game/RoomGen.gd` from trap
  modules, each one proven by the bot before you see it (beatable, beatable with sloppy timing, trolls a
  first-timer). Same room number = same room for everybody.
- **Hard rooms:** room 15, then every 7th (22, 29, 36 ...) is a generated 3-floor tower (springs up,
  pits drop you a floor), 3x coins, stars allow twice the deaths.
- **Daily Mirror Room**: a hand-made room flipped, same for everybody each day
- Trap engine is data: rooms are 32×18 ASCII maps + traps (`scripts/game/Levels.gd`, format in `World.gd`)
- Some rooms change after you die (the trick you just learned stops working)

## Look, feel, sound
- **Player:** `scripts/art/StickmanPuppet.gd`, a ~68 px procedural stickman (ink outline + white core),
  with expressions, run/jump/fall animation and a 6-piece shatter that tumbles on the tiles.
- **Controls:** `scripts/game/TouchControls.gd`: a slide rocker (◀|▶) + a big JUMP pill, haptics, auto-hidden
  when a keyboard is used.
- **Boot:** no Godot logo. The native boot splash is plain #1D1E2C; `scenes/Boot.tscn` drops the logo
  (`assets/brand/`) in, shows a loading bar and loads `Main.tscn` on a thread.
- **Home:** comic logo (Lilita One font, OFL, `assets/fonts/`) with a trapdoor O, plus a looping demo room.
- **Music:** `autoload/MusicManager.gd` renders a 16 s seamless loop once (120 BPM, marimba + bass) on the
  "Music" bus; ♪ buttons on the HUDs. Add `--musicwav=/abs/path.wav` to the self-test to export it.

## Run the tests
```bash
godot --headless --path . -- --selftest --offline     # full self-test (CI runs this)
godot --headless --path . -s tests/Lab.gd -- 7         # one room: solution, troll, mirror
godot --headless --path . -s tests/Jitter.gd           # every room with sloppy human timing
godot --headless --path . -s tests/Trace.gd -- 7       # print the bot's path through a room
godot --headless --path . -s tests/Gen.gd -- 31 130    # generate + prove endless rooms, with timings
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

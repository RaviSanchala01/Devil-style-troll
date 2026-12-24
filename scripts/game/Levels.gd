class_name Levels
extends RefCounted
## All Trick Door rooms. Each room: name, tip (shown after a few deaths), map (bottom-aligned,
## padded to 18 rows), g (trap groups), t (traps), saws, solve (bot script, proves it's beatable),
## naive (what a first-time player does; the self-test checks the troll really gets them).
## Format details: see World.gd.

const F := "################################"
const WORLDS := [
	{"name": "Trust Issues", "bg": "#F6B26B", "bg2": "#F9CB9C", "block": "#3B2A3F", "accent": "#E8743B"},
	{"name": "Sweet Lies", "bg": "#8FD3C9", "bg2": "#C8EDE6", "block": "#24324A", "accent": "#2EB89A"},
	{"name": "Devil's Den", "bg": "#E27D9C", "bg2": "#F4B6C8", "block": "#2B1B33", "accent": "#C2185B"},
	{"name": "Long Way Home", "bg": "#6E6266", "bg2": "#8A7E82", "block": "#2A0A0E", "accent": "#E53935"},
]
const PER_WORLD := 10

static var _cache: Array = []

## Number of HAND-MADE rooms. The game itself is endless:
##   - hard rooms (15, then every 7th) are generated multi-story towers,
##   - the other slots play the hand-made rooms in order,
##   - after those run out, RoomGen builds single-floor rooms (each proven by the bot).
static func count() -> int:
	return all().size()

static func is_hard(n: int) -> bool:
	return RoomGen.is_hard(n)

## How many hard (tower) slots there are up to and including room n.
static func hard_before(n: int) -> int:
	var start := RoomGen._cfg("trickdoor.hardStart", 15)
	var every: int = maxi(2, RoomGen._cfg("difficulty.hardEvery", 7))
	if n < start:
		return 0
	return (n - start) / every + 1

## Index into the hand-made list for room n, or -1 if room n is generated.
static func handmade_index(n: int) -> int:
	if is_hard(n):
		return -1
	var i := n - hard_before(n)
	return i if i >= 1 and i <= count() else -1

static func is_generated(n: int) -> bool:
	return handmade_index(n) < 0

static func world_of(n: int) -> Dictionary:
	return WORLDS[((n - 1) / PER_WORLD) % WORLDS.size()]

## Section name for the rooms list / home card.
static func world_name(n: int) -> String:
	var w := (n - 1) / PER_WORLD
	if w < WORLDS.size():
		return str(WORLDS[w]["name"])
	return "Endless · %d-%d" % [w * PER_WORLD + 1, (w + 1) * PER_WORLD]

## Room title without building the room (cheap; used by menus).
static func title(n: int) -> String:
	var i := handmade_index(n)
	if i < 0:
		return RoomGen.room_name(n, is_hard(n))
	return str(all()[i - 1]["name"])

static func get_level(n: int) -> Dictionary:
	n = maxi(1, n)
	var i := handmade_index(n)
	if i < 0:
		return RoomGen.get_room(n)
	var lv: Dictionary = all()[i - 1].duplicate(true)
	lv["n"] = n
	lv["hard"] = false
	return lv

static func all() -> Array:
	if _cache.is_empty():
		for i in RAW.size():
			var lv: Dictionary = RAW[i].duplicate(true)
			lv["n"] = i + 1
			lv["map"] = room(lv["map"])
			_cache.append(lv)
	return _cache

## Bottom-aligns a partial map to 18 rows of 32 characters.
static func room(rows: Array) -> Array:
	var out := []
	for k in World.ROWS - rows.size():
		out.append(".".repeat(World.COLS))
	for r in rows:
		var s := str(r)
		if s.length() < World.COLS:
			s += ".".repeat(World.COLS - s.length())
		out.append(s.substr(0, World.COLS))
	return out

## Finds a map character (first hit) as Vector2i, or (-1,-1).
static func find_char(lv: Dictionary, ch: String) -> Vector2i:
	var rows: Array = lv["map"]
	for y in rows.size():
		var x := str(rows[y]).find(ch)
		if x >= 0:
			return Vector2i(x, y)
	return Vector2i(-1, -1)

const RAW := [
	# ------------------------------------------------------------------ World 1
	{"name": "Just Walk", "tip": "Floors don't always stay floors.",
	 "map": [
		"..P..........................D..",
		"#######################aa#######",
		"#######################aa#######",
		"#######################aa#######"],
	 "t": [{"if": [21, 8, 21, 14], "do": [["drop", "a"]]}],
	 "solve": [["run", 22.0], ["jump", 27.0], ["go", 29.5]]},
	{"name": "Stairway to Nope", "tip": "The last step is a liar. Skip it.",
	 "map": [
		"..............................D.",
		"....................dd##########",
		".................ccc..##########",
		"..............bbb.....##########",
		"..P........aaa........##########",
		"###########...........##########",
		"###########^^^^^^^^^^^##########",
		F],
	 "g": {"d": "fake"},
	 "t": [{"stand": "a", "delay": 0.45, "do": [["drop", "a"]]},
		{"stand": "b", "delay": 0.45, "do": [["drop", "b"]]},
		{"stand": "c", "delay": 0.6, "do": [["drop", "c"]]}],
	 "solve": [["run", 10.5], ["jump", 12.5], ["jump", 15.5], ["jump", 18.0], ["run", 19.6], ["jump", 24.5], ["go", 30.5]],
	 "naive": [["run", 10.5], ["jump", 12.5], ["jump", 15.5], ["jump", 18.0], ["jump", 21.0], ["go", 30.5]]},
	{"name": "The Door Has Legs", "tip": "When it runs, chase it. Then look down.",
	 "map": [
		"..P...........ss............D...",
		F, F, F],
	 "g": {"s": "hspike:up"},
	 "t": [{"if": [24, 8, 25, 14], "do": [["door", 3, 14]]},
		{"if": [20, 8, 20, 14], "after": 0, "do": [["pop", "s"]]}],
	 "solve": [["run", 25.2], ["run", 16.5], ["jump", 12.0], ["go", 3.5]]},
	# ---- RAGE ROOM (option B, 24 Dec): long route, many traps ----
	{"name": "Up, Up and Nope", "rage": true, "tip": "The last step moves. Jump past where it is. The door gets shy.",
	 "map": [
		"################################",
		"#..............................#",
		"#..............................#",
		"#............................D.#",
		"#....................#z#########",
		"#....................#^#########",
		"#.................b..###########",
		"#....................###########",
		"#...............#....###########",
		"#....................###########",
		"#............#.......###########",
		"#....................###########",
		"#.........a..........###########",
		"#....................###########",
		"#......#.............###########",
		"#.P..................###########",
		"######^^^^^^^^^^^^^^^###########",
		"################################"],
	 "t": [{"stand": "a", "delay": 0.3, "do": [["drop", "a"]]},
		{"if": [16, 5, 18, 8], "air": true, "do": [["move", "b", 1, 0, 20]]},
		{"if": [21, 1, 21, 3], "do": [["drop", "z"]]},
		{"if": [27, 1, 28, 3], "do": [["door", 25, 3]]}],
	 "solve": [["go", 5.3], ["jump", 7.5], ["jump", 10.5, 7.8], ["jump", 13.5, 10.8], ["jump", 16.5, 13.8], ["jump", 19.5, 16.8],
		["jump", 21.6], ["jump", 24.5, 21.7], ["go", 27.6], ["go", 25.5]],
	 "naive": [["go", 5.3], ["jump", 7.5], ["jump", 10.5], ["jump", 13.5], ["jump", 16.5], ["jump", 18.5], ["jump", 21.6], ["go", 29.5]]},
	{"name": "Mind the Gap", "tip": "Some pits are only pretending. Some stones too.",
	 "map": [
		"..............ffff..............",
		"",
		"..P..........................D..",
		"##########ggggg..ggggg##########",
		"##########^^^^^^^^^^^^##########",
		F],
	 "g": {"g": "ghost", "f": "fake"},
	 "solve": [["run", 14.6], ["jump", 18.6], ["go", 29.5]],
	 "naive": [["run", 8.5], ["jump", 15.5], ["wait", 1.0], ["go", 29.5]]},
	{"name": "Head Bonk", "tip": "Jump late. Very late.",
	 "map": [
		"............hhh.................",
		"",
		"..P...........^^.............D..",
		F, F, F],
	 "g": {"h": "hidden"},
	 "t": [{"if": [12, 6, 12, 14], "air": true, "do": [["show", "h"]]}],
	 "solve": [["run", 13.55], ["jump", 19.0], ["go", 29.5]],
	 "naive": [["run", 12.2], ["jump", 19.0], ["go", 29.5]]},
	# ---- RAGE ROOM (option B, 24 Dec): long route, many traps ----
	{"name": "Saw Chase", "rage": true, "tip": "Don't stop up top. Downstairs, let the saw go first.",
	 "map": [
		"################################",
		"#..............................#",
		"#..............................#",
		"#..............................#",
		"#..............................#",
		"#..............................#",
		"#..............................#",
		"#.P............................#",
		"#########..#..#..##########....#",
		"#########^^#^^#^^##########....#",
		"#..............................#",
		"#..............................#",
		"#..............................#",
		"#..............................#",
		"#..............................#",
		"#.D............................#",
		"####zz##########################",
		"####^^##########################"],
	 "saws": [{"id": "a", "path": [[-2, 7], [34, 7]], "speed": 4.6, "hidden": true, "loop": false},
		{"id": "b", "path": [[16, 9], [16, 15], [16, 9]], "speed": 14, "hidden": true, "loop": false}],
	 "t": [{"if": [5, 1, 5, 7], "do": [["saw", "a"]]},
		{"if": [18, 10, 18, 15], "do": [["saw", "b"]]},
		{"if": [7, 10, 7, 15], "deaths": 1, "do": [["drop", "z"]]}],
	 "solve": [["run", 5.5], ["run", 8.0], ["jump", 11.5], ["jump", 14.5], ["jump", 17.6], ["go", 28.5], ["wait", 0.7],
		["go", 18.3], ["wait", 1.4], ["go", 7.4], ["jump", 2.8, 6.3]],
	 "naive": [["go", 29.0]]},
	{"name": "Low Ceiling", "tip": "Let it fall first. Then walk on it.",
	 "map": [
		"............cccccccc............",
		"",
		"",
		"..P..................s.......D..",
		F, F, F],
	 "g": {"s": "hspike:up"},
	 "t": [{"if": [11, 6, 11, 14], "delay": 0.12, "do": [["move", "c", 0, 3, 12]]},
		{"if": [20, 6, 20, 14], "deaths": 1, "do": [["pop", "s"]]}],
	 "solve": [["go", 11.3], ["wait", 0.6], ["jump", 13.5], ["run", 19.6], ["jump", 24.0], ["go", 29.5]]},
	{"name": "Boing", "tip": "One spring kills. The other one is your ride.",
	 "map": [
		".........#######................",
		".........vvvvvvv................",
		".............................D..",
		"..........................######",
		"..........................######",
		"..........................######",
		"..........................######",
		"..P.......................######",
		"############k##########j########",
		F, F],
	 "g": {"k": "spring:1700", "j": "spring:1450"},
	 "solve": [["run", 11.0], ["jump", 14.0], ["run", 23.3], ["hold", 1, 1.0], ["go", 29.5]]},
	# ---- RAGE ROOM (option B, 24 Dec): long route, many traps ----
	{"name": "Floor Roulette", "rage": true, "tip": "Some floor is fake. Remember which. The first door bites.",
	 "map": [
		"################################",
		"#..............................#",
		"#..............................#",
		"#..............................#",
		"#..............................#",
		"#..............................#",
		"#..............................#",
		"#.P............................#",
		"#####ff###f####ff####f#####....#",
		"#####^^###^####^^####^#####....#",
		"#..............................#",
		"#..............................#",
		"#..............................#",
		"#..............................#",
		"#..............................#",
		"#.D..........pX................#",
		"######zz########################",
		"######^^########################"],
	 "g": {"f": "fake", "p": "hspike:up"},
	 "t": [{"if": [14, 10, 16, 15], "air": true, "do": [["pop", "p"]]},
		{"if": [9, 10, 9, 15], "deaths": 1, "do": [["drop", "z"]]}],
	 "solve": [["go", 4.3], ["jump", 7.8], ["go", 9.3], ["jump", 11.6], ["go", 14.3], ["jump", 17.6], ["go", 20.3], ["jump", 22.6],
		["go", 28.5], ["wait", 0.7], ["run", 16.0], ["jump", 11.0], ["go", 9.4], ["jump", 4.6, 8.4], ["go", 2.5]],
	 "naive": [["go", 29.0]]},
	{"name": "Pick a Door", "tip": "The easy door is never the real door.",
	 "map": [
		"..D............P............X...",
		"#######..#######################",
		"#######^^#######################",
		F],
	 "solve": [["run", 9.6], ["jump", 5.0], ["go", 2.5]],
	 "naive": [["go", 28.5]]},
	{"name": "Saw You Coming", "tip": "Jump when it's close, not when it's far.",
	 "map": [
		"..P..........................D..",
		F, F, F],
	 "saws": [{"id": "s", "path": [[33, 14], [-2, 14]], "speed": 9, "hidden": true}],
	 "t": [{"if": [16, 6, 16, 14], "do": [["saw", "s"]]}],
	 "solve": [["run", 21.0], ["jump", 24.5], ["go", 29.5]]},
	# ---- RAGE ROOM (option B, 24 Dec): long route, many traps ----
	{"name": "Crusher Alley", "rage": true, "tip": "Wait for the pillars. But not under the last one. Below: the floor lies too.",
	 "map": [
		"################################",
		"#.......aa.....bb.....cc.......#",
		"#.......aa.....bb.....cc.......#",
		"#.......aa.....bb.....cc.......#",
		"#..............................#",
		"#..............................#",
		"#..............................#",
		"#.P............................#",
		"#####################z#####....#",
		"#####################^#####....#",
		"#..............................#",
		"#..............................#",
		"#..............................#",
		"#..............................#",
		"#..............................#",
		"#.D............................#",
		"##########fff#####^^############",
		"##########^^^###################"],
	 "g": {"f": "fake"},
	 "t": [{"if": [7, 1, 7, 7], "do": [["move", "a", 0, 4, 16]]},
		{"if": [7, 1, 7, 7], "delay": 1.2, "do": [["move", "a", 0, -4, 6]]},
		{"if": [14, 1, 14, 7], "do": [["move", "b", 0, 4, 16]]},
		{"if": [14, 1, 14, 7], "delay": 1.2, "do": [["move", "b", 0, -4, 6]]},
		{"stand": "z", "delay": 0.3, "do": [["drop", "z"]]}],
	 "solve": [["go", 7.2], ["wait", 2.4], ["go", 14.2], ["wait", 2.4], ["run", 26.5], ["go", 28.5], ["wait", 0.6],
		["jump", 16.4, 20.3], ["jump", 9.3, 13.4], ["go", 2.5]],
	 "naive": [["go", 29.0]]},
	{"name": "Everything Lies", "tip": "Floor, door, spikes. In that order.",
	 "map": [
		"............................bb..",
		"..........................######",
		".....................###..######",
		"..P.....................D.######",
		"###########aa###################",
		"###########aa###################",
		"###########aa###################"],
	 "g": {"b": "hspike:up"},
	 "t": [{"if": [9, 6, 9, 14], "do": [["drop", "a"]]},
		{"if": [20, 6, 20, 14], "do": [["door", 30, 11]]},
		{"if": [27, 6, 27, 11], "do": [["pop", "b"]]}],
	 "solve": [["run", 10.6], ["jump", 15.0], ["go", 19.5], ["jump", 22.0], ["run", 23.6], ["jump", 28.0], ["run", 27.6], ["jump", 31.0]]},
	# ------------------------------------------------------------------ World 2
	{"name": "Run!", "tip": "Don't look back. Seriously, run.",
	 "map": [
		"ww..............................",
		"ww..............................",
		"ww..............................",
		"ww..............................",
		"ww..............................",
		"ww..P........................D..",
		"##########..######..############",
		"##########^^######^^############",
		F],
	 "g": {"s": "hspike:up"},
	 "t": [{"start": true, "delay": 0.8, "do": [["move", "w", 24, 0, 4.2]]}],
	 "solve": [["run", 9.6], ["jump", 13.0], ["run", 17.6], ["jump", 21.0], ["go", 29.5]]},
	# ---- RAGE ROOM (option B, 24 Dec): long route, many traps ----
	{"name": "Going Down?", "rage": true, "tip": "The ride doesn't reach the end. Jump before it drops.",
	 "map": [
		"################################",
		"#..............................#",
		"#..............................#",
		"#..............................#",
		"#..............................#",
		"#..............................#",
		"#..............................#",
		"#.P............................#",
		"#####eee..................#....#",
		"#####^^^^^^^^^^^^^^^^^^^^^#....#",
		"#..............................#",
		"#..............................#",
		"#..............................#",
		"#..............................#",
		"#..............................#",
		"#.D............................#",
		"####zz##########################",
		"####^^##########################"],
	 "saws": [{"id": "b", "path": [[-2, 15], [34, 15]], "speed": 9, "hidden": true, "loop": false}],
	 "t": [{"stand": "e", "do": [["move", "e", 9, 0, 3]]},
		{"stand": "e", "delay": 4.0, "do": [["move", "e", 9, 0, 3]]},
		{"stand": "e", "delay": 8.0, "do": [["drop", "e"]]},
		{"if": [7, 10, 7, 15], "do": [["drop", "z"]]},
		{"if": [22, 10, 22, 15], "deaths": 2, "do": [["saw", "b"]]}],
	 "solve": [["go", 4.4], ["jump", 6.5], ["wait", 6.9], ["go", 28.5], ["wait", 0.7],
		["go", 22.5], ["dodge", "b", 1.8, 12.0], ["go", 7.4], ["jump", 2.8, 6.4]],
	 "naive": [["go", 4.4], ["jump", 6.5], ["wait", 12.0]]},
	{"name": "Bump Around", "tip": "Hit your head on the empty air near the wall.",
	 "map": [
		".............................D..",
		"................################",
		"................################",
		".............gg.################",
		"..P.............################",
		F, F, F],
	 "g": {"g": "ghost"},
	 "solve": [["go", 11.5], ["jump", 13.8], ["run", 14.6], ["jump", 19.0], ["go", 29.5]]},
	{"name": "Hurry Up", "tip": "Don't stop. Ever.",
	 "map": [
		"aaPaaabbbbbbcc..ccdddddd.....D..",
		"##############..################",
		"##############^^################",
		F],
	 "g": {"a": "hspike:up", "b": "hspike:up", "c": "hspike:up", "d": "hspike:up"},
	 "t": [{"start": true, "delay": 1.4, "do": [["pop", "a"]]}, {"start": true, "delay": 2.6, "do": [["pop", "b"]]},
		{"start": true, "delay": 3.7, "do": [["pop", "c"]]}, {"start": true, "delay": 4.8, "do": [["pop", "d"]]}],
	 "solve": [["run", 13.6], ["jump", 17.0], ["go", 29.5]],
	 "naive": [["wait", 2.0], ["go", 29.5]]},
	# ---- RAGE ROOM (option B, 24 Dec): long route, many traps ----
	{"name": "One More Try", "rage": true, "tip": "It remembers you. Every try, one more surprise.",
	 "map": [
		"################################",
		"##########cc####################",
		"#..............................#",
		"#.P............................#",
		"#..............s...............#",
		"#####a###################.....##",
		"#####^###################.....##",
		"#########################.....##",
		"#########################.....##",
		"#########################.....##",
		"#########################.....##",
		"#########################.....##",
		"#########################.....##",
		"#..............................#",
		"#..............................#",
		"#.D............................#",
		"########z#######################",
		"########^#######################"],
	 "g": {"s": "hspike:up"},
	 "t": [{"if": [4, 2, 4, 4], "do": [["drop", "a"]]},
		{"if": [13, 2, 14, 4], "deaths": 1, "do": [["pop", "s"]]},
		{"if": [9, 2, 9, 4], "deaths": 2, "do": [["move", "c", 0, 3, 14]]},
		{"if": [9, 2, 9, 4], "deaths": 2, "delay": 1.3, "do": [["move", "c", 0, -3, 6]]},
		{"if": [10, 13, 10, 15], "deaths": 3, "do": [["drop", "z"]]},
		{"if": [3, 13, 5, 15], "deaths": 4, "do": [["door", 29, 15]]}],
	 "solve": [["go", 4.4], ["jump", 6.6], ["go", 9.3], ["wait", 2.2], ["go", 14.2], ["jump", 16.6], ["go", 27.0], ["wait", 0.8],
		["go", 9.4], ["jump", 6.6], ["go", 3.6], ["go", 7.5], ["jump", 9.6], ["go", 29.5]],
	 "naive": [["go", 29.5]]},
	{"name": "Bridge Out", "tip": "The bridge goes home when you step on it. Run, then jump.",
	 "map": [
		"..P..........................D..",
		"##########bbbbbbbb##############",
		"##########^^^^^^^^##############",
		F],
	 "t": [{"stand": "b", "delay": 0.2, "do": [["move", "b", -9, 0, 1.6]]}],
	 "solve": [["run", 15.3], ["jump", 21.0], ["go", 29.5]]},
	# ---- RAGE ROOM (option B, 24 Dec): long route, many traps ----
	{"name": "The Long Way Down", "rage": true, "tip": "Stop before the pillar. On the last floor, don't jump high.",
	 "map": [
		"####################cc##########",
		"####################cc##########",
		"#..............................#",
		"#.P............................#",
		"#................t.............#",
		"#######.#..a..#.###########....#",
		"#######^#^^#^^#^###########....#",
		"###########################....#",
		"#..............................#",
		"#..............................#",
		"#....s.........................#",
		"#...####..#..#..e..#.###########",
		"#...####^^^^^^^^^^^^^###########",
		"#..............................#",
		"#..............................#",
		"#............................D.#",
		"##############z#################",
		"##############^#################"],
	 "g": {"t": "hspike:up", "s": "hspike:up"},
	 "t": [{"stand": "a", "delay": 0.45, "do": [["drop", "a"]]},
		{"if": [14, 2, 15, 4], "air": true, "deaths": 2, "do": [["pop", "t"]]},
		{"if": [19, 2, 19, 4], "do": [["move", "c", 0, 3, 14]]},
		{"if": [19, 2, 19, 4], "delay": 1.3, "do": [["move", "c", 0, -3, 6]]},
		{"stand": "e", "delay": 0.35, "do": [["drop", "e"]]},
		{"if": [6, 8, 7, 10], "do": [["pop", "s"]]},
		{"if": [22, 13, 30, 15], "do": [["door", 2, 15]]},
		{"if": [13, 13, 16, 15], "after": 6, "do": [["drop", "z"]]}],
	 "solve": [["jump", 8.5, 6.2], ["jump", 11.5], ["jump", 14.5], ["jump", 16.2], ["jump", 18.6], ["go", 19.3], ["wait", 2.2],
		["go", 28.5], ["go", 21.5], ["hop", 19.5], ["jump", 16.5, 19.2], ["jump", 13.5, 16.2], ["jump", 10.5, 13.2], ["jump", 7.2, 10.2],
		["jump", 2.5, 6.45], ["wait", 0.6], ["go", 22.4], ["go", 15.6], ["hop", 13.2], ["go", 2.5]],
	 "naive": [["jump", 8.5, 6.2], ["jump", 11.5], ["jump", 14.5], ["jump", 17.5], ["go", 29.5]]},
	{"name": "Saw Sandwich", "tip": "Never stop between the saws.",
	 "map": [
		"..P..........................D..",
		F, F, F],
	 "saws": [{"id": "a", "path": [[7, 14], [11, 14]], "speed": 2.5, "start": true},
		{"id": "b", "path": [[23, 14], [19, 14]], "speed": 3, "start": true},
		{"id": "c", "path": [[15, -2], [15, 14], [15, -2]], "speed": 16, "hidden": true, "loop": false}],
	 "t": [{"if": [13, 6, 13, 14], "do": [["saw", "c"]]}],
	 "solve": [["wait", 0.1], ["dodge", "a", 2.0, 14.0], ["wait", 0.3], ["dodge", "b", 2.0, 26.0], ["go", 29.5]]},
	{"name": "Falling Ceiling", "tip": "Wait for it to drop, then climb over.",
	 "map": [
		"......####aa###bb###cc####......",
		"",
		"..P........................s.D..",
		F, F, F],
	 "g": {"s": "hspike:up"},
	 "t": [{"if": [9, 13, 9, 14], "do": [["move", "a", 0, 2, 10]]},
		{"if": [14, 13, 14, 14], "do": [["move", "b", 0, 2, 10]]},
		{"if": [19, 13, 19, 14], "do": [["move", "c", 0, 2, 10]]},
		{"if": [25, 6, 25, 14], "deaths": 1, "do": [["pop", "s"]]}],
	 "solve": [["go", 9.3], ["wait", 0.4], ["jump", 11.0], ["go", 14.3], ["wait", 0.4], ["jump", 16.0], ["go", 19.3], ["wait", 0.4], ["jump", 21.0], ["run", 26.0], ["jump", 30.0]]},
	{"name": "Tiny Pillars", "tip": "Land on the pillars. All of them.",
	 "map": [
		"..P..........................D..",
		"#########aa#aa#aa#aa#aa#########",
		"#########aa#aa#aa#aa#aa#########",
		"#########aa#aa#aa#aa#aa#########"],
	 "t": [{"if": [7, 6, 7, 14], "do": [["drop", "a"]]}],
	 "solve": [["run", 8.5], ["jump", 11.5], ["jump", 14.5], ["jump", 17.5], ["jump", 20.5], ["jump", 24.5], ["go", 29.5]]},
	{"name": "Hot Potato", "tip": "The door runs twice. Then it gets lazy.",
	 "map": [
		"...........................#####",
		"......................###..#####",
		"..P...........ss....D......#####",
		F, F, F],
	 "g": {"s": "hspike:up"},
	 "t": [{"if": [18, 6, 18, 14], "do": [["door", 5, 14]]},
		{"if": [7, 6, 7, 14], "after": 0, "do": [["door", 29, 11]]},
		{"if": [10, 6, 10, 14], "after": 1, "do": [["pop", "s"]]}],
	 "solve": [["run", 18.2], ["run", 7.3], ["run", 13.4], ["jump", 17.5], ["go", 20.5], ["jump", 23.0], ["run", 24.6], ["jump", 29.5], ["go", 29.5]]},
	{"name": "Fake Spikes", "tip": "Most of these spikes are painted on. Two are not.",
	 "map": [
		"..P.........ffff^^ff.........D..",
		F, F, F],
	 "g": {"f": "fakespike:up"},
	 "solve": [["go", 14.5], ["run", 15.5], ["jump", 19.5], ["go", 29.5]]},
	{"name": "The Gauntlet", "tip": "Bridge, saw, door. Breathe.",
	 "map": [
		"..P..........................D..",
		"######bbbbbb####################",
		"######^^^^^^####################",
		F],
	 "saws": [{"id": "s", "path": [[33, 14], [-2, 14]], "speed": 11, "hidden": true}],
	 "t": [{"stand": "b", "delay": 0.2, "do": [["move", "b", -7, 0, 1.6]]},
		{"if": [15, 6, 15, 14], "do": [["saw", "s"]]},
		{"if": [26, 6, 26, 14], "do": [["door", 21, 14]]}],
	 "solve": [["run", 9.9], ["jump", 13.5], ["run", 19.5], ["jump", 23.5], ["go", 26.5], ["go", 21.5]]},
	# ------------------------------------------------------------------ World 3
	{"name": "Deja Vu", "tip": "Remember level 1? It remembers you too. Step on it, then jump.",
	 "map": [
		".....................hhhhhh.....",
		"",
		"..P..........................D..",
		"#######################aaa######",
		"#######################aaa######",
		"#######################aaa######"],
	 "g": {"h": "hidden"},
	 "t": [{"if": [19, 6, 23, 14], "air": true, "do": [["show", "h"]]},
		{"stand": "a", "delay": 0.3, "do": [["drop", "a"]]}],
	 "solve": [["run", 24.1], ["jump", 28.5], ["go", 29.5]],
	 "naive": [["run", 22.0], ["jump", 27.0], ["go", 29.5]]},
	{"name": "Shrinking Room", "tip": "Climb. Fast. The walls are hungry.",
	 "map": [
		"llll........................rrrr",
		"llll........................rrrr",
		"llll........................rrrr",
		"llll........................rrrr",
		"llll...............D........rrrr",
		"llll..............###.......rrrr",
		"llll........................rrrr",
		"llll...........###..........rrrr",
		"llll........................rrrr",
		"llll........###.............rrrr",
		"llll........................rrrr",
		"llll.....###................rrrr",
		"llll...P....................rrrr",
		F, F, F],
	 "t": [{"start": true, "delay": 1.2, "do": [["move", "l", 12, 0, 1.2], ["move", "r", -12, 0, 1.2]]}],
	 "solve": [["jump", 10.5], ["run", 11.4], ["jump", 13.5], ["run", 14.4], ["jump", 16.5], ["run", 17.4], ["jump", 19.5], ["go", 19.5]]},
	{"name": "Stop! Go!", "tip": "Stop for the first saw. Never stop for the second.",
	 "map": [
		"..P..........................D..",
		"##########.#####################",
		"##########.#####################",
		"##########.#####################"],
	 "saws": [{"id": "a", "path": [[10, -2], [10, 19]], "speed": 18, "hidden": true, "loop": false},
		{"id": "b", "path": [[33, 14], [-2, 14]], "speed": 9, "hidden": true}],
	 "t": [{"if": [6, 6, 6, 14], "do": [["saw", "a"]]}, {"if": [14, 6, 14, 14], "do": [["saw", "b"]]}],
	 "solve": [["go", 8.6], ["wait", 0.8], ["run", 9.6], ["jump", 12.0], ["dodge", "b", 2.2, 26.0], ["go", 29.5]]},
	{"name": "Going Up", "tip": "Ride it, but get off before the top.",
	 "map": [
		".....#####......................",
		".....vvvvv......................",
		"",
		"",
		".............................D..",
		"..........#####ff###############",
		"",
		"",
		"",
		"",
		"",
		"",
		"..P...eee.^^^^^^^^^^^^^^^^^^^^^^",
		F, F, F],
	 "g": {"f": "fake"},
	 "t": [{"stand": "e", "delay": 0.4, "do": [["move", "e", 0, -10, 3]]}],
	 "solve": [["go", 4.0], ["jump", 7.5], ["wait", 2.5], ["jump", 12.0], ["run", 14.6], ["jump", 19.0], ["go", 29.5]]},
	{"name": "Phantom Steps", "tip": "The real stairs are where nothing seems to be.",
	 "map": [
		"..X..........................D..",
		"######....................######",
		"######....................######",
		"######.##..............gg.######",
		"######....................######",
		"######....##........gg....######",
		"######.........P..........######",
		F, F, F],
	 "g": {"g": "ghost"},
	 "solve": [["go", 18.6], ["jump", 20.8], ["jump", 23.8], ["run", 24.7], ["jump", 28.0], ["go", 29.5]],
	 "naive": [["go", 12.5], ["jump", 10.8], ["jump", 7.8], ["run", 7.5], ["jump", 4.0], ["go", 2.5]]},
	{"name": "Leap of Faith", "tip": "Don't jump the spikes. Let the floor throw you.",
	 "map": [
		".............................D..",
		"..................##############",
		"..................##############",
		"..................##############",
		"..................##############",
		"..P...........^^^^##############",
		"#############k##################",
		F, F],
	 "g": {"k": "spring:1700"},
	 "t": [{"if": [19, 6, 22, 9], "do": [["door", 21, 9]]}],
	 "solve": [["run", 13.4], ["hold", 1, 1.0], ["go", 21.5]],
	 "naive": [["run", 12.5], ["jump", 19.0], ["go", 29.5]]},
	{"name": "Vanishing Act", "tip": "Every step disappears. One appears out of nowhere.",
	 "map": [
		"....................ss.......D..",
		"................################",
		".............ddd################",
		"................################",
		"..........ccc...################",
		"................################",
		".......bbb......################",
		"................################",
		"....aaa.........################",
		"..P.............################",
		F, F, F],
	 "g": {"c": "hidden", "s": "hspike:up"},
	 "t": [{"stand": "a", "delay": 0.8, "do": [["hide", "a"]]},
		{"stand": "b", "delay": 0.8, "do": [["hide", "b"]]},
		{"if": [7, 6, 9, 10], "air": true, "do": [["show", "c"]]},
		{"stand": "c", "delay": 0.9, "do": [["hide", "c"]]},
		{"stand": "d", "delay": 0.9, "do": [["hide", "d"]]},
		{"if": [17, 0, 18, 5], "do": [["pop", "s"]]}],
	 "solve": [["jump", 5.0], ["jump", 8.5, 5.6], ["jump", 11.5, 8.6], ["jump", 14.5, 11.6], ["jump", 17.5, 14.6], ["run", 18.9], ["jump", 23.5], ["go", 29.5]]},
	{"name": "The Long Run", "tip": "Pit, pit, spikes, saw. Don't stop.",
	 "map": [
		"ww..............................",
		"ww..............................",
		"ww..............................",
		"ww..............................",
		"ww..............................",
		"ww..P................s........D.",
		"#########..#####..##############",
		"#########^^#####^^##############",
		F],
	 "g": {"s": "hspike:up"},
	 "saws": [{"id": "z", "path": [[33, 14], [-2, 14]], "speed": 8, "hidden": true, "loop": false}],
	 "t": [{"start": true, "delay": 0.6, "do": [["move", "w", 25, 0, 4.6]]},
		{"if": [22, 6, 22, 14], "do": [["saw", "z"]]},
		{"if": [19, 6, 19, 14], "do": [["pop", "s"]]}],
	 "solve": [["run", 8.6], ["jump", 12.0], ["run", 15.6], ["jump", 19.0], ["run", 20.4], ["jump", 24.5], ["dodge", "z", 2.2, 30.5], ["go", 30.5]]},
	{"name": "Invisible Road", "tip": "There's a road. You just can't see it. Mind the hole.",
	 "map": [
		".........ff.......ff............",
		"",
		"..P..........................D..",
		"######gggggggg..gggggggggg######",
		"######^^^^^^^^^^^^^^^^^^^^######",
		F],
	 "g": {"g": "ghost", "f": "fake"},
	 "saws": [{"id": "s", "path": [[8, 14], [12, 14]], "speed": 3, "start": true}],
	 "solve": [["wait", 0.0], ["dodge", "s", 2.0, 13.4], ["run", 13.6], ["jump", 17.5], ["go", 29.5]]},
	{"name": "The Final Door", "tip": "It runs three times. The last time, it goes home.",
	 "map": [
		"...........................#####",
		"...........................#####",
		"...........................#####",
		"...........................#####",
		"..P.................D......#####",
		"######aa################k#######",
		"######aa########################",
		"######aa########################"],
	 "g": {"k": "spring:1650"},
	 "saws": [{"id": "s", "path": [[-2, 14], [33, 14]], "speed": 7, "hidden": true, "loop": false}],
	 "t": [{"if": [4, 6, 4, 14], "do": [["drop", "a"]]},
		{"if": [17, 6, 17, 14], "do": [["door", 30, 9]]},
		{"if": [28, 6, 29, 9], "after": 1, "do": [["door", 2, 14]]},
		{"if": [21, 10, 26, 14], "after": 2, "do": [["saw", "s"]]}],
	 "solve": [["run", 5.6], ["jump", 9.5], ["run", 23.4], ["hold", 1, 1.1], ["go", 28.5], ["run", 27.4], ["jump", 21.0], ["dodge", "s", 2.2, 9.0], ["run", 8.4], ["jump", 4.5], ["go", 2.5]]},
]

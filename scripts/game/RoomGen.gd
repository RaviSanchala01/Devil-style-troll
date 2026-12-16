class_name RoomGen
extends RefCounted
## Endless rooms. Every room after the hand-made ones is built from trap MODULES
## (drop floor, pop-up spikes, head bonk, fake floor, crusher, saw, invisible bridge,
## vanishing step, killer spring) and then PROVEN by the bot before the player sees it:
## the solution must win, sloppy (lagged) inputs must still win most of the time,
## and walking straight to the door must NOT win (so it's a real troll).
##
## Same room number = same room for everybody (seeded), so "I died 40 times on room 87"
## means the same thing to every player.
##
## Hard rooms (room 15, then every 7th: 22, 29, 36 ...) are MULTI-STORY: three floors.
## Ground floor left→right, a spring up, middle floor right→left, a spring up, top floor
## left→right to the door. Falling through a pit drops you a floor (and resets nothing).

const NAMES_A := ["Polite", "Totally Safe", "Honest", "Friendly", "Innocent", "Simple", "Calm", "Normal", "Boring", "Trusty", "Cozy", "Quiet", "Harmless", "Fair", "Gentle"]
const NAMES_B := ["Hallway", "Floor", "Shortcut", "Corridor", "Stroll", "Path", "Bridge", "Room", "Walk", "Passage", "Detour", "Lobby", "Gallery", "Runway", "Alley"]
const HARD_NAMES := ["Tower of Lies", "Three Floors of Nope", "The Trap Hotel", "Stairway to Spikes", "Apartment of Doom", "The Liar's Tower", "Penthouse Panic", "Floor Plan: Pain", "High-Rise Hoax", "The Long Way Up"]
const TIPS := {
	"drop": "If the floor looks tired, jump the bit after it.",
	"pop": "Spikes grow when you get close. Jump early.",
	"bonk": "Jump from the very edge, or bonk your head.",
	"fake": "Some floor is only paint.",
	"crush": "Stop, let the ceiling fall, then climb over it.",
	"saw": "Something is rolling your way. Hop it.",
	"ghost": "The pit has an invisible floor. With a hole.",
	"vanish": "Land on the step and jump right away.",
	"spring": "That floor tile is bouncy. Don't touch it.",
}
const SINGLE_MODULES := ["drop", "pop", "bonk", "fake", "crush", "saw", "ghost", "vanish", "spring"]
const FLOOR_MODULES := ["drop", "pop", "bonk", "fake", "crush", "saw", "ghost", "vanish"]
const WIDTH := {"drop": 6, "pop": 7, "bonk": 8, "fake": 6, "crush": 11, "saw": 9, "ghost": 6, "vanish": 8, "spring": 5}
const MAX_ATTEMPTS := 40

static var _cache: Dictionary = {}


## Live Ops value if the autoload is running (the game), else the default (tools, tests).
static func _cfg(key: String, def: int) -> int:
	var tree := Engine.get_main_loop() as SceneTree
	var lo: Node = tree.root.get_node_or_null("LiveOps") if tree and tree.root else null
	return int(lo.call("get_int", key, def)) if lo else def


static func is_hard(n: int) -> bool:
	var start := _cfg("trickdoor.hardStart", 15)
	var every: int = maxi(2, _cfg("difficulty.hardEvery", 7))
	return n >= start and (n - start) % every == 0


static func room_name(n: int, hard: bool) -> String:
	var r := RandomNumberGenerator.new()
	r.seed = n * 104729 + 17
	if hard:
		return HARD_NAMES[r.randi() % HARD_NAMES.size()]
	return "The %s %s" % [NAMES_A[r.randi() % NAMES_A.size()], NAMES_B[r.randi() % NAMES_B.size()]]


static var _mutex := Mutex.new()
static var _pending: Dictionary = {}


## Returns room n, building it now if no background build has finished it yet.
static func get_room(n: int) -> Dictionary:
	var hard := is_hard(n)
	var key := "%d:%s" % [n, hard]
	while true:
		_mutex.lock()
		if _cache.has(key):
			var lv: Dictionary = _cache[key]
			_mutex.unlock()
			return lv
		var busy := _pending.has(key)
		_mutex.unlock()
		if not busy:
			break
		OS.delay_msec(5)
	var made := make(n, hard)
	_mutex.lock()
	_cache[key] = made
	_mutex.unlock()
	return made


## Builds room n on a worker thread so "Next room" is instant on slower phones.
static func prefetch(n: int) -> void:
	var hard := is_hard(n)
	var key := "%d:%s" % [n, hard]
	_mutex.lock()
	var skip := _cache.has(key) or _pending.has(key)
	if not skip:
		_pending[key] = true
	_mutex.unlock()
	if skip:
		return
	WorkerThreadPool.add_task(func() -> void:
		var lv := make(n, hard)
		_mutex.lock()
		_cache[key] = lv
		_pending.erase(key)
		_mutex.unlock())


## Builds and proves room n. Falls back to an easy proven room if nothing passes.
## (Thread-safe: touches no nodes; `hard` is decided on the main thread.)
static func make(n: int, hard: bool) -> Dictionary:
	for attempt in MAX_ATTEMPTS:
		var lv := _build(n, attempt, hard)
		if validate(lv):
			lv["attempt"] = attempt
			return lv
	var safe := _build(n, 0, false, ["drop", "pop"])
	safe["attempt"] = -1
	return safe


## The bot proof: solution wins, the troll gets a first-timer, sloppy timing still wins.
static func validate(lv: Dictionary) -> bool:
	var limit := 70.0 if lv.get("hard", false) else 40.0
	if not Bot.play(lv, lv["solve"], 99, limit)["won"]:
		return false
	var d := Levels.find_char(lv, "D")
	if Bot.play(lv, [["go", d.x + 0.5]], 0, 25.0)["won"]:
		return false
	var rng := RandomNumberGenerator.new()
	rng.seed = 99
	var wins := 0
	for k in 3:
		if _play_lagged(lv, rng, limit):
			wins += 1
		if k == 1 and wins < 1:
			return false
	return wins >= 2


static func _play_lagged(lv: Dictionary, rng: RandomNumberGenerator, limit: float) -> bool:
	var w := World.new()
	w.setup(lv, 99)
	var b := Bot.new(lv["solve"])
	var hist := []
	var lag := 0
	for i in int(limit * 120):
		b.think(w)
		hist.append([b.dir, b.jump])
		if i % 30 == 0:
			lag = rng.randi_range(0, 2)
		var idx: int = maxi(0, hist.size() - 1 - lag)
		w.step(hist[idx][0], hist[idx][1])
		if w.won or w.dead:
			break
	return w.won


# --- Building ---------------------------------------------------------------------
class Ctx:
	var grid: Array = []          # Array of Array of single-char Strings
	var g := {}
	var t: Array = []
	var saws: Array = []
	var solve: Array = []
	var letters := "abcdefghijklmnopqrstuvwxyz"
	var next := 0
	var rng := RandomNumberGenerator.new()
	var d := 0.0                  # difficulty 0..1
	var used: Array = []

	func _init() -> void:
		for y in World.ROWS:
			var row := []
			for x in World.COLS:
				row.append(".")
			grid.append(row)

	func letter() -> String:
		var l := letters[next]
		next += 1
		return l

	func put(x: int, y: int, ch: String) -> void:
		if x >= 0 and x < World.COLS and y >= 0 and y < World.ROWS:
			grid[y][x] = ch

	func rows() -> Array:
		var out := []
		for r in grid:
			out.append("".join(PackedStringArray(r)))
		return out


static func _build(n: int, attempt: int, hard: bool, only: Array = []) -> Dictionary:
	var c := Ctx.new()
	c.rng.seed = n * 7919 + attempt * 31337 + 1
	c.d = clampf(float(n - 30) / 70.0, 0.0, 1.0)
	if hard:
		_build_tower(c)
	else:
		_build_single(c, only)
	var lv := {"name": room_name(n, hard), "map": c.rows(), "g": c.g, "t": c.t, "saws": c.saws, "solve": c.solve,
		"n": n, "generated": true, "hard": hard, "modules": c.used}
	lv["tip"] = "Three floors, two springs. Take your time." if hard else str(TIPS.get(c.used[0] if not c.used.is_empty() else "drop", ""))
	return lv


static func _pick(c: Ctx, pool: Array, room_left: int) -> String:
	var options := []
	for m in pool:
		if int(WIDTH[m]) <= room_left and not (c.used.size() > 0 and c.used[-1] == m):
			# one saw per room keeps saws from crossing each other's dodges
			if m == "saw" and c.used.has("saw"):
				continue
			if m == "spring" and c.used.has("spring"):
				continue
			options.append(m)
	if options.is_empty():
		return ""
	return options[c.rng.randi() % options.size()]


## One floor, left to right, 2-4 modules, then a plain door or a fake-door-then-door ending.
static func _build_single(c: Ctx, only: Array) -> void:
	for y in [15, 16, 17]:
		for x in World.COLS:
			c.put(x, y, "#")
	c.put(2, 14, "P")
	var e := 4.0
	var last_x := 27
	var ends_with_fake := c.rng.randf() < 0.35 + 0.3 * c.d
	if ends_with_fake:
		last_x = 25
	while true:
		var m := ""
		if not only.is_empty():
			if c.used.size() >= only.size():
				break
			m = only[c.used.size()]
		else:
			m = _pick(c, SINGLE_MODULES, last_x - int(e))
		if m == "":
			break
		_module(c, m, e, 1, 15, [15, 16, 17])
		c.used.append(m)
		e += float(WIDTH[m])
	if ends_with_fake:
		c.put(27, 14, "X")
		c.put(29, 14, "D")
		c.solve.append(["run", 26.3])
		c.solve.append(["jump", 30.0])
		c.solve.append(["go", 29.5])
	else:
		c.put(29, 14, "D")
		c.solve.append(["go", 29.5])


## Multi-story: ground floor (top 15) → spring at col 28 → middle floor (top 10, going left)
## → spring at col 2 → top floor (top 5) → door at col 29.
static func _build_tower(c: Ctx) -> void:
	for y in [15, 16, 17]:
		for x in World.COLS:
			c.put(x, y, "#")
	for x in range(0, 27):
		c.put(x, 10, "#")
	for x in range(4, 32):
		c.put(x, 5, "#")
	c.put(2, 14, "P")
	var up1 := c.letter()
	c.g[up1] = "vspring:1650"
	c.put(28, 15, up1)   # clear of the on-screen JUMP button
	var up2 := c.letter()
	c.g[up2] = "vspring:1650"
	c.put(2, 10, up2)
	# ground floor: left → right (cols 4..25)
	_floor_modules(c, 4.0, 1, 15, [15, 16, 17], 25, 2)
	c.solve.append(["run", 27.8])
	c.solve.append(["hold", -1, 0.9])
	c.solve.append(["go", 25.6])
	# middle floor: right → left (cols 24..5)
	_floor_modules(c, 25.0, -1, 10, [10], 21, 2)
	c.solve.append(["run", 2.2])
	c.solve.append(["hold", 1, 0.9])
	c.solve.append(["go", 6.4])
	# top floor: left → right (cols 6..25), then the door (maybe behind a fake one)
	var fake_end := c.rng.randf() < 0.5
	_floor_modules(c, 6.0, 1, 5, [5], 25 if fake_end else 27, 2)
	if fake_end:
		c.put(27, 4, "X")
		c.put(29, 4, "D")
		c.solve.append(["run", 26.3])
		c.solve.append(["jump", 30.0])
		c.solve.append(["go", 29.5])
	else:
		c.put(29, 4, "D")
		c.solve.append(["go", 29.5])


## Up to `count` modules on one floor. `limit` = last column a module may use.
static func _floor_modules(c: Ctx, e: float, d: int, top: int, slab: Array, limit: int, count: int) -> void:
	for i in count:
		var room_left := (limit - int(e)) if d > 0 else (int(e) - (World.COLS - 1 - limit))
		if d < 0:
			room_left = int(e) - 5
		var m := _pick(c, FLOOR_MODULES, room_left)
		if m == "":
			return
		_module(c, m, e, d, top, slab)
		c.used.append(m)
		e += float(WIDTH[m]) * d


## Stamps module `m` at entry edge `e` (a column boundary) going in direction `d`.
## `top` = floor surface row (player stands on it), `slab` = the floor's rows.
static func _module(c: Ctx, m: String, e: float, d: int, top: int, slab: Array) -> void:
	var col := func(k: int) -> int: return int(e) + k if d > 0 else int(e) - 1 - k
	var px := func(o: float) -> float: return e + o * d
	var prow := top - 1
	var hard_k := c.d
	match m:
		"drop":
			var l := c.letter()
			for k in [2, 3]:
				for r in slab:
					c.put(col.call(k), r, l)
			var z: int = col.call(0)
			c.t.append({"if": [z, top - 4, z, prow], "do": [["drop", l]]})
			c.solve.append(["run", px.call(1.0)])
			c.solve.append(["jump", px.call(6.0)])
		"pop":
			var l := c.letter()
			c.g[l] = "hspike:up"
			for k in [3, 4]:
				c.put(col.call(k), prow, l)
			var z: int = col.call(0)
			c.t.append({"if": [z, top - 4, z, prow], "do": [["pop", l]]})
			c.solve.append(["run", px.call(2.4)])
			c.solve.append(["jump", px.call(7.0)])
		"bonk":
			var l := c.letter()
			c.g[l] = "hidden"
			for k in [3, 4]:
				c.put(col.call(k), prow, "^")
			for k in [1, 2, 3]:
				c.put(col.call(k), top - 3, l)
			var z: int = col.call(1)
			c.t.append({"if": [z, top - 5, z, prow], "air": true, "do": [["show", l]]})
			c.solve.append(["run", px.call(2.55)])
			c.solve.append(["jump", px.call(8.0)])
		"fake":
			var l := c.letter()
			c.g[l] = "fake"
			for k in [2, 3]:
				for r in slab:
					c.put(col.call(k), r, l)
			c.solve.append(["run", px.call(1.6)])
			c.solve.append(["jump", px.call(5.5)])
		"crush":
			var l := c.letter()
			for k in range(2, 8):
				c.put(col.call(k), top - 4, l)
			var z: int = col.call(0)
			c.t.append({"if": [z, top - 4, z, prow], "delay": lerpf(0.15, 0.08, hard_k), "do": [["move", l, 0, 3, 12]]})
			c.solve.append(["go", px.call(0.4)])
			c.solve.append(["wait", 0.6])
			c.solve.append(["jump", px.call(3.0)])
			c.solve.append(["run", px.call(7.6)])
			c.solve.append(["jump", px.call(11.0)])
		"saw":
			var id := "s%d" % c.saws.size()
			var ahead := 33.0 if d > 0 else -2.0
			var behind := -2.0 if d > 0 else 33.0
			c.saws.append({"id": id, "path": [[ahead, prow], [behind, prow]], "speed": lerpf(8.0, 11.0, hard_k), "hidden": true, "loop": false})
			var z: int = col.call(0)
			c.t.append({"if": [z, top - 4, z, prow], "do": [["saw", id]]})
			c.solve.append(["dodge", id, 2.2, px.call(9.0)])
		"ghost":
			var l := c.letter()
			c.g[l] = "ghost"
			var f := c.letter()
			c.g[f] = "fake"
			for k in [1, 2, 3, 4]:
				for r in slab:
					c.put(col.call(k), r, ".")
				if k != 3:
					c.put(col.call(k), slab[0], l)
			for k in [2, 3]:
				c.put(col.call(k), top - 3, f)
			c.solve.append(["run", px.call(2.6)])
			c.solve.append(["jump", px.call(5.6)])
		"vanish":
			var l := c.letter()
			for k in range(1, 7):
				for r in slab:
					c.put(col.call(k), r, ".")
			for k in [3, 4]:
				c.put(col.call(k), prow, l)
			c.t.append({"stand": l, "delay": lerpf(0.5, 0.32, hard_k), "do": [["hide", l]]})
			c.solve.append(["run", px.call(0.6)])
			c.solve.append(["jump", px.call(3.6)])
			c.solve.append(["jump", px.call(8.0)])
		"spring":
			var l := c.letter()
			c.g[l] = "spring:1700"
			c.put(col.call(2), top, l)
			for k in [1, 2, 3]:
				c.put(col.call(k), 7, "#")
				c.put(col.call(k), 8, "v")
			c.solve.append(["run", px.call(1.3)])
			c.solve.append(["jump", px.call(4.6)])

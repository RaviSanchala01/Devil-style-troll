class_name Bot
extends RefCounted
## Plays a level from its "solve" script, to prove every room can be beaten (self-test)
## and to power the "watch the solution" hint. Steps use tile units (player centre x):
##   ["go", x]        walk to x and stop
##   ["run", x]       keep running until x is passed (keeps speed for the next step)
##   ["jump", x]      jump (waits for the ground first), steer toward x, step ends on landing
##   ["jump", x, from] same, but first walk on to the take-off point `from`
##   ["hop", x]       small jump (button tapped), steer toward x
##   ["wait", s]      stand still for s seconds
##   ["hold", dir, s] hold left/right for s seconds
##   ["jumpd", dir, s] jump while holding dir for s seconds, then let go; ends on landing
##   ["dodge", saw_id, dist, x] run to x, jumping whenever that saw is within dist ahead

var steps: Array = []
var i := 0
var _t := 0.0
var _phase := 0
var dir := 0
var jump := false


func _init(script_steps: Array = []) -> void:
	steps = script_steps


func done() -> bool:
	return i >= steps.size()


## Decides this tick's input for world `w`; call before w.step(bot.dir, bot.jump).
func think(w: World) -> void:
	var guard := 0
	while i < steps.size() and guard < 8:
		guard += 1
		if _tick(w, steps[i]):
			i += 1
			_t = 0.0
			_phase = 0
		else:
			return
	dir = 0
	jump = false


func _toward(cx: float, x: float) -> int:
	if absf(x - cx) < 0.05:
		return 0
	return 1 if x > cx else -1


## Returns true when the step is finished.
func _tick(w: World, st: Array) -> bool:
	var cx := w.center_tiles().x
	_t += World.DT
	match str(st[0]):
		"go":
			var x := float(st[1])
			jump = false
			var rem := x - cx
			var speed := absf(w.vel.x) / World.T
			var brake := speed * speed / (2.0 * World.DECEL / World.T) + 0.02
			if absf(rem) > brake:
				dir = 1 if rem > 0.0 else -1
				return false
			dir = 0
			return w.on_ground and absf(w.vel.x) < 1.0
		"run":
			var x := float(st[1])
			jump = false
			if _phase == 0:
				_phase = 1 if x > cx else -1
			dir = _phase
			return (cx >= x) if _phase > 0 else (cx <= x)
		"jump", "hop":
			var x := float(st[1])
			if _phase == 0:
				jump = false
				if w.on_ground:
					if st.size() > 2:
						# run-up: get to the take-off point first
						var fx := float(st[2])
						var d0 := _toward(cx, x)
						if (fx - cx) * d0 > 0.05:
							dir = d0
							return false
					_phase = 1
					_t = 0.0
					jump = true
					dir = _toward(cx, x)
				return false
			jump = _t < (0.4 if st[0] == "jump" else 0.02)
			var d := _toward(cx, x)
			var speed := absf(w.vel.x) / World.T
			var lead := speed * speed / (2.0 * World.AIR_ACCEL / World.T)
			if absf(x - cx) <= lead + 0.02:
				d = 0
			dir = d
			if _phase == 1 and not w.on_ground:
				_phase = 2
			return _phase == 2 and w.on_ground
		"dodge":
			var x := float(st[3])
			if _phase == 0:
				_phase = 1 if x > cx else -1
			dir = _phase
			jump = false
			for sw in w.saws:
				if sw["id"] == st[1] and (sw["active"] or not sw["hidden"]):
					var dx: float = ((sw["pos"] as Vector2).x / World.T - cx) * dir
					if dx > 0.0 and dx < float(st[2]) and w.on_ground:
						jump = true
			if w.vel.y < 0.0 and not w.on_ground:
				jump = true
			return (cx >= x) if dir > 0 else (cx <= x)
		"wait":
			dir = 0
			jump = false
			return _t >= float(st[1])
		"hold":
			dir = int(st[1])
			jump = false
			return _t >= float(st[2])
		"jumpd":
			if _phase == 0:
				dir = 0
				jump = false
				if w.on_ground:
					_phase = 1
					_t = 0.0
					jump = true
				return false
			jump = _t < 0.4
			dir = int(st[1]) if _t < float(st[2]) else 0
			if _phase == 1 and not w.on_ground:
				_phase = 2
			return _phase == 2 and w.on_ground
	return true


## Runs a level headless. Returns {"won", "dead", "cause", "time", "x", "y"}.
static func play(lv: Dictionary, script_steps: Array, deaths: int = 99, max_time: float = 40.0) -> Dictionary:
	var w := World.new()
	w.setup(lv, deaths)
	var b := Bot.new(script_steps)
	var n := int(max_time / World.DT)
	for k in n:
		b.think(w)
		w.step(b.dir, b.jump)
		if w.won or w.dead:
			break
	var c := w.center_tiles()
	return {"won": w.won, "dead": w.dead, "cause": w.death_cause, "time": w.time, "x": snappedf(c.x, 0.01), "y": snappedf(c.y, 0.01), "step": b.i}

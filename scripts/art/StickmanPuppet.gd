class_name StickmanPuppet
extends Node2D
## Big, high-visibility cartoon stickman drawn procedurally (no sprites). ~68 px tall at scale 1.
## Feet are at (0, 0). Every body part is drawn twice: a 9 px ink outline (#1D1E2C) and a 5 px
## white core (#FFFFFF) with round caps, so it reads on amber walls AND dark terrain.
##
## Face: big black oval eyes with a white glint that tracks where he's going, random blinks,
## squint while running, O_O + sweat drop when falling fast or dying, X_X on the broken head.
## Animation: idle breathing + hand sway, 18x run cycle leaning 14° with dust puffs, \o/ jump with
## tucked legs, flailing fall, heavy squash (1.35, 0.65) on landing.
## die(): O_O, then 6 pieces (head, torso, 2 arms, 2 legs) burst out and TUMBLE ON THE TERRAIN
## (pass `solid_at` = func(global_point) -> bool), then fade.
##
## Use it two ways:
##  1. Child of a CharacterBody2D: it reads velocity / is_on_floor() by itself (auto_drive).
##  2. Driven by code (Trick Door's WorldView): call drive(velocity, on_floor, delta) each frame.

signal shattered

const INK := Color("#1D1E2C")
const WHITE := Color("#FFFFFF")
const OUTLINE_W := 9.0
const CORE_W := 5.0
const HEAD_R := 13.0        # 26 px head
const HEAD_RING := 5.0      # 5 px outline
const TORSO := 22.0
const ARM := 18.0           # upper 9 + fore 9
const LEG := 20.0           # thigh 10 + shin 10
const FOOT := 5.0
const LEAN := deg_to_rad(14.0)

@export var skin_id := "blob"
@export var max_speed := 330.0
@export var auto_drive := true
@export var piece_lifetime := 1.4

var vel := Vector2.ZERO
var on_floor := true
var look_dir := 1
var dead := false
var squash := Vector2.ONE
var solid_at: Callable = Callable()       # func(global_point: Vector2) -> bool, for tumbling pieces

var _t := 0.0
var _blink_in := 3.5
var _blink := 0.0
var _eyes := "open"
var _shattered := false
var _was_floor := true
var _puffs: Array = []                     # {gp, life, max, r, smoke}
var _puff_timer := 0.0
var _tw: Tween


func _ready() -> void:
	_blink_in = randf_range(3.0, 4.0)


func _process(delta: float) -> void:
	_t += delta
	var body := get_parent() as CharacterBody2D
	if auto_drive and body != null and not dead:
		drive(body.velocity, body.is_on_floor(), delta)
	_blink_in -= delta
	if _blink_in <= 0.0:
		_blink = 0.12
		_blink_in = randf_range(3.0, 4.0)
	_blink = maxf(0.0, _blink - delta)
	if not dead and on_floor and absf(vel.x) > max_speed * 0.4:
		_puff_timer -= delta
		if _puff_timer <= 0.0:
			_puff_timer = 0.06
			_puffs.append({"gp": to_global(Vector2(-look_dir * 6.0, -2.0)), "life": 0.32, "max": 0.32, "r": randf_range(3.5, 5.5), "smoke": false})
	for p in _puffs:
		p["life"] = float(p["life"]) - delta
	_puffs = _puffs.filter(func(p: Dictionary) -> bool: return float(p["life"]) > 0.0)
	queue_redraw()


func drive(velocity: Vector2, grounded: bool, _delta: float) -> void:
	vel = velocity
	if absf(velocity.x) > 10.0:
		look_dir = 1 if velocity.x > 0.0 else -1
	if grounded and not _was_floor:
		landed()
	elif not grounded and _was_floor and velocity.y < -50.0:
		jumped()
	on_floor = grounded
	_was_floor = grounded


func landed() -> void:
	_squash_to(Vector2(1.35, 0.65), 0.22)


func jumped() -> void:
	_squash_to(Vector2(0.78, 1.25), 0.18)


func _squash_to(s: Vector2, dur: float) -> void:
	if _tw and _tw.is_valid():
		_tw.kill()
	squash = s
	_tw = create_tween()
	_tw.tween_property(self, "squash", Vector2.ONE, dur).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func die(into: Node = null) -> void:
	if dead:
		return
	dead = true
	_eyes = "wide"
	queue_redraw()
	var host := into
	if host == null:
		host = get_parent().get_parent() if get_parent() is CharacterBody2D else get_parent()
	get_tree().create_timer(0.06).timeout.connect(func() -> void:
		if dead and not _shattered and is_inside_tree():
			_shatter(host))


## Back to life. `smoke` adds a little respawn puff.
func revive(smoke: bool = false) -> void:
	dead = false
	_shattered = false
	_eyes = "open"
	squash = Vector2.ONE
	visible = true
	if smoke and is_inside_tree():
		for i in 9:
			var a := TAU * i / 9.0
			_puffs.append({"gp": to_global(Vector2(cos(a) * 16.0, -30.0 + sin(a) * 20.0)), "life": 0.45, "max": 0.45, "r": randf_range(7.0, 11.0), "smoke": true})
		_squash_to(Vector2(1.3, 0.7), 0.25)
	queue_redraw()


# --- Pose -----------------------------------------------------------------------
static func _dir(a: float, d: float) -> Vector2:
	return Vector2(sin(a) * d, cos(a))


## All joints for the current motion. Limb angles: 0 = straight down, + = toward facing.
static func make_pose(t: float, v: Vector2, grounded: bool, d: float, max_speed: float, is_dead: bool) -> Dictionary:
	var run := clampf(absf(v.x) / max_speed, 0.0, 1.0) if grounded else 0.0
	var bob := 0.0
	var lean := 0.0
	var thigh := [0.28, -0.28]
	var knee := [0.1, 0.1]
	var upper := [0.45, -0.45]
	var elbow := [0.4, -0.4]
	var mood := "idle"
	if is_dead:
		mood = "dead"
	elif grounded and run > 0.15:
		mood = "run"
		var ph := t * 18.0
		bob = -absf(sin(ph)) * 3.0 * run
		lean = LEAN * run
		for i in 2:
			var s := sin(ph + i * PI)
			thigh[i] = s * 0.95 * run
			knee[i] = (0.2 + maxf(0.0, cos(ph + i * PI)) * 1.25) * run
			upper[i] = -s * 1.15 * run
			elbow[i] = 1.1
	elif grounded:
		bob = sin(t * 3.0) * 2.0
		var sway := sin(t * 2.2) * 0.1
		upper = [0.45 + sway, -0.45 + sway]
	elif v.y < 0.0:
		mood = "up"
		thigh = [1.15, -0.45]
		knee = [1.7, 0.8]
		upper = [2.05, -2.05]
		elbow = [-0.45, 0.45]
	else:
		var k := clampf(v.y / 900.0, 0.0, 1.0)
		mood = "panic" if k > 0.6 else "up"
		for i in 2:
			var sg := 1.0 if i == 0 else -1.0
			upper[i] = sg * (1.7 + sin(t * 28.0 + i * 2.0) * 0.6 * k)
			elbow[i] = sin(t * 30.0 + i) * 0.7 * k
			thigh[i] = sg * (0.3 + 0.35 * k) + sin(t * 24.0 + i * 1.5) * 0.3 * k
			knee[i] = 0.4
	var hip := Vector2(0.0, -LEG + bob)
	var up := Vector2(sin(lean) * d, -cos(lean))
	var neck := hip + up * TORSO
	var shoulder := hip + up * (TORSO - 3.0)
	var head := neck + up * (HEAD_R + 2.0) + Vector2(d * 2.5 * run, 0.0)
	var p := {"hip": hip, "neck": neck, "head": head, "shoulder": shoulder, "mood": mood, "run": run}
	for i in 2:
		var kn: Vector2 = hip + _dir(thigh[i], d) * (LEG / 2.0)
		var ankle: Vector2 = kn + _dir(float(thigh[i]) - float(knee[i]), d) * (LEG / 2.0)
		p["knee%d" % i] = kn
		p["foot%d" % i] = ankle
		p["toe%d" % i] = ankle + Vector2(d * FOOT, 0.0)
		var el: Vector2 = shoulder + _dir(float(upper[i]) + lean, d) * (ARM / 2.0)
		p["elbow%d" % i] = el
		p["hand%d" % i] = el + _dir(float(upper[i]) + lean + float(elbow[i]), d) * (ARM / 2.0)
	return p


# --- Drawing ---------------------------------------------------------------------
static func _cap(ci: CanvasItem, a: Vector2, b: Vector2, w: float, c: Color) -> void:
	ci.draw_line(a, b, c, w, true)
	ci.draw_circle(a, w / 2.0, c)
	ci.draw_circle(b, w / 2.0, c)


static func _ellipse(ci: CanvasItem, c: Vector2, rx: float, ry: float, col: Color) -> void:
	var pts := PackedVector2Array()
	for i in 16:
		var a := TAU * i / 16.0
		pts.append(c + Vector2(cos(a) * rx, sin(a) * ry))
	ci.draw_colored_polygon(pts, col)


static func head_fill(skin: String) -> Color:
	var sk: Dictionary = GameManager.SKINS.get(skin, GameManager.SKINS["blob"])
	return Color(sk["body"]).lerp(WHITE, 0.35)


static func _segments() -> Array:
	var segs := [["hip", "neck"]]
	for i in 2:
		segs.append(["hip", "knee%d" % i])
		segs.append(["knee%d" % i, "foot%d" % i])
		segs.append(["foot%d" % i, "toe%d" % i])
		segs.append(["shoulder", "elbow%d" % i])
		segs.append(["elbow%d" % i, "hand%d" % i])
	return segs


## Draws the whole stickman. o = feet position, s = scale (squash × size).
static func draw_figure(ci: CanvasItem, pose: Dictionary, o: Vector2, s: Vector2, skin: String, d: float, eyes: String, alpha: float = 1.0, t: float = 0.0) -> void:
	var ink := Color(INK, alpha)
	var white := Color(WHITE, alpha)
	var k := (s.x + s.y) / 2.0
	var P := func(key: String) -> Vector2: return o + (pose[key] as Vector2) * s
	var segs := _segments()
	for sg in segs:
		_cap(ci, P.call(sg[0]), P.call(sg[1]), OUTLINE_W * k, ink)
	var hc: Vector2 = P.call("head")
	_cap(ci, P.call("neck"), hc, OUTLINE_W * k, ink)
	ci.draw_circle(hc, (HEAD_R + HEAD_RING) * k, ink)
	_accessory(ci, hc, k, skin, d, alpha, true)
	for sg in segs:
		_cap(ci, P.call(sg[0]), P.call(sg[1]), CORE_W * k, white)
	ci.draw_circle(hc, HEAD_R * k, Color(head_fill(skin), alpha))
	_accessory(ci, hc, k, skin, d, alpha, false)
	var mood: String = pose.get("mood", "idle")
	if eyes == "open":
		if mood == "panic":
			eyes = "wide"
		elif mood == "run":
			eyes = "squint"
	draw_face(ci, hc, k, d, eyes, mood, ink, alpha, t)


static func draw_face(ci: CanvasItem, hc: Vector2, k: float, d: float, eyes: String, mood: String, ink: Color, alpha: float, t: float) -> void:
	var look := Vector2(d * 2.0, 0.0)
	for i in 2:
		var e := hc + (Vector2(d * 3.0 + (i * 2 - 1) * 5.0, -2.5) + look * 0.5) * k
		match eyes:
			"x":
				var r := 3.2 * k
				ci.draw_line(e + Vector2(-r, -r), e + Vector2(r, r), ink, 2.4 * k, true)
				ci.draw_line(e + Vector2(-r, r), e + Vector2(r, -r), ink, 2.4 * k, true)
			"wide":
				ci.draw_circle(e, 4.6 * k, ink)
				ci.draw_circle(e, 3.4 * k, Color(1, 1, 1, alpha))
				ci.draw_circle(e + look * 0.4 * k, 1.6 * k, ink)
			"blink":
				ci.draw_line(e + Vector2(-2.6, 0) * k, e + Vector2(2.6, 0) * k, ink, 2.0 * k, true)
			"squint":
				_ellipse(ci, e, 2.6 * k, 1.6 * k, ink)
				ci.draw_line(e + Vector2(-3.4, -3.4) * k, e + Vector2(3.4, -2.4) * k, ink, 1.8 * k, true)
			_:
				_ellipse(ci, e, 2.6 * k, 4.0 * k, ink)
				ci.draw_circle(e + (Vector2(-0.8, -1.4) + look * 0.45) * k, 1.0 * k, Color(1, 1, 1, alpha))
	# mouth
	var m := hc + Vector2(d * 3.5, 6.5) * k
	match eyes:
		"wide", "x":
			_ellipse(ci, m, 2.6 * k, 3.2 * k, ink)
			_ellipse(ci, m + Vector2(0, 1.2) * k, 1.6 * k, 1.4 * k, Color(0.93, 0.35, 0.3, alpha))
		"squint":
			ci.draw_line(m + Vector2(-3.0, 0) * k, m + Vector2(3.0, 0.5) * k, ink, 2.0 * k, true)
		_:
			ci.draw_arc(m + Vector2(0, -2.0) * k, 3.2 * k, 0.35, PI - 0.35, 8, ink, 2.0 * k, true)
	if eyes == "wide" or mood == "panic":
		# sweat drop, like the logo
		var sd := hc + Vector2(-d * 13.0, -12.0 + fmod(t * 20.0, 6.0)) * k
		ci.draw_colored_polygon(PackedVector2Array([sd + Vector2(0, -4.5) * k, sd + Vector2(-3.0, 1.5) * k, sd + Vector2(3.0, 1.5) * k]), ink)
		ci.draw_circle(sd + Vector2(0, 1.5) * k, 3.2 * k, ink)
		ci.draw_circle(sd + Vector2(0, 1.5) * k, 2.0 * k, Color(1, 1, 1, alpha))


static func _accessory(ci: CanvasItem, hc: Vector2, k: float, skin: String, d: float, alpha: float, outline: bool) -> void:
	var sk: Dictionary = GameManager.SKINS.get(skin, GameManager.SKINS["blob"])
	var acc := Color(sk["accent"], alpha)
	var col := Color(INK, alpha) if outline else acc
	var grow := 2.4 * k if outline else 0.0
	var top := hc + Vector2(0, -HEAD_R * k)
	match str(sk["style"]):
		"horns":
			for sx in [-1.0, 1.0]:
				var b := hc + Vector2(sx * 7.0, -9.0) * k
				ci.draw_colored_polygon(PackedVector2Array([b + Vector2(-4.5 * k - grow, 2), b + Vector2(sx * 4.5 * k, -12.0 * k - grow), b + Vector2(4.5 * k + grow, 2)]), col)
		"ears":
			for sx in [-1.0, 1.0]:
				var b := hc + Vector2(sx * 7.5, -9.0) * k
				ci.draw_colored_polygon(PackedVector2Array([b + Vector2(-5.0 * k - grow, 2), b + Vector2(sx * 2.0 * k, -10.0 * k - grow), b + Vector2(5.0 * k + grow, 2)]), col if outline else Color(head_fill(skin), alpha))
		"crown":
			var w := 10.0 * k + grow
			ci.draw_colored_polygon(PackedVector2Array([top + Vector2(-w, 3), top + Vector2(-w, -9 * k - grow), top + Vector2(-w / 2, -3 * k), top + Vector2(0, -12 * k - grow), top + Vector2(w / 2, -3 * k), top + Vector2(w, -9 * k - grow), top + Vector2(w, 3)]), col)
		"antenna":
			ci.draw_line(top, top + Vector2(0, -10 * k), col, (3.0 * k + grow), true)
			ci.draw_circle(top + Vector2(0, -11 * k), 3.2 * k + grow / 2.0, col)
		"band":
			if not outline:
				ci.draw_rect(Rect2(hc + Vector2(-HEAD_R, -8.0) * k, Vector2(HEAD_R * 2.0, 3.8) * k), acc)
				var tail := hc + Vector2(-d * HEAD_R, -6.5) * k
				ci.draw_line(tail, tail + Vector2(-d * 10.0, 6.0) * k, acc, 3.2 * k, true)
		"frog":
			for sx in [-1.0, 1.0]:
				ci.draw_circle(hc + Vector2(sx * 6.5, -11.0) * k, 4.6 * k + grow / 2.0, col if outline else Color(head_fill(skin), alpha))


## Menu/icon helper: idle pose, feet on `foot`.
static func paint_idle(ci: CanvasItem, foot: Vector2, s: Vector2, skin: String, facing: int, t: float, alpha: float = 1.0) -> void:
	var pose := make_pose(t, Vector2.ZERO, true, float(facing), 330.0, false)
	draw_figure(ci, pose, foot, s, skin, float(facing), "open", alpha, t)


func _draw() -> void:
	for p in _puffs:
		var a := clampf(float(p["life"]) / float(p["max"]), 0.0, 1.0)
		var r: float = float(p["r"]) * (1.8 - a * 0.8)
		var lp := to_local(p["gp"])
		var smoke: bool = p["smoke"]
		draw_circle(lp, r + 1.5, Color(INK, (0.25 if smoke else 0.35) * a))
		draw_circle(lp, r, Color(0.92, 0.92, 0.95, 0.9 * a) if smoke else Color(1, 1, 1, 0.9 * a))
	if _shattered:
		return
	var eyes := _eyes
	if eyes == "open" and _blink > 0.0:
		eyes = "blink"
	var pose := make_pose(_t, vel, on_floor, float(look_dir), max_speed, dead)
	draw_figure(self, pose, Vector2.ZERO, squash, skin_id, float(look_dir), eyes, 1.0, _t)


# --- Shatter: 6 pieces that tumble on the terrain ------------------------------------
func _shatter(host: Node) -> void:
	_shattered = true
	queue_redraw()
	if host == null or not is_instance_valid(host):
		shattered.emit()
		return
	var pose := make_pose(_t, Vector2.ZERO, true, float(look_dir), max_speed, true)
	var g := func(key: String) -> Vector2: return to_global((pose[key] as Vector2) * squash)
	var sc := global_scale.x
	var hip_g: Vector2 = g.call("hip")
	var parts := [
		{"pts": [g.call("head")], "head": true, "r": HEAD_R + HEAD_RING},
		{"pts": [g.call("hip"), g.call("neck")], "r": 6.0},
		{"pts": [g.call("shoulder"), g.call("elbow0"), g.call("hand0")], "r": 5.0},
		{"pts": [g.call("shoulder"), g.call("elbow1"), g.call("hand1")], "r": 5.0},
		{"pts": [g.call("hip"), g.call("knee0"), g.call("foot0"), g.call("toe0")], "r": 5.0},
		{"pts": [g.call("hip"), g.call("knee1"), g.call("foot1"), g.call("toe1")], "r": 5.0},
	]
	for part in parts:
		var pts: Array = part["pts"]
		var c := Vector2.ZERO
		for q in pts:
			c += q
		c /= pts.size()
		var piece := _Piece.new()
		piece.is_head = part.get("head", false)
		piece.k = sc
		piece.skin = skin_id
		piece.facing = float(look_dir)
		piece.life = piece_lifetime
		piece.radius = float(part["r"]) * sc
		piece.solid_at = solid_at
		for q in pts:
			piece.pts.append((q - c) / sc)
		host.add_child(piece)
		piece.global_position = c
		var away := (c - hip_g).normalized() if c.distance_to(hip_g) > 0.5 else Vector2.UP
		piece.vel = (away * randf_range(160.0, 340.0) + Vector2(randf_range(-280.0, 280.0), randf_range(-900.0, -520.0))) * sc
		piece.spin = randf_range(-16.0, 16.0)
		piece.gravity = 2600.0 * sc
	shattered.emit()


## One body piece: kinematic, bounces and rolls on whatever `solid_at` says is solid.
class _Piece extends Node2D:
	var pts: Array = []
	var is_head := false
	var k := 1.0
	var skin := "blob"
	var facing := 1.0
	var life := 1.4
	var radius := 6.0
	var vel := Vector2.ZERO
	var spin := 0.0
	var gravity := 2600.0
	var solid_at: Callable = Callable()
	var _age := 0.0

	func _hit(p: Vector2) -> bool:
		return solid_at.is_valid() and bool(solid_at.call(p))

	func _process(delta: float) -> void:
		_age += delta
		if _age >= life:
			queue_free()
			return
		vel.y += gravity * delta
		var nx := global_position + Vector2(vel.x * delta, 0.0)
		if _hit(nx + Vector2(signf(vel.x) * radius, 0.0)):
			vel.x *= -0.45
			spin *= -0.6
		else:
			global_position = nx
		var ny := global_position + Vector2(0.0, vel.y * delta)
		if _hit(ny + Vector2(0.0, signf(vel.y) * radius)):
			if vel.y > 0.0:
				vel.y *= -0.38
				vel.x *= 0.72
				spin = vel.x / maxf(radius, 1.0)   # roll along the floor
				if absf(vel.y) < 90.0 * k:
					vel.y = 0.0
			else:
				vel.y = 0.0
		else:
			global_position = ny
		rotation += spin * delta
		queue_redraw()

	func _draw() -> void:
		var a := clampf((life - _age) / 0.4, 0.0, 1.0)
		var ink := Color(StickmanPuppet.INK, a)
		var white := Color(StickmanPuppet.WHITE, a)
		if is_head:
			draw_circle(Vector2.ZERO, (StickmanPuppet.HEAD_R + StickmanPuppet.HEAD_RING) * k, ink)
			draw_circle(Vector2.ZERO, StickmanPuppet.HEAD_R * k, Color(StickmanPuppet.head_fill(skin), a))
			StickmanPuppet.draw_face(self, Vector2.ZERO, k, facing, "x", "dead", ink, a, _age)
			return
		for i in pts.size() - 1:
			StickmanPuppet._cap(self, pts[i] * k, pts[i + 1] * k, StickmanPuppet.OUTLINE_W * k, ink)
		for i in pts.size() - 1:
			StickmanPuppet._cap(self, pts[i] * k, pts[i + 1] * k, StickmanPuppet.CORE_W * k, white)

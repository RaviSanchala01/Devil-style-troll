class_name StickmanVisuals
extends Node2D
## Bold, high-visibility cartoon stickman drawn procedurally (no sprites).
## Feet are at (0, 0); the figure is about 44 px tall at scale 1.
##
## Every part is drawn twice: a 10 px Ink Black stroke, then a 5 px off-white stroke on top,
## with round caps, so it reads on bright amber walls AND dark brown platforms.
##
## Two ways to use it:
##  1. Child of a CharacterBody2D: it reads the parent's velocity / is_on_floor() by itself.
##     Call die() from your player when it dies, revive() when it respawns.
##  2. Driven by code (Trick Door's WorldView): call drive(velocity, on_floor, delta) every frame.
##
## die() → eyes go O_O, then the stickman shatters into 6 RigidBody2D pieces
## (head, torso, 2 arms, 2 legs) that fly apart, spin and fade.

signal shattered

const INK := Color("#1D1E2C")
const WHITE := Color("#FFFFFF")
const OUTLINE_W := 10.0
const FILL_W := 5.0
const HEAD_R := 9.0          # 18 px white head
const HEAD_RING := 3.0       # 3 px black ring
const TORSO := 12.0
const ARM := 11.0
const LEG := 13.0
const LEAN := deg_to_rad(14.0)

@export var skin_id := "blob"            ## Trick Door skin id (accessory + head tint)
@export var max_speed := 330.0           ## speed (px/s) at which the run cycle is at full stride
@export var auto_drive := true           ## read a CharacterBody2D parent automatically
@export var piece_lifetime := 1.1        ## seconds the shattered pieces live

var vel := Vector2.ZERO
var on_floor := true
var look_dir := 1
var dead := false
var squash := Vector2.ONE                 # animated by tweens (land / jump)

var _t := 0.0
var _blink_in := 3.5
var _blink := 0.0
var _eyes := "open"                       # open · wide (O_O) · x (X_X)
var _shattered := false
var _was_floor := true
var _puffs: Array = []                    # {gp: global pos, life, r}
var _puff_timer := 0.0
var _tw: Tween


func _ready() -> void:
	_blink_in = randf_range(3.0, 4.0)


func _process(delta: float) -> void:
	_t += delta
	var body := get_parent() as CharacterBody2D
	if auto_drive and body != null and not dead:
		drive(body.velocity, body.is_on_floor(), 0.0)
	# blink every 3-4 s
	_blink_in -= delta
	if _blink_in <= 0.0:
		_blink = 0.12
		_blink_in = randf_range(3.0, 4.0)
	_blink = maxf(0.0, _blink - delta)
	# dust puffs while running
	if not dead and on_floor and absf(vel.x) > max_speed * 0.4:
		_puff_timer -= delta
		if _puff_timer <= 0.0:
			_puff_timer = 0.07
			_puffs.append({"gp": to_global(Vector2(-look_dir * 4.0, -1.0)), "life": 0.3, "r": randf_range(2.5, 4.0)})
	for p in _puffs:
		p["life"] = float(p["life"]) - delta
	_puffs = _puffs.filter(func(p: Dictionary) -> bool: return float(p["life"]) > 0.0)
	queue_redraw()


## Feed the current motion. Detects take-off and landing for squash & stretch.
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
	_squash_to(Vector2(1.3, 0.7))


func jumped() -> void:
	_squash_to(Vector2(0.8, 1.22))


func _squash_to(s: Vector2) -> void:
	if _tw and _tw.is_valid():
		_tw.kill()
	squash = s
	_tw = create_tween()
	_tw.tween_property(self, "squash", Vector2.ONE, 0.18).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


## Eyes pop wide (O_O), then the stickman shatters. `into` = node that receives the pieces
## (default: the level, i.e. the CharacterBody2D's parent, or this node's parent).
func die(into: Node = null) -> void:
	if dead:
		return
	dead = true
	_eyes = "wide"
	queue_redraw()
	var host := into
	if host == null:
		host = get_parent().get_parent() if get_parent() is CharacterBody2D else get_parent()
	get_tree().create_timer(0.07).timeout.connect(func() -> void:
		if dead and not _shattered and is_inside_tree():
			_shatter(host))


func revive() -> void:
	dead = false
	_shattered = false
	_eyes = "open"
	squash = Vector2.ONE
	visible = true
	queue_redraw()


# --- Pose -----------------------------------------------------------------------
## Limb angles are measured from straight down; positive = toward the facing direction.
static func _dir(a: float, d: float) -> Vector2:
	return Vector2(sin(a) * d, cos(a))


## Builds every joint for the current motion state.
static func make_pose(t: float, v: Vector2, grounded: bool, d: float, max_speed: float, is_dead: bool) -> Dictionary:
	var run := clampf(absf(v.x) / max_speed, 0.0, 1.0) if grounded else 0.0
	var bob := 0.0
	var lean := 0.0
	var thigh := [0.3, -0.3]
	var knee := [0.08, 0.08]
	var upper := [0.5, -0.5]
	var elbow := [0.35, -0.35]
	if is_dead:
		pass
	elif grounded and run > 0.15:
		# run cycle: exaggerated stride, opposite arm swing, lean into the motion
		var ph := t * 18.0
		bob = -absf(sin(ph)) * 2.0 * run
		lean = LEAN * run
		for i in 2:
			var s := sin(ph + i * PI)
			thigh[i] = s * 0.9 * run
			knee[i] = (0.2 + maxf(0.0, cos(ph + i * PI)) * 1.2) * run
			upper[i] = -s * 1.1 * run
			elbow[i] = 1.0
	elif grounded:
		# idle: breathing bob + subtle arm sway
		bob = sin(t * 3.0) * 1.2
		var sway := sin(t * 2.2) * 0.08
		upper = [0.5 + sway, -0.5 + sway]
	elif v.y < 0.0:
		# rising: legs tuck, arms up \o/
		# (side view: raised forearms point outward so they clear the big head)
		thigh = [1.1, -0.5]
		knee = [1.6, 0.7]
		upper = [1.95, -1.95]
		elbow = [-0.5, 0.5]
	else:
		# falling: flail harder the faster we fall
		var k := clampf(v.y / 900.0, 0.0, 1.0)
		for i in 2:
			var sg := 1.0 if i == 0 else -1.0
			upper[i] = sg * (1.7 + sin(t * 28.0 + i * 2.0) * 0.6 * k)
			elbow[i] = sin(t * 30.0 + i) * 0.7 * k
			thigh[i] = sg * (0.3 + 0.35 * k) + sin(t * 24.0 + i * 1.5) * 0.3 * k
			knee[i] = 0.4
	var hip := Vector2(0.0, -LEG + bob)
	var up := Vector2(sin(lean) * d, -cos(lean))
	var neck := hip + up * TORSO
	var shoulder := hip + up * (TORSO - 2.0)
	var head := neck + up * (HEAD_R + 1.5) + Vector2(d * 1.5 * run, 0.0)
	var p := {"hip": hip, "neck": neck, "head": head, "shoulder": shoulder}
	for i in 2:
		var kn: Vector2 = hip + _dir(thigh[i], d) * (LEG / 2.0)
		p["knee%d" % i] = kn
		p["foot%d" % i] = kn + _dir(float(thigh[i]) - float(knee[i]), d) * (LEG / 2.0)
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
	for i in 14:
		var a := TAU * i / 14.0
		pts.append(c + Vector2(cos(a) * rx, sin(a) * ry))
	ci.draw_colored_polygon(pts, col)


static func head_fill(skin: String) -> Color:
	var sk: Dictionary = GameManager.SKINS.get(skin, GameManager.SKINS["blob"])
	return Color(sk["body"]).lerp(WHITE, 0.35)


## Draws a whole stickman. `o` = feet position, `s` = per-axis scale (squash × size).
static func draw_figure(ci: CanvasItem, pose: Dictionary, o: Vector2, s: Vector2, skin: String, d: float, eyes: String, alpha: float = 1.0) -> void:
	var ink := Color(INK, alpha)
	var white := Color(WHITE, alpha)
	var k := (s.x + s.y) / 2.0
	var P := func(key: String) -> Vector2: return o + (pose[key] as Vector2) * s
	var segs := [["hip", "neck"], ["neck", "head"]]
	for i in 2:
		segs.append(["hip", "knee%d" % i])
		segs.append(["knee%d" % i, "foot%d" % i])
		segs.append(["shoulder", "elbow%d" % i])
		segs.append(["elbow%d" % i, "hand%d" % i])
	# pass 1: ink outline
	for sg in segs:
		_cap(ci, P.call(sg[0]), P.call(sg[1]), OUTLINE_W * k, ink)
	var hc: Vector2 = P.call("head")
	ci.draw_circle(hc, (HEAD_R + HEAD_RING) * k, ink)
	_accessory(ci, hc, k, skin, d, alpha, true)
	# pass 2: white fill
	for sg in segs:
		if sg[1] == "head":
			continue
		_cap(ci, P.call(sg[0]), P.call(sg[1]), FILL_W * k, white)
	ci.draw_circle(hc, HEAD_R * k, Color(head_fill(skin), alpha))
	_accessory(ci, hc, k, skin, d, alpha, false)
	_draw_eyes(ci, hc, k, d, eyes, ink)


static func _draw_eyes(ci: CanvasItem, hc: Vector2, k: float, d: float, eyes: String, ink: Color) -> void:
	for i in 2:
		var e := hc + Vector2(d * 2.2 + (i * 2 - 1) * 3.0, -0.8) * k
		match eyes:
			"x":
				var r := 2.0 * k
				ci.draw_line(e + Vector2(-r, -r), e + Vector2(r, r), ink, 1.6 * k, true)
				ci.draw_line(e + Vector2(-r, r), e + Vector2(r, -r), ink, 1.6 * k, true)
			"wide":
				ci.draw_circle(e, 2.6 * k, ink)
				ci.draw_circle(e, 1.5 * k, Color.WHITE)
				ci.draw_circle(e, 0.7 * k, ink)
			"blink":
				ci.draw_line(e + Vector2(-1.6, 0) * k, e + Vector2(1.6, 0) * k, ink, 1.4 * k, true)
			_:
				_ellipse(ci, e, 1.5 * k, 2.5 * k, ink)   # 3 x 5 px solid oval


## Skin accessories (outline pass first, then colour pass).
static func _accessory(ci: CanvasItem, hc: Vector2, k: float, skin: String, d: float, alpha: float, outline: bool) -> void:
	var sk: Dictionary = GameManager.SKINS.get(skin, GameManager.SKINS["blob"])
	var acc := Color(sk["accent"], alpha)
	var col := Color(INK, alpha) if outline else acc
	var grow := 1.6 * k if outline else 0.0
	var top := hc + Vector2(0, -HEAD_R * k)
	match str(sk["style"]):
		"horns":
			for sx in [-1.0, 1.0]:
				var b := hc + Vector2(sx * 5.0, -6.5) * k
				ci.draw_colored_polygon(PackedVector2Array([b + Vector2(-3.0 * k - grow, 1), b + Vector2(sx * 3.0 * k, -8.0 * k - grow), b + Vector2(3.0 * k + grow, 1)]), col)
		"ears":
			for sx in [-1.0, 1.0]:
				var b := hc + Vector2(sx * 5.0, -6.0) * k
				ci.draw_colored_polygon(PackedVector2Array([b + Vector2(-3.5 * k - grow, 1), b + Vector2(sx * 1.5 * k, -7.0 * k - grow), b + Vector2(3.5 * k + grow, 1)]), col if outline else Color(head_fill(skin), alpha))
		"crown":
			var w := 7.0 * k + grow
			ci.draw_colored_polygon(PackedVector2Array([top + Vector2(-w, 2), top + Vector2(-w, -6 * k - grow), top + Vector2(-w / 2, -2 * k), top + Vector2(0, -8 * k - grow), top + Vector2(w / 2, -2 * k), top + Vector2(w, -6 * k - grow), top + Vector2(w, 2)]), col)
		"antenna":
			ci.draw_line(top, top + Vector2(0, -7 * k), col, (2.0 + grow) * 1.0, true)
			ci.draw_circle(top + Vector2(0, -8 * k), 2.2 * k + grow / 2.0, col)
		"band":
			if not outline:
				ci.draw_rect(Rect2(hc + Vector2(-HEAD_R, -5.0) * k, Vector2(HEAD_R * 2.0, 2.6) * k), acc)
				var tail := hc + Vector2(-d * HEAD_R, -4.0) * k
				ci.draw_line(tail, tail + Vector2(-d * 7.0, 4.0) * k, acc, 2.2 * k, true)
		"frog":
			for sx in [-1.0, 1.0]:
				ci.draw_circle(hc + Vector2(sx * 4.5, -7.5) * k, 3.2 * k + grow / 2.0, col if outline else Color(head_fill(skin), alpha))


## Icon / menu helper: a stickman standing idle (used by skins, home screen, backdrop).
static func paint_idle(ci: CanvasItem, foot: Vector2, s: Vector2, skin: String, facing: int, t: float, alpha: float = 1.0) -> void:
	var pose := make_pose(t, Vector2.ZERO, true, float(facing), 330.0, false)
	draw_figure(ci, pose, foot, s, skin, float(facing), "open", alpha)


func _draw() -> void:
	for p in _puffs:
		var a := clampf(float(p["life"]) / 0.3, 0.0, 1.0)
		var r: float = float(p["r"]) * (1.6 - a * 0.6)
		var lp := to_local(p["gp"])
		draw_circle(lp, r + 1.2, Color(INK, 0.35 * a))
		draw_circle(lp, r, Color(1, 1, 1, 0.9 * a))
	if _shattered:
		return
	var eyes := _eyes
	if eyes == "open" and _blink > 0.0:
		eyes = "blink"
	var pose := make_pose(_t, vel, on_floor, float(look_dir), max_speed, dead)
	draw_figure(self, pose, Vector2.ZERO, squash, skin_id, float(look_dir), eyes)


# --- Ragdoll shatter ----------------------------------------------------------------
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
		{"pts": [g.call("head")], "head": true},
		{"pts": [g.call("hip"), g.call("neck")]},
		{"pts": [g.call("shoulder"), g.call("elbow0"), g.call("hand0")]},
		{"pts": [g.call("shoulder"), g.call("elbow1"), g.call("hand1")]},
		{"pts": [g.call("hip"), g.call("knee0"), g.call("foot0")]},
		{"pts": [g.call("hip"), g.call("knee1"), g.call("foot1")]},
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
		for q in pts:
			piece.pts.append((q - c) / sc)
		host.add_child(piece)
		piece.global_position = c
		var away := (c - hip_g).normalized() if c.distance_to(hip_g) > 0.5 else Vector2.UP
		piece.linear_velocity = (away * randf_range(150.0, 320.0) + Vector2(randf_range(-260.0, 260.0), randf_range(-820.0, -480.0))) * sc
		piece.angular_velocity = randf_range(-16.0, 16.0)
	shattered.emit()


## One flying limb: outlined like the stickman, no collisions, fades out.
class _Piece extends RigidBody2D:
	var pts: Array = []
	var is_head := false
	var k := 1.0
	var skin := "blob"
	var facing := 1.0
	var life := 1.1
	var _age := 0.0

	func _ready() -> void:
		collision_layer = 0
		collision_mask = 0
		gravity_scale = 2.2
		var cs := CollisionShape2D.new()
		var shape := CircleShape2D.new()
		shape.radius = 6.0 * k
		cs.shape = shape
		add_child(cs)

	func _process(delta: float) -> void:
		_age += delta
		if _age >= life:
			queue_free()
		queue_redraw()

	func _draw() -> void:
		var a := clampf((life - _age) / 0.4, 0.0, 1.0)
		var ink := Color(StickmanVisuals.INK, a)
		var white := Color(StickmanVisuals.WHITE, a)
		if is_head:
			draw_circle(Vector2.ZERO, (StickmanVisuals.HEAD_R + StickmanVisuals.HEAD_RING) * k, ink)
			draw_circle(Vector2.ZERO, StickmanVisuals.HEAD_R * k, Color(StickmanVisuals.head_fill(skin), a))
			StickmanVisuals._draw_eyes(self, Vector2.ZERO, k, facing, "x", ink)
			return
		for i in pts.size() - 1:
			StickmanVisuals._cap(self, pts[i] * k, pts[i + 1] * k, StickmanVisuals.OUTLINE_W * k, ink)
		for i in pts.size() - 1:
			StickmanVisuals._cap(self, pts[i] * k, pts[i + 1] * k, StickmanVisuals.FILL_W * k, white)

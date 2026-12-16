class_name TouchControls
extends Control
## Ergonomic touch controls.
##  · Left thumb: one wide pill "rocker" (◀|▶) with no dead space. Put your thumb down and slide
##    left/right without lifting: the side under your thumb is the direction.
##  · Right thumb: an oversized JUMP pill with an invisible +20 dp hit margin (and the whole
##    lower-right of the screen also counts), so panic taps never miss.
##  · Juice: pressed parts shrink to 0.92x in 0.04 s, opacity goes 30% → 85%, the rim flashes.
##  · Haptics: a 12 ms buzz on jump (Settings → Vibration).
##  · On computers a keyboard (A/D/←/→/W/↑/Space) hides the buttons; touching shows them.
##    Phones never hide them (stray key events from some phones used to make them vanish).
##  · Lifted off the screen edges (curved screens + Android swipe gestures).
## Sizes are in dp (1 dp ≈ viewport height / 540), so they feel the same on every phone.

const ROCKER_DP := Vector2(230, 76)
const JUMP_DP := Vector2(135, 86)
const MARGIN_DP := 12.0        # legacy; real margins come from side_dp()/bottom_dp()
const SIDE_DP := 34.0          # away from curved screen edges + the back-swipe zone
const BOTTOM_DP := 30.0        # above the curved bottom edge + the home-swipe bar
const HIT_DP := 20.0
const IDLE_ALPHA := 0.30
const ACTIVE_ALPHA := 0.85

var left := false
var right := false
var jump := false
var enabled := true
var keyboard_mode := false

var rocker_scale := 1.0
var jump_scale := 1.0
var _rocker_flash := 0.0
var _jump_flash := 0.0
var _rocker_alpha := IDLE_ALPHA
var _jump_alpha := IDLE_ALPHA
var _touches := {}   # index -> "rocker" / "jump"
var _rocker_x := {}  # index -> last x of a rocker finger
var _was_rocker := false
var _was_jump := false


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func dp() -> float:
	return clampf(size.y / 540.0, 1.4, 2.4)


func side_dp() -> float:
	return LiveOps.get_float("trickdoor.controlsSideDp", SIDE_DP) if is_inside_tree() else SIDE_DP


func bottom_dp() -> float:
	return LiveOps.get_float("trickdoor.controlsBottomDp", BOTTOM_DP) if is_inside_tree() else BOTTOM_DP


func rocker_rect() -> Rect2:
	var d := dp()
	var s := ROCKER_DP * d
	return Rect2(Vector2(side_dp() * d, size.y - s.y - bottom_dp() * d), s)


func jump_rect() -> Rect2:
	var d := dp()
	var s := JUMP_DP * d
	return Rect2(Vector2(size.x - s.x - side_dp() * d, size.y - s.y - bottom_dp() * d), s)


func dir() -> int:
	var l := left or Input.is_key_pressed(KEY_LEFT) or Input.is_key_pressed(KEY_A)
	var r := right or Input.is_key_pressed(KEY_RIGHT) or Input.is_key_pressed(KEY_D)
	return (1 if r else 0) - (1 if l else 0)


## A quick tap can go down AND up between two game steps; _tap_steps keeps it "held"
## for a couple of steps so the jump is never lost (call step_done() after each step).
var _tap_steps := 0
const TAP_MIN_STEPS := 3      # 3 steps of 1/120 s = 25 ms: a small hop, like a real tap


func jump_held() -> bool:
	return jump or _tap_steps > 0 or Input.is_key_pressed(KEY_SPACE) or Input.is_key_pressed(KEY_UP) or Input.is_key_pressed(KEY_W)


func step_done() -> void:
	if _tap_steps > 0:
		_tap_steps -= 1


func release_all() -> void:
	_tap_steps = 0
	_touches.clear()
	_rocker_x.clear()
	_recount()


## Which control a touch at p (local) belongs to: "rocker", "jump" or "".
func _zone(p: Vector2) -> String:
	var hit := HIT_DP * dp()
	if rocker_rect().grow(hit).has_point(p):
		return "rocker"
	if jump_rect().grow(hit).has_point(p):
		return "jump"
	# forgiving fallback zones: lower-left = rocker, lower-right = jump
	if p.y > size.y * 0.45:
		if p.x < size.x * 0.4:
			return "rocker"
		if p.x > size.x * 0.62:
			return "jump"
	return ""


func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not OS.has_feature("mobile"):
		if event.keycode in [KEY_A, KEY_D, KEY_W, KEY_SPACE, KEY_LEFT, KEY_RIGHT, KEY_UP]:
			keyboard_mode = true
	if not enabled or not is_visible_in_tree():
		return
	if event is InputEventScreenTouch:
		keyboard_mode = false
		var lp: Vector2 = get_global_transform_with_canvas().affine_inverse() * event.position
		if event.pressed:
			var z := _zone(lp)
			if z != "":
				_touches[event.index] = z
				if z == "rocker":
					_rocker_x[event.index] = lp.x
		else:
			_touches.erase(event.index)
			_rocker_x.erase(event.index)
		_recount()
	elif event is InputEventScreenDrag:
		if _touches.get(event.index, "") == "rocker":
			var lp: Vector2 = get_global_transform_with_canvas().affine_inverse() * event.position
			_rocker_x[event.index] = lp.x   # keep sliding even outside the pill
			_recount()


func _recount() -> void:
	left = false
	right = false
	jump = false
	var mid := rocker_rect().get_center().x
	for k in _touches:
		if _touches[k] == "jump":
			jump = true
		elif _rocker_x.has(k):
			if float(_rocker_x[k]) < mid:
				left = true
			else:
				right = true
	var r_on := left or right
	if r_on != _was_rocker:
		_press_anim("rocker", r_on)
	if jump != _was_jump:
		_press_anim("jump", jump)
		if jump:
			_tap_steps = TAP_MIN_STEPS
			_buzz()
	_was_rocker = r_on
	_was_jump = jump


func _press_anim(which: String, down: bool) -> void:
	var tw := create_tween().set_parallel(true)
	var prop := "rocker_scale" if which == "rocker" else "jump_scale"
	tw.tween_property(self, prop, 0.92 if down else 1.0, 0.04)
	if down:
		if which == "rocker":
			_rocker_flash = 1.0
		else:
			_jump_flash = 1.0


func _buzz() -> void:
	if GameManager.haptics_on and OS.has_feature("mobile"):
		Input.vibrate_handheld(12)


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_APPLICATION_PAUSED:
		release_all()


func _process(delta: float) -> void:
	var d := dir()
	var k := minf(1.0, delta / 0.06)
	_rocker_alpha = lerpf(_rocker_alpha, ACTIVE_ALPHA if d != 0 else IDLE_ALPHA, k)
	_jump_alpha = lerpf(_jump_alpha, ACTIVE_ALPHA if jump_held() else IDLE_ALPHA, k)
	_rocker_flash = maxf(0.0, _rocker_flash - delta * 4.0)
	_jump_flash = maxf(0.0, _jump_flash - delta * 4.0)
	queue_redraw()


func _pill(r: Rect2, sc: float, alpha: float, flash: float) -> Rect2:
	var c := r.get_center()
	var rr := Rect2(c - r.size * sc / 2.0, r.size * sc)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.08, 0.06, 0.1, 0.55 * alpha / ACTIVE_ALPHA)
	sb.border_color = Color(1, 1, 1, clampf(alpha + flash * 0.6, 0.0, 1.0))
	sb.set_border_width_all(int(3 * dp()))
	sb.set_corner_radius_all(int(rr.size.y / 2.0))
	sb.anti_aliasing = true
	draw_style_box(sb, rr)
	if flash > 0.0:
		var glow := StyleBoxFlat.new()
		glow.bg_color = Color(0, 0, 0, 0)
		glow.border_color = Color(1, 0.95, 0.6, flash * 0.8)
		glow.set_border_width_all(int(6 * dp()))
		glow.set_corner_radius_all(int(rr.size.y / 2.0 + 6 * dp()))
		glow.anti_aliasing = true
		draw_style_box(glow, rr.grow(5 * dp()))
	return rr


func _draw() -> void:
	if not enabled or keyboard_mode:
		return
	var d := dp()
	var d_now := dir()
	# rocker
	var rr := _pill(rocker_rect(), rocker_scale, _rocker_alpha, _rocker_flash)
	var c := rr.get_center()
	var half := rr.size.x / 4.0
	if d_now != 0:
		var side := Rect2(Vector2(c.x if d_now > 0 else rr.position.x, rr.position.y), Vector2(rr.size.x / 2.0, rr.size.y)).grow(-4 * d)
		var hl := StyleBoxFlat.new()
		hl.bg_color = Color(1, 1, 1, 0.18)
		hl.set_corner_radius_all(int(side.size.y / 2.0))
		draw_style_box(hl, side)
	draw_line(Vector2(c.x, rr.position.y + 12 * d), Vector2(c.x, rr.end.y - 12 * d), Color(1, 1, 1, _rocker_alpha * 0.6), 2.0 * d)
	var a := 16.0 * d
	for sx in [-1, 1]:
		var p := Vector2(c.x + sx * half, c.y)
		var on: bool = (sx < 0 and d_now < 0) or (sx > 0 and d_now > 0)
		var col := Color(1, 1, 1, ACTIVE_ALPHA + 0.15 if on else _rocker_alpha + 0.2)
		draw_colored_polygon(PackedVector2Array([p + Vector2(sx * a, 0), p + Vector2(-sx * a * 0.6, -a), p + Vector2(-sx * a * 0.6, a)]), col)
	# jump
	var jr := _pill(jump_rect(), jump_scale, _jump_alpha, _jump_flash)
	var jc := jr.get_center() + Vector2(0, -6 * d)
	var ja := 15.0 * d
	var jcol := Color(1, 1, 1, clampf(_jump_alpha + 0.2, 0, 1))
	draw_colored_polygon(PackedVector2Array([jc + Vector2(0, -ja), jc + Vector2(ja * 1.1, ja * 0.55), jc + Vector2(-ja * 1.1, ja * 0.55)]), jcol)
	var font := get_theme_default_font()
	var fs := int(13 * d)
	var tw := font.get_string_size("JUMP", HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	draw_string(font, Vector2(jr.get_center().x - tw / 2.0, jr.end.y - 10 * d), "JUMP", HORIZONTAL_ALIGNMENT_LEFT, -1, fs, jcol)

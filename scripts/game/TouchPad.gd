class_name TouchPad
extends Control
## On-screen controls: ◀ ▶ bottom-left, JUMP bottom-right. Multi-touch, drag between
## arrows, and the keyboard (arrows / A D / W / space) for desktop.

var left := false
var right := false
var jump := false
var enabled := true
var _touches := {}   # index -> "left" / "right" / "jump"
var _t := 0.0


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func dir() -> int:
	var l := left or Input.is_key_pressed(KEY_LEFT) or Input.is_key_pressed(KEY_A)
	var r := right or Input.is_key_pressed(KEY_RIGHT) or Input.is_key_pressed(KEY_D)
	return (1 if r else 0) - (1 if l else 0)


func jump_held() -> bool:
	return jump or Input.is_key_pressed(KEY_SPACE) or Input.is_key_pressed(KEY_UP) or Input.is_key_pressed(KEY_W)


func release_all() -> void:
	_touches.clear()
	_recount()


func _centers() -> Dictionary:
	var s := size
	# small and low: they sit on the ground strip (rows 15-17) and keep the action visible
	var r := clampf(s.y * 0.08, 56.0, 90.0)
	var y := s.y - r - 16.0
	return {"left": Vector2(r * 1.3, y), "right": Vector2(r * 3.6, y), "jump": Vector2(s.x - r * 1.4, y), "r": r}


func _zone(p: Vector2) -> String:
	var c := _centers()
	var s := size
	if p.y < s.y * 0.38:
		return ""
	if p.x > s.x * 0.62:
		return "jump"
	if p.x < s.x * 0.45:
		var mid: float = ((c["left"] as Vector2).x + (c["right"] as Vector2).x) / 2.0
		return "left" if p.x < mid else "right"
	return ""


func _input(event: InputEvent) -> void:
	if not enabled or not is_visible_in_tree():
		return
	if event is InputEventScreenTouch:
		var lp: Vector2 = get_global_transform_with_canvas().affine_inverse() * event.position
		if event.pressed:
			var z := _zone(lp)
			if z != "":
				_touches[event.index] = z
		else:
			_touches.erase(event.index)
		_recount()
	elif event is InputEventScreenDrag:
		if _touches.has(event.index) and _touches[event.index] != "jump":
			var lp: Vector2 = get_global_transform_with_canvas().affine_inverse() * event.position
			var z := _zone(lp)
			if z == "left" or z == "right":
				_touches[event.index] = z
				_recount()


func _recount() -> void:
	left = false
	right = false
	jump = false
	for k in _touches:
		match _touches[k]:
			"left":
				left = true
			"right":
				right = true
			"jump":
				jump = true


func _process(delta: float) -> void:
	_t += delta
	queue_redraw()


func _draw() -> void:
	if not enabled:
		return
	var c := _centers()
	var r: float = c["r"]
	var d := dir()
	for k in ["left", "right", "jump"]:
		var on: bool = (k == "left" and d < 0) or (k == "right" and d > 0) or (k == "jump" and jump_held())
		var p: Vector2 = c[k]
		var rr := r * (1.1 if k == "jump" else 1.0)
		draw_circle(p, rr, Color(0, 0, 0, 0.3 if on else 0.18))
		draw_arc(p, rr, 0, TAU, 48, Color(1, 1, 1, 0.8 if on else 0.45), 5.0, true)
		var col := Color(1, 1, 1, 0.95 if on else 0.6)
		var a := rr * 0.42
		match k:
			"left":
				draw_colored_polygon(PackedVector2Array([p + Vector2(-a, 0), p + Vector2(a * 0.6, -a), p + Vector2(a * 0.6, a)]), col)
			"right":
				draw_colored_polygon(PackedVector2Array([p + Vector2(a, 0), p + Vector2(-a * 0.6, -a), p + Vector2(-a * 0.6, a)]), col)
			"jump":
				draw_colored_polygon(PackedVector2Array([p + Vector2(0, -a), p + Vector2(a, a * 0.5), p + Vector2(-a, a * 0.5)]), col)

class_name WorldView
extends Control
## Draws a World (tiles, traps, saws, doors, player) scaled to fit, plus juice:
## death particles, screen shake, squash & stretch, and the "show traps" hint overlay.

var world: World
var pal: Dictionary = Levels.WORLDS[0]
var skin_id := "blob"
var hint := false                # draws every trap, trigger zone, ghost and fake
var demo := false                # "watch the solution" replay label
var hide_player := false

var _parts: Array = []           # {p, v, life, col, s}
var _shake := 0.0
var _t := 0.0
var _bite_door := Vector2(-1, -1)
var _floaters: Array = []        # {text, p, life}

var scale_f := 1.0
var origin := Vector2.ZERO
var stick: StickmanPuppet
var _sh := Vector2.ZERO
var view_cells := Rect2(0, 0, World.COLS, World.ROWS)   # part of the room to show (tiles)
var quiet := false                                      # no screen shake (menu diorama)
var _bubble := ""
var _bubble_t := 0.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	stick = StickmanPuppet.new()
	stick.auto_drive = false
	stick.max_speed = World.RUN
	stick.solid_at = _solid_at_screen   # broken pieces bounce on the real tiles
	add_child(stick)


func set_world(w: World, palette: Dictionary) -> void:
	world = w
	pal = palette
	_bite_door = Vector2(-1, -1)
	if stick:
		stick.revive(stick.dead)   # smoke puff when coming back after a death


func _process(delta: float) -> void:
	_t += delta
	_bubble_t = maxf(0.0, _bubble_t - delta)
	_shake = 0.0 if quiet else maxf(0.0, _shake - delta * 2.5)
	for p in _parts:
		p["v"] = (p["v"] as Vector2) + Vector2(0, 2600.0 * delta)
		p["p"] = (p["p"] as Vector2) + (p["v"] as Vector2) * delta
		p["life"] = float(p["life"]) - delta
	_parts = _parts.filter(func(p: Dictionary) -> bool: return float(p["life"]) > 0.0)
	for f in _floaters:
		f["life"] = float(f["life"]) - delta
		f["p"] = (f["p"] as Vector2) + Vector2(0, -60.0 * delta)
	_floaters = _floaters.filter(func(f: Dictionary) -> bool: return float(f["life"]) > 0.0)
	_update_stick(delta)
	queue_redraw()


## Scale + origin so `view_cells` fills the control.
func _fit() -> void:
	var vs := view_cells.size * World.T
	scale_f = minf(size.x / vs.x, size.y / vs.y)
	origin = (size - vs * scale_f) / 2.0 - view_cells.position * World.T * scale_f


## A comic speech bubble above the stickman.
func say(text: String, secs: float = 1.8) -> void:
	_bubble = text
	_bubble_t = secs


## Is this screen point inside a solid tile (or below the room)? Used by the shatter pieces.
func _solid_at_screen(gp: Vector2) -> bool:
	if world == null or scale_f <= 0.0:
		return false
	var p := (gp - global_position - origin) / scale_f / World.T
	if p.y >= World.ROWS:
		return false
	return world.is_solid_cell(int(floor(p.x)), int(floor(p.y)))


## Keeps the stickman glued to the simulated player (feet = bottom-centre of the hitbox).
func _update_stick(delta: float) -> void:
	if stick == null or world == null:
		return
	_fit()
	stick.skin_id = skin_id
	stick.visible = not hide_player and not world.won
	stick.modulate.a = 0.55 if demo else 1.0
	stick.scale = Vector2(scale_f, scale_f)
	if world.dead:
		return
	if stick.dead:
		stick.revive(true)
	stick.look_dir = world.facing
	var foot := world.pos + Vector2(World.PW / 2.0, World.PH)
	stick.position = origin + _sh + foot * scale_f
	stick.drive(world.vel, world.on_ground, delta)


# --- Effects ------------------------------------------------------------------
func on_event(kind: String, at: Vector2) -> void:
	match kind:
		"jump":
			_dust(at + Vector2(0, 23), 5)
		"land":
			_dust(at + Vector2(0, 23), 4)
		"spring":
			if stick:
				stick.jumped()
		"die":
			_shake = 1.0
			if stick and not stick.dead:
				stick.die(self)   # O_O, then head/torso/arms/legs fly apart
			for i in 10:
				var a := randf() * TAU
				var sp := randf_range(250.0, 700.0)
				_parts.append({"p": at, "v": Vector2(cos(a), sin(a) - 0.6) * sp, "life": randf_range(0.4, 0.8), "col": Color.WHITE if i % 2 else Color(StickmanPuppet.INK), "s": randf_range(4.0, 8.0)})
			if world and world.death_cause == "spikes":
				for f in world.fake_doors:
					if World.door_rect_at(f).grow(10).has_point(at):
						_bite_door = f
		"trap":
			_shake = maxf(_shake, 0.25)
		"win":
			for i in 30:
				var a := randf() * TAU
				_parts.append({"p": at, "v": Vector2(cos(a), sin(a) - 0.8) * randf_range(200.0, 700.0), "life": randf_range(0.6, 1.2), "col": Color.from_hsv(randf(), 0.6, 1.0), "s": randf_range(5.0, 10.0)})


func float_text(text: String, at: Vector2) -> void:
	_floaters.append({"text": text, "p": at + Vector2(0, -50), "life": 1.4})


func _dust(at: Vector2, n: int) -> void:
	for i in n:
		_parts.append({"p": at, "v": Vector2(randf_range(-160, 160), randf_range(-160, -40)), "life": 0.25, "col": Color(1, 1, 1, 0.7), "s": 5.0})


# --- Drawing ------------------------------------------------------------------
func _draw() -> void:
	var sz := size
	var bg := Color(pal["bg"])
	var bg2 := Color(pal["bg2"])
	draw_polygon(PackedVector2Array([Vector2.ZERO, Vector2(sz.x, 0), sz, Vector2(0, sz.y)]), PackedColorArray([bg2, bg2, bg, bg]))
	if world == null:
		return
	_fit()
	var W := World.COLS * World.T
	var H := World.ROWS * World.T
	var sh := Vector2.ZERO
	if _shake > 0.0:
		sh = Vector2(randf_range(-1, 1), randf_range(-1, 1)) * 14.0 * _shake * _shake
	_sh = sh
	draw_set_transform(origin + sh, 0.0, Vector2(scale_f, scale_f))
	# soft background shapes (parallax-free decoration)
	for i in 6:
		var x := fmod(i * 410.0 + 120.0, W)
		draw_circle(Vector2(x, H * 0.32 + sin(i * 1.7) * 120.0), 140.0 + i * 12.0, Color(1, 1, 1, 0.07))
	# extend the bottom ground under letterboxing so it never floats
	var block := Color(pal["block"])
	var top_hi := block.lightened(0.22)
	_draw_tiles(block, top_hi)
	_draw_groups(block, top_hi)
	_draw_spikes(block)
	_draw_saws()
	_draw_doors(block)
	if hint:
		_draw_hint()
	for p in _parts:
		var c: Color = p["col"]
		c.a = clampf(float(p["life"]) * 2.0, 0.0, 1.0) * c.a
		var s: float = p["s"]
		draw_rect(Rect2((p["p"] as Vector2) - Vector2(s, s) / 2.0, Vector2(s, s)), c)
	var font := get_theme_default_font()
	if _bubble_t > 0.0 and _bubble != "" and world:
		_draw_bubble(font, world.pos + Vector2(World.PW / 2.0, -48.0))
	for f in _floaters:
		var a := clampf(float(f["life"]), 0.0, 1.0)
		var txt: String = f["text"]
		var w := font.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 40).x
		draw_string_outline(font, (f["p"] as Vector2) - Vector2(w / 2.0, 0), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 40, 10, Color(0, 0, 0, a))
		draw_string(font, (f["p"] as Vector2) - Vector2(w / 2.0, 0), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 40, Color(1, 1, 1, a))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _draw_bubble(font: Font, tip: Vector2) -> void:
	var fs := 40
	var tw := font.get_string_size(_bubble, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	var a := clampf(_bubble_t * 4.0, 0.0, 1.0)
	var r := Rect2(tip + Vector2(-tw / 2.0 - 22, -84), Vector2(tw + 44, 68))
	r.position.x = clampf(r.position.x, view_cells.position.x * World.T + 6, view_cells.end.x * World.T - r.size.x - 6)
	var ink := Color(StickmanPuppet.INK, a)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(1, 1, 1, a)
	sb.border_color = ink
	sb.set_border_width_all(5)
	sb.set_corner_radius_all(26)
	sb.anti_aliasing = true
	draw_colored_polygon(PackedVector2Array([tip + Vector2(-12, -22), tip + Vector2(12, -22), tip + Vector2(0, 2)]), ink)
	draw_style_box(sb, r)
	draw_colored_polygon(PackedVector2Array([tip + Vector2(-7, -21), tip + Vector2(7, -21), tip + Vector2(0, -6)]), Color(1, 1, 1, a))
	draw_string(font, Vector2(r.position.x + 22, r.position.y + 48), _bubble, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, ink)


func _cell_drawn(x: int, y: int) -> bool:
	return world.is_solid_cell(x, y)


func _draw_tiles(block: Color, top_hi: Color) -> void:
	var T := World.T
	for y in World.ROWS:
		for x in World.COLS:
			if world.is_solid_cell(x, y):
				draw_rect(Rect2(x * T - 0.5, y * T - 0.5, T + 1, T + 1), block)
				if not world.is_solid_cell(x, y - 1) and not _group_at(x, y - 1):
					draw_rect(Rect2(x * T, y * T, T, 7), top_hi)
	# ground continues below the room (and beside it); pits stay open
	var by := World.ROWS * T
	draw_rect(Rect2(-2000, by, 2000, 2000), block)
	draw_rect(Rect2(World.COLS * T, by, 2000, 2000), block)
	# edge walls/floors continue sideways on wide screens
	for y in World.ROWS:
		if world.is_solid_cell(0, y):
			draw_rect(Rect2(-2000, y * T - 0.5, 2000, T + 1), block)
		if world.is_solid_cell(World.COLS - 1, y):
			draw_rect(Rect2(World.COLS * T, y * T - 0.5, 2000, T + 1), block)
	for x in World.COLS:
		if world.is_solid_cell(x, World.ROWS - 1) or _group_at(x, World.ROWS - 1):
			draw_rect(Rect2(x * T - 0.5, by - 0.5, T + 1, 2000), block)


func _group_at(x: int, y: int) -> bool:
	for id in world.groups:
		var g: Dictionary = world.groups[id]
		if g["visible"] and g["offset"] == Vector2.ZERO and (g["kind"] in ["block", "fake", "spring", "vspring"]) and g["cells"].has(Vector2i(x, y)):
			return true
	return false


func _draw_groups(block: Color, top_hi: Color) -> void:
	var T := World.T
	for id in world.groups:
		var g: Dictionary = world.groups[id]
		var kind: String = g["kind"]
		if kind in ["spike", "hspike", "fakespike"]:
			continue
		var off: Vector2 = g["offset"]
		var cells: Array = g["cells"]
		if kind == "ghost":
			var rev := float(g["revealed"])
			if rev > 0.0:
				var a := clampf(rev, 0.0, 1.0) * 0.55
				for c in cells:
					var r := Rect2(Vector2(c) * T + off, Vector2(T, T))
					draw_rect(r, Color(block.r, block.g, block.b, a))
					draw_rect(r.grow(-2), Color(1, 1, 1, a), false, 3.0)
			continue
		if not g["visible"]:
			continue
		for c in cells:
			var r := Rect2(Vector2(c) * T + off - Vector2(0.5, 0.5), Vector2(T + 1, T + 1))
			draw_rect(r, block)
			var above := Vector2i(c.x, c.y - 1)
			if not cells.has(above) and not (off == Vector2.ZERO and world.is_solid_cell(above.x, above.y)):
				draw_rect(Rect2(r.position, Vector2(T + 1, 7)), top_hi)
		if kind == "vspring":
			# a spring that admits it's a spring: plate + coil sticking out of the floor
			for c in cells:
				var base := Vector2(c) * T + off
				var col := Color(pal["accent"]).lightened(0.15)
				var pts := PackedVector2Array()
				for i in 7:
					pts.append(base + Vector2(14.0 + (32.0 if i % 2 else 0.0), -2.0 - i * 3.0))
				draw_polyline(pts, Color(StickmanPuppet.INK), 9.0, true)
				draw_polyline(pts, col, 5.0, true)
				draw_rect(Rect2(base + Vector2(6, -30), Vector2(T - 12, 9)), Color(StickmanPuppet.INK))
				draw_rect(Rect2(base + Vector2(9, -28), Vector2(T - 18, 5)), col)
				var a := Vector2(c.x + 0.5, c.y - 1.1) * T + off
				draw_colored_polygon(PackedVector2Array([a + Vector2(0, -26 - sin(_t * 6.0) * 5.0), a + Vector2(-14, -6), a + Vector2(14, -6)]), Color(1, 1, 1, 0.75))


func _spike_poly(cell_pos: Vector2, dir: String, rise: float) -> Array:
	var T := World.T
	var out := []
	var h := T * 0.5 * rise
	for k in 2:
		var a := k * T / 2.0
		var b := a + T / 2.0
		match dir:
			"down":
				out.append(PackedVector2Array([cell_pos + Vector2(a, 0), cell_pos + Vector2(b, 0), cell_pos + Vector2((a + b) / 2.0, h)]))
			"left":
				out.append(PackedVector2Array([cell_pos + Vector2(T, a), cell_pos + Vector2(T, b), cell_pos + Vector2(T - h, (a + b) / 2.0)]))
			"right":
				out.append(PackedVector2Array([cell_pos + Vector2(0, a), cell_pos + Vector2(0, b), cell_pos + Vector2(h, (a + b) / 2.0)]))
			_:
				out.append(PackedVector2Array([cell_pos + Vector2(a, T), cell_pos + Vector2(b, T), cell_pos + Vector2((a + b) / 2.0, T - h)]))
	return out


func _draw_spikes(block: Color) -> void:
	var T := World.T
	for s in world.spikes:
		for poly in _spike_poly(Vector2(s["cell"]) * T, s["dir"], 1.0):
			draw_colored_polygon(poly, block)
	for id in world.groups:
		var g: Dictionary = world.groups[id]
		if not (g["kind"] in ["spike", "hspike", "fakespike"]) or not g["visible"]:
			continue
		for c in g["cells"]:
			for poly in _spike_poly(Vector2(c) * T + g["offset"], g["dir"], g["rise"]):
				draw_colored_polygon(poly, block)


func _draw_saws() -> void:
	for s in world.saws:
		if s["hidden"] and not s["active"]:
			continue
		PlayerArt.paint_saw(self, s["pos"], float(s["r"]), float(s["spin"]), Color("#4A4A55"))


func _draw_doors(block: Color) -> void:
	var accent := Color(pal["accent"])
	var T := World.T
	for f in world.fake_doors:
		PlayerArt.paint_door(self, Rect2(f + Vector2(8, -T * 0.6), Vector2(T - 16, T * 1.6)), block, accent, 0.0, f == _bite_door)
	if not world.door.is_empty():
		var p: Vector2 = world.door["pos"]
		var hop := 0.0
		if world.door_moving():
			hop = -absf(sin(_t * 30.0)) * 10.0
		PlayerArt.paint_door(self, Rect2(p + Vector2(8, -T * 0.6 + hop), Vector2(T - 16, T * 1.6)), block, accent, 0.5 + 0.5 * sin(_t * 3.0))
		if world.door_moving():
			# little running legs
			var lx := p.x + T / 2.0
			var ly := p.y + T
			draw_line(Vector2(lx - 8, ly - 4), Vector2(lx - 8 + sin(_t * 40.0) * 8, ly + 4), block, 5)
			draw_line(Vector2(lx + 8, ly - 4), Vector2(lx + 8 - sin(_t * 40.0) * 8, ly + 4), block, 5)


func _draw_hint() -> void:
	var T := World.T
	var red := Color(1.0, 0.15, 0.2, 1.0)
	var pulse := 0.5 + 0.5 * sin(_t * 5.0)
	for t in world.traps:
		if not world._trap_active(t):
			continue
		if t.has("if"):
			var z: Array = t["if"]
			var r := Rect2(float(z[0]) * T, float(z[1]) * T, (float(z[2]) - float(z[0]) + 1.0) * T, (float(z[3]) - float(z[1]) + 1.0) * T)
			draw_rect(r, Color(1, 0.2, 0.2, 0.12 + 0.08 * pulse))
			_dashed_rect(r, red)
		for fx in t.get("do", []):
			if fx[0] == "door":
				var dp := Vector2(float(fx[1]) * T, float(fx[2]) * T)
				_dashed_rect(Rect2(dp + Vector2(8, -T * 0.6), Vector2(T - 16, T * 1.6)), Color(1, 1, 1, 0.9))
	for id in world.groups:
		var g: Dictionary = world.groups[id]
		var c := red
		match str(g["kind"]):
			"ghost":
				c = Color(0.3, 1.0, 0.5)
			"fake", "fakespike":
				c = Color(1.0, 0.9, 0.2)
			"spring", "vspring":
				c = Color(0.3, 0.8, 1.0)
		for cell in g["cells"]:
			var r := Rect2(Vector2(cell) * T + g["offset"], Vector2(T, T)).grow(-3)
			draw_rect(r, Color(c.r, c.g, c.b, 0.22 + 0.15 * pulse))
			draw_rect(r, c, false, 3.0)
	for s in world.saws:
		var path: Array = s["path"]
		for i in path.size():
			var a: Vector2 = path[i]
			var b: Vector2 = path[(i + 1) % path.size()]
			_dashed_line(a, b, red)
	for f in world.fake_doors:
		_dashed_rect(World.door_rect_at(f), Color(1.0, 0.9, 0.2))


func _dashed_line(a: Vector2, b: Vector2, c: Color) -> void:
	var len := a.distance_to(b)
	var n := int(len / 24.0)
	for i in n:
		if i % 2 == 0:
			draw_line(a.lerp(b, float(i) / n), a.lerp(b, float(i + 1) / n), c, 4.0)


func _dashed_rect(r: Rect2, c: Color) -> void:
	_dashed_line(r.position, Vector2(r.end.x, r.position.y), c)
	_dashed_line(Vector2(r.end.x, r.position.y), r.end, c)
	_dashed_line(r.end, Vector2(r.position.x, r.end.y), c)
	_dashed_line(Vector2(r.position.x, r.end.y), r.position, c)

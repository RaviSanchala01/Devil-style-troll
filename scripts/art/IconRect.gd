class_name IconRect
extends TextureRect
## Icon slot. Loads res://assets/sprites/icons/<kind>.png when it exists (art swap),
## otherwise draws a crisp procedural placeholder.

@export var kind: String = "star":
	set(v):
		kind = v
		_load_texture()
		queue_redraw()


func _init() -> void:
	expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _ready() -> void:
	_load_texture()
	resized.connect(queue_redraw)


func _load_texture() -> void:
	var path := "res://assets/sprites/icons/%s.png" % kind
	texture = load(path) if ResourceLoader.exists(path) else null


func _draw() -> void:
	if texture != null:
		return
	var s: float = min(size.x, size.y)
	if s <= 1.0:
		return
	var o := (size - Vector2(s, s)) / 2.0
	draw_set_transform(o, 0.0, Vector2(s / 100.0, s / 100.0))
	IconRect.paint(self, kind)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


static func star_points(c: Vector2, r_out: float, r_in: float) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for i in 10:
		var a := -PI / 2.0 + i * PI / 5.0
		var r := r_out if i % 2 == 0 else r_in
		pts.append(c + Vector2(cos(a), sin(a)) * r)
	return pts


static func shield_points(c: Vector2, r: float) -> PackedVector2Array:
	var base := [Vector2(0, -1), Vector2(0.8, -0.7), Vector2(0.68, 0.24), Vector2(0, 0.88), Vector2(-0.68, 0.24), Vector2(-0.8, -0.7)]
	var pts := PackedVector2Array()
	for p in base:
		pts.append(c + p * r)
	return pts


static func rounded_rect(ci: CanvasItem, r: Rect2, rad: float, col: Color) -> void:
	ci.draw_rect(Rect2(r.position + Vector2(rad, 0), r.size - Vector2(rad * 2, 0)), col)
	ci.draw_rect(Rect2(r.position + Vector2(0, rad), r.size - Vector2(0, rad * 2)), col)
	for p in [r.position + Vector2(rad, rad), Vector2(r.end.x - rad, r.position.y + rad), Vector2(r.position.x + rad, r.end.y - rad), r.end - Vector2(rad, rad)]:
		ci.draw_circle(p, rad, col)


## Draws icon `k` into a 100x100 box on canvas item `ci`.
static func paint(ci: CanvasItem, k: String) -> void:
	var W := Color.WHITE
	var dark := Color(0, 0, 0, 0.25)
	match k:
		"coin":
			ci.draw_circle(Vector2(50, 54), 44, Color("#C98A0B"))
			ci.draw_circle(Vector2(50, 50), 44, Color("#FFC93C"))
			ci.draw_circle(Vector2(50, 50), 32, Color("#F5B21B"))
			ci.draw_arc(Vector2(50, 50), 32, 0, TAU, 32, Color("#FFE08A"), 4, true)
			ci.draw_rect(Rect2(44, 30, 12, 40), Color("#FFE08A"))
			ci.draw_circle(Vector2(36, 34), 7, Color(1, 1, 1, 0.7))
		"gem":
			var top := PackedVector2Array([Vector2(28, 22), Vector2(72, 22), Vector2(92, 42), Vector2(8, 42)])
			var bot := PackedVector2Array([Vector2(8, 42), Vector2(92, 42), Vector2(50, 92)])
			ci.draw_colored_polygon(top, Color("#81D4FA"))
			ci.draw_colored_polygon(bot, Color("#29B6F6"))
			ci.draw_colored_polygon(PackedVector2Array([Vector2(36, 42), Vector2(64, 42), Vector2(50, 92)]), Color("#4FC3F7"))
			ci.draw_colored_polygon(PackedVector2Array([Vector2(28, 22), Vector2(42, 22), Vector2(36, 42), Vector2(8, 42)]), Color("#E1F5FE"))
			ci.draw_polyline(PackedVector2Array([Vector2(28, 22), Vector2(72, 22), Vector2(92, 42), Vector2(50, 92), Vector2(8, 42), Vector2(28, 22)]), Color("#0277BD"), 3, true)
		"bulb", "hint", "iq":
			ci.draw_circle(Vector2(50, 42), 30, Color("#FFE066"))
			ci.draw_circle(Vector2(44, 34), 9, Color(1, 1, 1, 0.8))
			ci.draw_rect(Rect2(38, 66, 24, 10), Color("#B0BEC5"))
			ci.draw_rect(Rect2(40, 78, 20, 8), Color("#78909C"))
			ci.draw_arc(Vector2(50, 42), 30, 0, TAU, 40, Color("#C98A0B"), 4, true)
			if k == "hint":
				for i in 5:
					var a := -PI + i * PI / 4.0
					ci.draw_line(Vector2(50, 42) + Vector2(cos(a), sin(a)) * 36, Vector2(50, 42) + Vector2(cos(a), sin(a)) * 46, Color("#FFF59D"), 4, true)
		"star":
			ci.draw_colored_polygon(star_points(Vector2(50, 54), 46, 20), Color("#C98A0B"))
			ci.draw_colored_polygon(star_points(Vector2(50, 50), 46, 20), Color("#FFC93C"))
			ci.draw_colored_polygon(star_points(Vector2(50, 50), 30, 13), Color("#FFE08A"))
		"star_empty":
			ci.draw_colored_polygon(star_points(Vector2(50, 54), 46, 20), Color("#78909C"))
			ci.draw_colored_polygon(star_points(Vector2(50, 50), 46, 20), Color("#CFD8DC"))
		"home":
			ci.draw_colored_polygon(PackedVector2Array([Vector2(50, 10), Vector2(94, 48), Vector2(6, 48)]), Color("#E8743B"))
			ci.draw_rect(Rect2(18, 46, 64, 44), Color("#FFE0B2"))
			ci.draw_rect(Rect2(42, 60, 16, 30), Color("#8D6E63"))
			ci.draw_rect(Rect2(24, 54, 12, 12), Color("#4FC3F7"))
			ci.draw_rect(Rect2(64, 54, 12, 12), Color("#4FC3F7"))
		"map":
			ci.draw_colored_polygon(PackedVector2Array([Vector2(8, 20), Vector2(36, 10), Vector2(64, 20), Vector2(92, 10), Vector2(92, 80), Vector2(64, 90), Vector2(36, 80), Vector2(8, 90)]), Color("#A5D6A7"))
			ci.draw_colored_polygon(PackedVector2Array([Vector2(36, 10), Vector2(64, 20), Vector2(64, 90), Vector2(36, 80)]), Color("#81C784"))
			ci.draw_polyline(PackedVector2Array([Vector2(16, 78), Vector2(34, 56), Vector2(58, 60), Vector2(70, 36), Vector2(86, 24)]), Color("#455A64"), 8, true)
			ci.draw_polyline(PackedVector2Array([Vector2(16, 78), Vector2(34, 56), Vector2(58, 60), Vector2(70, 36), Vector2(86, 24)]), Color("#FFFFFF"), 2, true)
		"shop":
			ci.draw_rect(Rect2(14, 44, 72, 46), Color("#FFE0B2"))
			ci.draw_rect(Rect2(30, 56, 40, 34), Color("#8D6E63"))
			for i in 5:
				ci.draw_rect(Rect2(8 + i * 17, 20, 17, 24), Color("#E74C3C") if i % 2 == 0 else W)
			ci.draw_rect(Rect2(8, 14, 84, 8), Color("#C0392B"))
		"profile":
			rounded_rect(ci, Rect2(8, 18, 84, 66), 10, Color("#64B5F6"))
			ci.draw_rect(Rect2(40, 8, 20, 14), Color("#78909C"))
			ci.draw_circle(Vector2(32, 44), 11, Color("#FFE0B2"))
			ci.draw_rect(Rect2(20, 56, 24, 18), Color("#1F5FBF"))
			for i in 3:
				ci.draw_rect(Rect2(52, 34 + i * 14, 32, 6), W)
		"back":
			ci.draw_polyline(PackedVector2Array([Vector2(62, 18), Vector2(32, 50), Vector2(62, 82)]), W, 16, true)
		"restart":
			ci.draw_arc(Vector2(50, 52), 30, -PI * 0.15, PI * 1.55, 32, W, 12, true)
			ci.draw_colored_polygon(PackedVector2Array([Vector2(72, 14), Vector2(86, 44), Vector2(56, 40)]), W)
		"undo":
			ci.draw_arc(Vector2(54, 58), 28, -PI * 0.9, PI * 0.5, 28, W, 12, true)
			ci.draw_colored_polygon(PackedVector2Array([Vector2(8, 42), Vector2(36, 24), Vector2(36, 58)]), W)
		"rules":
			rounded_rect(ci, Rect2(18, 14, 64, 78), 8, Color("#FFF8E1"))
			ci.draw_rect(Rect2(36, 8, 28, 14), Color("#90A4AE"))
			for i in 4:
				ci.draw_circle(Vector2(30, 36 + i * 14), 3.5, Color("#7E57C2"))
				ci.draw_rect(Rect2(38, 33 + i * 14, 34, 6), Color("#B39DDB"))
		"lock":
			ci.draw_arc(Vector2(50, 40), 20, PI, TAU, 20, Color("#90A4AE"), 10, true)
			ci.draw_line(Vector2(30, 40), Vector2(30, 52), Color("#90A4AE"), 10)
			ci.draw_line(Vector2(70, 40), Vector2(70, 52), Color("#90A4AE"), 10)
			rounded_rect(ci, Rect2(20, 48, 60, 44), 8, Color("#607D8B"))
			ci.draw_circle(Vector2(50, 66), 7, Color("#263238"))
			ci.draw_rect(Rect2(47, 66, 6, 14), Color("#263238"))
		"shield", "badge":
			var sh := PackedVector2Array([Vector2(50, 6), Vector2(90, 20), Vector2(84, 62), Vector2(50, 94), Vector2(16, 62), Vector2(10, 20)])
			ci.draw_colored_polygon(sh, Color("#C98A0B"))
			var sh2 := PackedVector2Array()
			for p in sh:
				sh2.append(Vector2(50, 50) + (p - Vector2(50, 50)) * 0.8)
			ci.draw_colored_polygon(sh2, Color("#FFC93C"))
			ci.draw_colored_polygon(star_points(Vector2(50, 48), 18, 8), Color("#FFF3C4"))
		"gear":
			for i in 8:
				var a := i * TAU / 8.0
				ci.draw_line(Vector2(50, 50), Vector2(50, 50) + Vector2(cos(a), sin(a)) * 42, W, 16)
			ci.draw_circle(Vector2(50, 50), 32, W)
			ci.draw_circle(Vector2(50, 50), 13, Color("#1F5FBF"))
		"sound_on", "sound_off":
			ci.draw_colored_polygon(PackedVector2Array([Vector2(12, 38), Vector2(30, 38), Vector2(52, 18), Vector2(52, 82), Vector2(30, 62), Vector2(12, 62)]), W)
			if k == "sound_on":
				ci.draw_arc(Vector2(52, 50), 18, -0.9, 0.9, 12, W, 7, true)
				ci.draw_arc(Vector2(52, 50), 32, -0.9, 0.9, 16, W, 7, true)
			else:
				ci.draw_line(Vector2(62, 34), Vector2(90, 66), Color("#FF8A80"), 9)
				ci.draw_line(Vector2(90, 34), Vector2(62, 66), Color("#FF8A80"), 9)
		"play":
			ci.draw_colored_polygon(PackedVector2Array([Vector2(28, 14), Vector2(86, 50), Vector2(28, 86)]), W)
		"magnifier":
			ci.draw_line(Vector2(62, 62), Vector2(90, 90), Color("#8D6E63"), 14)
			ci.draw_circle(Vector2(42, 42), 30, Color("#B3E5FC"))
			ci.draw_arc(Vector2(42, 42), 30, 0, TAU, 32, Color("#5D4037"), 8, true)
			ci.draw_circle(Vector2(32, 32), 8, Color(1, 1, 1, 0.8))
		"crown", "vip":
			ci.draw_colored_polygon(PackedVector2Array([Vector2(10, 78), Vector2(14, 28), Vector2(34, 50), Vector2(50, 16), Vector2(66, 50), Vector2(86, 28), Vector2(90, 78)]), Color("#FFC93C"))
			ci.draw_rect(Rect2(10, 76, 80, 12), Color("#C98A0B"))
			for p in [Vector2(14, 28), Vector2(50, 16), Vector2(86, 28)]:
				ci.draw_circle(p, 7, Color("#E74C3C"))
		"noads":
			ci.draw_circle(Vector2(50, 50), 42, Color("#E74C3C"))
			ci.draw_circle(Vector2(50, 50), 32, W)
			ci.draw_line(Vector2(24, 24), Vector2(76, 76), Color("#E74C3C"), 10)
		"video":
			rounded_rect(ci, Rect2(8, 22, 84, 56), 12, Color("#E74C3C"))
			ci.draw_colored_polygon(PackedVector2Array([Vector2(40, 36), Vector2(64, 50), Vector2(40, 64)]), W)
		"check":
			ci.draw_polyline(PackedVector2Array([Vector2(16, 52), Vector2(40, 76), Vector2(86, 24)]), W, 14, true)
		"close":
			ci.draw_line(Vector2(22, 22), Vector2(78, 78), W, 14)
			ci.draw_line(Vector2(78, 22), Vector2(22, 78), W, 14)
		"flame":
			ci.draw_colored_polygon(PackedVector2Array([Vector2(50, 6), Vector2(78, 46), Vector2(80, 70), Vector2(64, 92), Vector2(36, 92), Vector2(20, 70), Vector2(24, 44), Vector2(38, 58)]), Color("#FF7043"))
			ci.draw_colored_polygon(PackedVector2Array([Vector2(50, 42), Vector2(64, 66), Vector2(58, 88), Vector2(42, 88), Vector2(36, 68)]), Color("#FFCA28"))
		"calendar":
			rounded_rect(ci, Rect2(10, 18, 80, 74), 10, W)
			ci.draw_rect(Rect2(10, 18, 80, 22), Color("#E74C3C"))
			for r in 2:
				for c in 3:
					ci.draw_rect(Rect2(22 + c * 22, 50 + r * 18, 12, 10), Color("#90A4AE"))
		"chief", "detective", "avatar":
			IconRect.paint_face(ci, k == "chief")
		"music", "music_off":
			ci.draw_line(Vector2(38, 22), Vector2(78, 14), W, 9)
			ci.draw_line(Vector2(38, 22), Vector2(38, 70), W, 7)
			ci.draw_line(Vector2(78, 14), Vector2(78, 62), W, 7)
			ci.draw_circle(Vector2(30, 72), 11, W)
			ci.draw_circle(Vector2(70, 64), 11, W)
			if k == "music_off":
				ci.draw_line(Vector2(14, 86), Vector2(88, 12), Color("#2B1B33"), 14)
				ci.draw_line(Vector2(14, 86), Vector2(88, 12), Color("#FF5A5F"), 8)
		"skull":
			ci.draw_circle(Vector2(50, 44), 36, W)
			ci.draw_rect(Rect2(32, 62, 36, 24), W)
			ci.draw_circle(Vector2(36, 44), 11, Color("#2B1B33"))
			ci.draw_circle(Vector2(64, 44), 11, Color("#2B1B33"))
			ci.draw_colored_polygon(PackedVector2Array([Vector2(50, 54), Vector2(44, 66), Vector2(56, 66)]), Color("#2B1B33"))
			for i in 3:
				ci.draw_rect(Rect2(38 + i * 9, 76, 4, 10), Color("#2B1B33"))
		"skip":
			ci.draw_colored_polygon(PackedVector2Array([Vector2(12, 18), Vector2(52, 50), Vector2(12, 82)]), W)
			ci.draw_colored_polygon(PackedVector2Array([Vector2(46, 18), Vector2(86, 50), Vector2(46, 82)]), W)
			ci.draw_rect(Rect2(84, 18, 8, 64), W)
		"door":
			PlayerArt.paint_door(ci, Rect2(22, 6, 56, 90), Color("#2B1B33"), Color("#FF8A3D"), 0.0)
		"eye":
			ci.draw_colored_polygon(PackedVector2Array([Vector2(6, 50), Vector2(30, 26), Vector2(70, 26), Vector2(94, 50), Vector2(70, 74), Vector2(30, 74)]), W)
			ci.draw_circle(Vector2(50, 50), 18, Color("#FF5A5F"))
			ci.draw_circle(Vector2(50, 50), 8, Color("#2B1B33"))
		"pause":
			ci.draw_rect(Rect2(26, 18, 16, 64), W)
			ci.draw_rect(Rect2(58, 18, 16, 64), W)
		"share":
			for p in [Vector2(28, 50), Vector2(72, 24), Vector2(72, 76)]:
				ci.draw_circle(p, 13, W)
			ci.draw_line(Vector2(28, 50), Vector2(72, 24), W, 7)
			ci.draw_line(Vector2(28, 50), Vector2(72, 76), W, 7)
		"skin":
			PlayerArt.paint_player(ci, Vector2(50, 92), Vector2(1.6, 1.6), GameManager.skin, 1, 0.0)
		_:
			if k.begins_with("skin_"):
				PlayerArt.paint_player(ci, Vector2(50, 92), Vector2(1.6, 1.6), k.substr(5), 1, 0.0)
			else:
				ci.draw_circle(Vector2(50, 50), 40, dark)


static func paint_face(ci: CanvasItem, mustache: bool) -> void:
	ci.draw_circle(Vector2(50, 50), 48, Color("#BBDEFB"))
	ci.draw_colored_polygon(PackedVector2Array([Vector2(18, 98), Vector2(24, 78), Vector2(76, 78), Vector2(82, 98)]), Color("#1F5FBF"))
	ci.draw_colored_polygon(PackedVector2Array([Vector2(44, 78), Vector2(56, 78), Vector2(50, 94)]), Color("#263238"))
	ci.draw_circle(Vector2(50, 54), 24, Color("#FFD7B0"))
	ci.draw_circle(Vector2(41, 52), 3.5, Color("#263238"))
	ci.draw_circle(Vector2(59, 52), 3.5, Color("#263238"))
	if mustache:
		ci.draw_colored_polygon(PackedVector2Array([Vector2(36, 66), Vector2(50, 61), Vector2(64, 66), Vector2(58, 69), Vector2(50, 66), Vector2(42, 69)]), Color("#5D4037"))
	else:
		ci.draw_arc(Vector2(50, 60), 9, 0.3, PI - 0.3, 10, Color("#A1584A"), 3, true)
	# cap
	ci.draw_colored_polygon(PackedVector2Array([Vector2(22, 40), Vector2(28, 20), Vector2(50, 12), Vector2(72, 20), Vector2(78, 40)]), Color("#1A3A7A"))
	ci.draw_rect(Rect2(22, 38, 56, 8), Color("#102A5A"))
	ci.draw_colored_polygon(star_points(Vector2(50, 27), 7, 3), Color("#FFC93C"))

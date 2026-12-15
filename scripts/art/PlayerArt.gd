class_name PlayerArt
extends RefCounted
## Procedural art: the player (with skins), doors and saws. Shared by the room view,
## the skin shop and icons, so a PNG pass later only needs to swap these functions.


static func rounded(ci: CanvasItem, r: Rect2, rad: float, col: Color) -> void:
	rad = minf(rad, minf(r.size.x, r.size.y) / 2.0)
	ci.draw_rect(Rect2(r.position + Vector2(rad, 0), r.size - Vector2(rad * 2, 0)), col)
	ci.draw_rect(Rect2(r.position + Vector2(0, rad), r.size - Vector2(0, rad * 2)), col)
	for p in [r.position + Vector2(rad, rad), Vector2(r.end.x - rad, r.position.y + rad), Vector2(r.position.x + rad, r.end.y - rad), r.end - Vector2(rad, rad)]:
		ci.draw_circle(p, rad, col)


## Draws the player standing with feet centred on `foot`. `squash` stretches the body.
static func paint_player(ci: CanvasItem, foot: Vector2, squash: Vector2, skin_id: String, facing: int, t: float, alpha: float = 1.0) -> void:
	var sk: Dictionary = GameManager.SKINS.get(skin_id, GameManager.SKINS["blob"])
	var body := Color(sk["body"])
	var acc := Color(sk["accent"])
	body.a = alpha
	acc.a = alpha
	var w := 34.0 * squash.x
	var h := 46.0 * squash.y
	var r := Rect2(foot.x - w / 2.0, foot.y - h, w, h)
	var outline := Color(0.08, 0.05, 0.1, alpha)
	var style: String = sk["style"]
	# accessories behind the body
	match style:
		"ears":
			for sx in [-1.0, 1.0]:
				var b := Vector2(foot.x + sx * w * 0.28, r.position.y + 4)
				ci.draw_colored_polygon(PackedVector2Array([b + Vector2(-8, 4), b + Vector2(sx * 4, -14), b + Vector2(8, 4)]), outline)
				ci.draw_colored_polygon(PackedVector2Array([b + Vector2(-5, 3), b + Vector2(sx * 3, -10), b + Vector2(5, 3)]), body)
		"horns":
			for sx in [-1.0, 1.0]:
				var b := Vector2(foot.x + sx * w * 0.3, r.position.y + 5)
				ci.draw_colored_polygon(PackedVector2Array([b + Vector2(-5, 2), b + Vector2(sx * 7, -14), b + Vector2(5, 2)]), acc)
		"antenna":
			ci.draw_line(Vector2(foot.x, r.position.y), Vector2(foot.x, r.position.y - 12), acc, 3)
			ci.draw_circle(Vector2(foot.x, r.position.y - 13), 4.5, acc)
	rounded(ci, r.grow(3), 14 * squash.x, outline)
	if style == "ghost":
		rounded(ci, r, 13 * squash.x, body)
		var wy := r.end.y - 4
		for i in 4:
			ci.draw_circle(Vector2(r.position.x + w * (0.125 + i * 0.25), wy + sin(t * 8.0 + i) * 2.0), w * 0.13, body)
	else:
		rounded(ci, r, 13 * squash.x, body)
		# belly highlight
		rounded(ci, Rect2(r.position.x + w * 0.18, r.position.y + h * 0.5, w * 0.64, h * 0.36), 8, body.lightened(0.18))
	if style == "frog":
		for sx in [-1.0, 1.0]:
			ci.draw_circle(Vector2(foot.x + sx * w * 0.26, r.position.y + 2), 8, outline)
			ci.draw_circle(Vector2(foot.x + sx * w * 0.26, r.position.y + 2), 6, body)
	# eyes (look where you're going)
	var ey := r.position.y + h * 0.34
	var look := float(facing) * 3.0
	for sx in [-1.0, 1.0]:
		var ec := Vector2(foot.x + sx * w * 0.2 + look * 0.6, ey - (h * 0.18 if style == "frog" else 0.0))
		ci.draw_circle(ec, 6.5, Color(1, 1, 1, alpha))
		ci.draw_circle(ec + Vector2(look * 0.6, 1), 3.6, Color(0.08, 0.05, 0.1, alpha))
	match style:
		"band":
			ci.draw_rect(Rect2(r.position.x, ey - 11, w, 5), acc)
			var tail := Vector2(foot.x - float(facing) * w * 0.5, ey - 9)
			ci.draw_line(tail, tail + Vector2(-float(facing) * 12, 6 + sin(t * 10.0) * 3.0), acc, 4)
		"crown":
			var cy := r.position.y - 2
			ci.draw_colored_polygon(PackedVector2Array([Vector2(foot.x - 12, cy), Vector2(foot.x - 12, cy - 12), Vector2(foot.x - 5, cy - 5), Vector2(foot.x, cy - 14), Vector2(foot.x + 5, cy - 5), Vector2(foot.x + 12, cy - 12), Vector2(foot.x + 12, cy)]), acc)
		"plain":
			ci.draw_arc(Vector2(foot.x + look * 0.6, ey + 11), 5, 0.2, PI - 0.2, 8, Color(0.08, 0.05, 0.1, alpha), 2.5)
	# cheeks
	if style in ["plain", "cat", "imp"]:
		for sx in [-1.0, 1.0]:
			ci.draw_circle(Vector2(foot.x + sx * w * 0.32 + look * 0.5, ey + 9), 3.5, Color(1, 0.45, 0.5, 0.45 * alpha))


## Exit door. `teeth` turns it into the biting fake door.
static func paint_door(ci: CanvasItem, r: Rect2, frame: Color, panel: Color, glow: float, teeth: bool = false) -> void:
	var arch := r.size.x / 2.0
	var body := Rect2(r.position + Vector2(0, arch), r.size - Vector2(0, arch))
	ci.draw_circle(r.position + Vector2(arch, arch), arch, frame)
	ci.draw_rect(body, frame)
	var inner := r.grow(-r.size.x * 0.14)
	var ia := inner.size.x / 2.0
	ci.draw_circle(inner.position + Vector2(ia, ia), ia, panel)
	ci.draw_rect(Rect2(inner.position + Vector2(0, ia), Vector2(inner.size.x, r.end.y - inner.position.y - ia)), panel)
	if glow > 0.0:
		ci.draw_circle(r.get_center(), r.size.y * 0.7, Color(1, 1, 0.8, 0.15 * glow))
	if teeth:
		var y0 := inner.position.y + ia
		var n := 4
		var tw := inner.size.x / n
		for i in n:
			var x0 := inner.position.x + i * tw
			ci.draw_colored_polygon(PackedVector2Array([Vector2(x0, y0), Vector2(x0 + tw, y0), Vector2(x0 + tw / 2.0, y0 + tw * 1.2)]), Color.WHITE)
			ci.draw_colored_polygon(PackedVector2Array([Vector2(x0, r.end.y), Vector2(x0 + tw, r.end.y), Vector2(x0 + tw / 2.0, r.end.y - tw * 1.2)]), Color.WHITE)
		ci.draw_circle(Vector2(inner.get_center().x - 7, y0 - 8), 4, Color("#FFEB3B"))
		ci.draw_circle(Vector2(inner.get_center().x + 7, y0 - 8), 4, Color("#FFEB3B"))
	else:
		ci.draw_circle(Vector2(inner.end.x - inner.size.x * 0.22, inner.position.y + inner.size.y * 0.62), maxf(2.5, r.size.x * 0.06), frame)


static func paint_saw(ci: CanvasItem, c: Vector2, r: float, spin: float, col: Color) -> void:
	var pts := PackedVector2Array()
	var n := 12
	for i in n * 2:
		var a := spin + i * PI / n
		pts.append(c + Vector2(cos(a), sin(a)) * (r if i % 2 == 0 else r * 0.78))
	ci.draw_colored_polygon(pts, col)
	ci.draw_circle(c, r * 0.55, col.lightened(0.35))
	ci.draw_circle(c, r * 0.18, col)

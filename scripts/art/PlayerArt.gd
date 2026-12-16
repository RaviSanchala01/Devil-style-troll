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


## Draws the player (the bold stickman) standing idle with feet on `foot`.
## `squash` is the menu size (1 = about 44 px tall, so icon layouts keep their size).
static func paint_player(ci: CanvasItem, foot: Vector2, squash: Vector2, skin_id: String, facing: int, t: float, alpha: float = 1.0) -> void:
	StickmanPuppet.paint_idle(ci, foot, squash * (44.0 / 68.0), skin_id, facing, t, alpha)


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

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
static func _rbox(ci: CanvasItem, r: Rect2, col: Color, rad: float, top_only := false, border := 0.0, bcol := Color.BLACK) -> void:
	var sb := StyleBoxFlat.new()
	sb.bg_color = col
	sb.corner_radius_top_left = int(rad)
	sb.corner_radius_top_right = int(rad)
	if not top_only:
		sb.corner_radius_bottom_left = int(rad)
		sb.corner_radius_bottom_right = int(rad)
	if border > 0.0:
		sb.set_border_width_all(int(border))
		sb.border_color = bcol
	sb.anti_aliasing = true
	ci.draw_style_box(sb, r)


## A real-looking door: frame + lintel, wooden slab with 2 inset panels, hinges, gold knob,
## doorstep, (glow > 0) a soft halo. Fake doors use the same art.
static func paint_door(ci: CanvasItem, r: Rect2, frame: Color, panel: Color, glow: float, teeth: bool = false) -> void:
	var w := r.size.x
	var u := w / 52.0                              # 1 unit at the normal in-game size
	var ink := frame.darkened(0.35)
	if glow > 0.0:
		ci.draw_circle(r.get_center(), r.size.y * 0.75, Color(1, 0.95, 0.7, 0.10 * glow))
	# doorstep
	_rbox(ci, Rect2(r.position.x - 6 * u, r.end.y - 6 * u, w + 12 * u, 7 * u), frame.lightened(0.12), 3 * u)
	# frame (rounded top) + lintel
	var fr := Rect2(r.position.x, r.position.y, w, r.size.y - 5 * u)
	_rbox(ci, fr, frame, w * 0.32, true)
	_rbox(ci, Rect2(r.position.x - 4 * u, r.position.y + w * 0.10, w + 8 * u, 6 * u), frame.lightened(0.18), 3 * u)
	# opening
	var op := fr.grow_individual(-6 * u, -9 * u, -6 * u, 0)
	var rad := op.size.x * 0.28
	# slab (identical on real and fake doors: no tells beyond the old soft glow)
	var slab := op
	_rbox(ci, slab, panel, rad, true, 2.0 * u, ink)
	if teeth:
		var y0 := slab.position.y + slab.size.y * 0.30
		var n := 4
		var tw := slab.size.x / n
		ci.draw_rect(Rect2(slab.position.x + 2 * u, y0, slab.size.x - 4 * u, slab.end.y - y0), Color(0.1, 0.03, 0.05))
		for i in n:
			var x0 := slab.position.x + i * tw
			ci.draw_colored_polygon(PackedVector2Array([Vector2(x0, y0), Vector2(x0 + tw, y0), Vector2(x0 + tw / 2.0, y0 + tw * 1.2)]), Color.WHITE)
			ci.draw_colored_polygon(PackedVector2Array([Vector2(x0, slab.end.y), Vector2(x0 + tw, slab.end.y), Vector2(x0 + tw / 2.0, slab.end.y - tw * 1.2)]), Color.WHITE)
		ci.draw_circle(Vector2(slab.get_center().x - 7 * u, y0 - 9 * u), 4 * u, Color("#FFEB3B"))
		ci.draw_circle(Vector2(slab.get_center().x + 7 * u, y0 - 9 * u), 4 * u, Color("#FFEB3B"))
		return
	# two inset panels
	var pw := slab.size.x - 14 * u
	var px := slab.position.x + 7 * u
	var top_h := slab.size.y * 0.36
	var pcol := panel.darkened(0.16)
	_rbox(ci, Rect2(px, slab.position.y + 9 * u, pw, top_h), pcol, 4 * u, false, 1.5 * u, panel.darkened(0.3))
	_rbox(ci, Rect2(px, slab.position.y + 9 * u + top_h + 6 * u, pw, slab.size.y - top_h - 23 * u), pcol, 4 * u, false, 1.5 * u, panel.darkened(0.3))
	# hinges
	for hy in [0.2, 0.75]:
		ci.draw_rect(Rect2(slab.position.x - 1 * u, slab.position.y + slab.size.y * hy, 4 * u, 7 * u), ink)
	# gold knob
	var kc := Vector2(slab.end.x - 8 * u, slab.position.y + slab.size.y * 0.56)
	ci.draw_circle(kc, 4.6 * u, ink)
	ci.draw_circle(kc, 3.4 * u, Color("#FFC93C"))
	ci.draw_circle(kc + Vector2(-1, -1) * u, 1.2 * u, Color(1, 1, 1, 0.8))


static func paint_saw(ci: CanvasItem, c: Vector2, r: float, spin: float, col: Color) -> void:
	var pts := PackedVector2Array()
	var n := 12
	for i in n * 2:
		var a := spin + i * PI / n
		pts.append(c + Vector2(cos(a), sin(a)) * (r if i % 2 == 0 else r * 0.78))
	ci.draw_colored_polygon(pts, col)
	ci.draw_circle(c, r * 0.55, col.lightened(0.35))
	ci.draw_circle(c, r * 0.18, col)

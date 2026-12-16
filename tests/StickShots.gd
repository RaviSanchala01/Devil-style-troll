extends Node2D
## Visual check of the stickman: xvfb-run godot --path . res://tests/StickShots.tscn -- /out.png

var sticks := []

func _ready() -> void:
	var bg := ColorRect.new()
	bg.color = Color("#F6B26B")
	bg.size = Vector2(1920, 1080)
	add_child(bg)
	var plat := ColorRect.new()
	plat.color = Color("#3B2A3F")
	plat.position = Vector2(0, 600)
	plat.size = Vector2(1920, 480)
	add_child(plat)
	var states := [["idle", Vector2.ZERO, true], ["run", Vector2(330, 0), true], ["run2", Vector2(330, 0), true],
		["rise", Vector2(200, -800), false], ["fall", Vector2(100, 1000), false], ["ninja", Vector2(330, 0), true],
		["imp", Vector2.ZERO, true], ["gold", Vector2(-330, 0), true]]
	for i in states.size():
		var s := StickmanVisuals.new()
		s.auto_drive = false
		s.scale = Vector2(3, 3)
		s.position = Vector2(140 + i * 230, 600 if i % 2 == 0 else 1000)
		s.skin_id = {"ninja": "ninja", "imp": "imp", "gold": "gold"}.get(states[i][0], "blob")
		add_child(s)
		s._t = 0.1 * i + (0.09 if states[i][0] == "run2" else 0.0)
		s.drive(states[i][1], states[i][2], 0.0)
		s._was_floor = states[i][2]
		sticks.append(s)
	var d := StickmanVisuals.new()
	d.auto_drive = false
	d.scale = Vector2(3, 3)
	d.position = Vector2(1840, 600)
	add_child(d)
	await get_tree().create_timer(0.3).timeout
	d.die(self)
	await get_tree().create_timer(0.25).timeout
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(OS.get_cmdline_user_args()[0])
	get_tree().quit()

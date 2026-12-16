extends SceneTree
## godot --headless --path . -s tests/Trace.gd -- 27   (prints the bot's path every 0.1 s)

func _init() -> void:
	var a := OS.get_cmdline_user_args()
	var lv := Levels.get_level(int(a[0])) if a.size() == 1 else RoomGen._build(int(a[0]), int(a[1]), true)
	for r in lv["map"]:
		print(r)
	print(lv["solve"])
	var w := World.new()
	w.setup(lv, 99)
	var b := Bot.new(lv["solve"])
	var k := 0
	while k < 40 * 120 and not w.dead and not w.won:
		b.think(w)
		w.step(b.dir, b.jump)
		if k % 12 == 0:
			var c := w.center_tiles()
			print("t=%.1f st%d x=%.2f y=%.2f vx=%.0f vy=%.0f g=%s dir=%d j=%s" % [w.time, b.i, c.x, c.y, w.vel.x, w.vel.y, w.on_ground, b.dir, b.jump])
		k += 1
	print("won=", w.won, " dead=", w.dead, " ", w.death_cause)
	quit()

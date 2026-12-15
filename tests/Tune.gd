extends SceneTree
## Timing search for one room: godot --headless --path . -s tests/Tune.gd -- 15

func _init() -> void:
	var n := int(OS.get_cmdline_user_args()[0])
	var lv := Levels.get_level(n)
	for w10 in range(0, 40, 1):
		for d in [1.6, 2.0, 2.4]:
			for w2 in [0.0, 0.3, 0.6, 1.0, 1.4]:
				var sc := [["wait", w10 / 10.0], ["dodge", "a", d, 14.0], ["wait", w2], ["dodge", "b", d, 26.0], ["go", 29.5]]
				var r := Bot.play(lv, sc, 99)
				if r["won"]:
					var m := World.mirror_level(lv.merged({"solve": sc}, true))
					print(JSON.stringify(sc), " mirror=", Bot.play(m, m["solve"], 99)["won"])
	quit()

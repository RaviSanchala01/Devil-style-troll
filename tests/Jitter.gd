extends SceneTree
## Human-ish timing check: replays each solve 20x with random 0-3 tick input lag.

func _init() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	for lv in Levels.all():
		var wins := 0
		for k in 20:
			var w := World.new()
			w.setup(lv, 99)
			var b := Bot.new(lv["solve"])
			var hist := []
			var lag := 0
			for i in 40 * 120:
				b.think(w)
				hist.append([b.dir, b.jump])
				if i % 30 == 0:
					lag = rng.randi_range(0, 3)
				var idx: int = max(0, hist.size() - 1 - lag)
				w.step(hist[idx][0], hist[idx][1])
				if w.won or w.dead:
					break
			if w.won:
				wins += 1
			elif OS.get_cmdline_user_args().has("-v"):
				print("   L%d fail %s at %s step %d" % [lv["n"], w.death_cause, w.center_tiles(), b.i])
		print("L%02d %-22s %2d/20" % [lv["n"], lv["name"], wins])
	quit()

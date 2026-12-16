extends SceneTree
## Endless generator check: godot --headless --path . -s tests/Gen.gd -- 31 60

func _init() -> void:
	var a := OS.get_cmdline_user_args()
	var lo := int(a[0]) if a.size() > 0 else 31
	var hi := int(a[1]) if a.size() > 1 else 50
	var total := 0.0
	var worst := 0.0
	for n in range(lo, hi + 1):
		var t0 := Time.get_ticks_msec()
		var lv := RoomGen.make(n, RoomGen.is_hard(n))
		var ms := Time.get_ticks_msec() - t0
		total += ms
		worst = maxf(worst, ms)
		print("%3d %s attempt=%2d %5dms %-28s %s" % [n, "HARD" if lv["hard"] else "    ", lv["attempt"], ms, lv["name"], ",".join(PackedStringArray(lv["modules"]))])
	print("avg %.0f ms, worst %.0f ms" % [total / (hi - lo + 1), worst])
	quit()

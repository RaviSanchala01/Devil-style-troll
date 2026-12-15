extends SceneTree
## Level lab: godot --headless --path . -s tests/Lab.gd -- [level numbers]
## Plays each room's solve script (all troll phases on) and its naive script.

func _init() -> void:
	var only := []
	for a in OS.get_cmdline_user_args():
		if a.is_valid_int():
			only.append(int(a))
	var bad := 0
	for lv in Levels.all():
		var n: int = lv["n"]
		if not only.is_empty() and not only.has(n):
			continue
		var r := Bot.play(lv, lv.get("solve", []), 99)
		var d := Levels.find_char(lv, "D")
		var naive: Array = lv.get("naive", [["go", d.x + 0.5]])
		var r0 := Bot.play(lv, naive, 0, 20.0)
		var m := World.mirror_level(lv)
		var rm := Bot.play(m, m.get("solve", []), 99)
		var ok: bool = r["won"] and not r0["won"] and rm["won"]
		if not ok:
			bad += 1
		print("%s L%02d %-24s solve=%s naive=%s mirror=%s" % ["ok  " if ok else "FAIL", n, lv["name"], _s(r), _s(r0), _s(rm)])
	print("bad=", bad)
	quit(1 if bad > 0 else 0)


func _s(r: Dictionary) -> String:
	if r["won"]:
		return "WIN(%.1fs)" % r["time"]
	if r["dead"]:
		return "died:%s@(%.1f,%.1f)st%d" % [r["cause"], r["x"], r["y"], r["step"]]
	return "stuck@(%.1f,%.1f)st%d" % [r["x"], r["y"], r["step"]]

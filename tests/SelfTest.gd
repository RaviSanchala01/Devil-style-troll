extends Node
## Automated test. Run:  godot --headless --path . -- --selftest --offline
## Screenshots (xvfb):   godot --path . -- --selftest --offline --shots=/abs/out/dir
## Proves every room is beatable (bot), that each troll really gets a first-timer, that the
## mirrored daily rooms work, plus economy, studio rules, Live Ops resolver and the real UI.

var main: Node
var errors: Array[String] = []
var shots_dir := ""
var _ui_done := false


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--shots="):
			shots_dir = a.substr(8)
	_run.call_deferred()


func check(cond: bool, msg: String) -> void:
	if cond:
		print("  ok   ", msg)
	else:
		print("  FAIL ", msg)
		errors.append(msg)


func frames(n: int = 3) -> void:
	for i in n:
		await get_tree().process_frame


func shot(shot_name: String) -> void:
	if shots_dir == "":
		return
	await frames(6)
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	img.save_png(shots_dir.path_join(shot_name + ".png"))
	print("  shot ", shot_name)


## Fresh player: progress AND purchases cleared (reset_progress keeps purchases on purpose).
func _fresh() -> void:
	GameManager.reset_progress()
	GameManager.is_payer = false
	GameManager.no_ads = false
	GameManager.starter_bought = false
	GameManager.owned_skins = ["blob"]
	GameManager.skin = "blob"
	GameManager.login["last_date"] = GameManager.today()   # skip the login modal for a deterministic flow
	GameManager.save_game()


func _run() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--storeshots="):
			await _store_shots(a.substr(13))
			get_tree().quit(0)
			return
		if a.begins_with("--clips="):   # --clips=13:naive:3.5,7:solve:6  (record with --write-movie)
			MusicManager.set_on(false)   # sound effects only; the video gets one continuous music track
			MusicManager.make_stream(MusicManager.render()).save_to_wav("/tmp/trickdoor-music-loop.wav")
			for spec in a.substr(8).split(","):
				var p := spec.split(":")
				await _clip(int(p[0]), p[1], float(p[2]))
			get_tree().quit(0)
			return
		if a.begins_with("--roomshots="):   # --roomshots=/dir:34,35,37  (start + halfway + 85% of each)
			var parts := a.substr(12).split(":")
			shots_dir = parts[0]
			GameManager.unlocked = 99
			var fr := [0.02, 0.5, 0.85]
			if parts.size() > 2:   # optional custom fractions: /dir:13,23:0.1,0.12,0.27
				fr = []
				for v in parts[2].split(","):
					fr.append(float(v))
			for n in parts[1].split(","):
				for f in fr:
					await _room_shot_frac(int(n), f, "room%s_%02d" % [n, int(f * 100)])
			get_tree().quit(0)
			return
	print("== Trick Door self-test ==")
	_fresh()
	_test_physics()
	_test_levels()
	_test_endless()
	_test_economy()
	_test_studio()
	_test_resolver()
	_test_music()
	await _test_ui()
	check(_ui_done, "UI test ran to the end (no script errors)")
	print("== %s (%d failures) ==" % ["PASS" if errors.is_empty() else "FAIL", errors.size()])
	for e in errors:
		print("   - ", e)
	_fresh()
	get_tree().quit(0 if errors.is_empty() else 1)


# --- Engine -------------------------------------------------------------------
func _flat_room() -> Dictionary:
	var lv := {"name": "test", "map": Levels.room(["..P..........................D..", Levels.F, Levels.F, Levels.F])}
	return lv


func _test_physics() -> void:
	print("-- physics")
	var w := World.new()
	w.setup(_flat_room())
	for i in 30:
		w.step(0, false)
	check(w.on_ground and not w.dead, "player stands on the floor")
	var y0 := w.pos.y
	var top := y0
	for i in 120:
		w.step(0, true)
		top = minf(top, w.pos.y)
	var h := (y0 - top) / World.T
	check(h > 2.3 and h < 2.8, "full jump is about 2.5 tiles (%.2f)" % h)
	w.setup(_flat_room())
	w.step(0, false)
	var y1 := w.pos.y
	w.step(0, true)
	var low := y1
	for i in 120:
		w.step(0, false)
		low = minf(low, w.pos.y)
	check((y1 - low) / World.T < 1.0, "tapping jump gives a small hop")
	w.setup(_flat_room())
	var x0 := w.pos.x
	for i in 120:
		w.step(1, false)
	check(absf((w.pos.x - x0) / World.T - 5.4) < 0.4, "runs about 5.5 tiles a second")
	for i in 2000:
		w.step(1, false)
		if w.won:
			break
	check(w.won, "walking into the door wins")
	# crushed by a moving block
	var crush := {"name": "c", "map": Levels.room(["..aa", "..P.", Levels.F]), "t": [{"start": true, "do": [["move", "a", 0, 1, 10]]}]}
	w.setup(crush)
	for i in 60:
		w.step(0, false)
	check(w.dead and w.death_cause == "crushed", "a block pressing you into the floor crushes you")


func _test_levels() -> void:
	print("-- rooms (%d)" % Levels.count())
	check(Levels.count() >= 30, "at least 30 rooms")
	var ok_shape := true
	for lv in Levels.all():
		var rows: Array = lv["map"]
		var p := 0
		var d := 0
		for r in rows:
			if str(r).length() != World.COLS:
				ok_shape = false
			p += str(r).count("P")
			d += str(r).count("D")
		if rows.size() != World.ROWS or p != 1 or d != 1:
			ok_shape = false
			print("     bad map: room ", lv["n"])
	check(ok_shape, "every map is 32x18 with one start and one door")
	var bad := []
	var naive_won := []
	var mirror_bad := []
	for lv in Levels.all():
		if not Bot.play(lv, lv["solve"], 99)["won"]:
			bad.append(lv["n"])
		var dp := Levels.find_char(lv, "D")
		if Bot.play(lv, lv.get("naive", [["go", dp.x + 0.5]]), 0, 20.0)["won"]:
			naive_won.append(lv["n"])
		var m := World.mirror_level(lv)
		if not Bot.play(m, m["solve"], 99)["won"]:
			mirror_bad.append(lv["n"])
	check(bad.is_empty(), "every room is beatable by its solution %s" % str(bad))
	check(naive_won.is_empty(), "every room trolls a first-timer %s" % str(naive_won))
	check(mirror_bad.is_empty(), "every mirrored (daily) room is beatable %s" % str(mirror_bad))
	# human-ish timing: 3 rooms per world replayed with random input lag
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	var shaky := []
	for n in [2, 7, 10, 14, 17, 20, 22, 27, 30]:
		var lv := Levels.get_level(n)
		var wins := 0
		for k in 6:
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
				var idx: int = maxi(0, hist.size() - 1 - lag)
				w.step(hist[idx][0], hist[idx][1])
				if w.won or w.dead:
					break
			wins += 1 if w.won else 0
		if wins < 5:
			shaky.append("%d:%d/6" % [n, wins])
	check(shaky.is_empty(), "rooms forgive sloppy timing %s" % str(shaky))
	# deaths change the room (troll phases)
	var phased := 0
	var ti := -1
	for n in range(1, Levels.count() + 1):
		var lvx: Dictionary = Levels.all()[n - 1]
		var ts: Array = lvx.get("t", [])
		for i in ts.size():
			if int(ts[i].get("deaths", 0)) == 1:
				phased = n
				ti = i
				break
		if phased > 0:
			break
	var lv6: Dictionary = Levels.all()[phased - 1]
	var w0 := World.new()
	w0.setup(lv6, 0)
	var w1 := World.new()
	w1.setup(lv6, 1)
	check(phased > 0 and not w0._trap_active(w0.traps[ti]) and w1._trap_active(w1.traps[ti]), "a room adds a new trap after the first death (%s)" % lv6.get("name", "?"))


func _first_generated() -> int:
	var n := 15
	while not Levels.is_generated(n) or Levels.is_hard(n):
		n += 1
	return n


func _test_endless() -> void:
	print("-- endless")
	check(Levels.is_hard(15) and Levels.is_hard(22) and Levels.is_hard(29) and Levels.is_hard(36) and not Levels.is_hard(16), "hard rooms at 15, then every 7th")
	check(Levels.handmade_index(14) == 14 and Levels.handmade_index(16) == 15 and Levels.handmade_index(33) == 30, "hand-made rooms fill the slots between hard rooms")
	check(Levels.is_generated(Levels.count() + Levels.hard_before(60) + 1) and Levels.is_generated(15) and not Levels.is_generated(34) and _first_generated() == 42, "after the hand-made rooms (and for every hard room) rooms are generated")
	var t0 := Time.get_ticks_msec()
	var bad := []
	var maps := {}
	for n in range(15, 60):
		if not Levels.is_generated(n):
			continue
		var lv := RoomGen.make(n, Levels.is_hard(n))
		if int(lv["attempt"]) < 0 or not Bot.play(lv, lv["solve"], 99, 70.0)["won"]:
			bad.append(n)
		maps[n] = lv["map"]
	var ms := Time.get_ticks_msec() - t0
	check(bad.is_empty(), "every generated room 15-59 is proven beatable %s" % str(bad))
	check(ms < 30000, "generation is fast enough (%d ms for %d rooms)" % [ms, maps.size()])
	var tower := RoomGen.make(36, true)
	var floors := 0
	for r in [5, 10, 15]:
		if str(tower["map"][r]).count("#") > 20:
			floors += 1
	check(tower["hard"] and floors == 3, "hard room 36 is a 3-floor tower")
	check(Levels.find_char(tower, "D").y < 6, "tower door is on the top floor")
	var g1 := _first_generated()
	check(RoomGen.make(g1, false)["map"] == maps[g1], "same room number = same room for everybody")
	var naive_ok := true
	for n in [_first_generated(), _first_generated() + 1, 47, 48]:
		var lv := RoomGen.make(n, Levels.is_hard(n))
		var d := Levels.find_char(lv, "D")
		if Bot.play(lv, [["go", d.x + 0.5]], 0, 25.0)["won"]:
			naive_ok = false
	check(naive_ok, "generated rooms troll a first-timer")


# --- Economy --------------------------------------------------------------------
func _test_economy() -> void:
	print("-- economy")
	_fresh()
	check(GameManager.stars_for_deaths(0) == 3 and GameManager.stars_for_deaths(3) == 3, "0-3 deaths = 3 stars")
	check(GameManager.stars_for_deaths(5) == 2 and GameManager.stars_for_deaths(12) == 1, "more deaths, fewer stars")
	var c0 := GameManager.coins
	GameManager.record_death("1")
	GameManager.record_death("1")
	check(GameManager.deaths_on("1") == 2 and GameManager.total_deaths == 2, "deaths are counted per room and in total")
	var r := GameManager.finish_level("1")
	check(r["stars"] == 3 and r["first"] and int(r["coins"]) == 60, "first clear: 3 stars, 30 + 3x10 coins")
	check(GameManager.coins == c0 + 60 and GameManager.unlocked == 2 and GameManager.deaths_on("1") == 0, "coins paid, next room unlocked, death counter reset")
	var r2 := GameManager.finish_level("1")
	check(int(r2["coins"]) == 10, "replay pays a small reward")
	var r3 := GameManager.finish_level("2", true)
	check(r3["skipped"] and r3["stars"] == 1 and int(r3["coins"]) == 0 and GameManager.unlocked == 3, "skip: 1 star, no coins, next room opens")
	var h0 := GameManager.hints
	check(GameManager.use_hint() and GameManager.hints == h0 - 1, "hint is spent")
	check(not GameManager.buy_skin("cat"), "can't buy a skin without enough coins")
	GameManager.add_coins(5000)
	check(GameManager.buy_skin("imp") and GameManager.skin == "imp", "buy + wear a skin")
	check(not GameManager.buy_skin("gold"), "Golden One is not for coins")
	# daily
	GameManager.unlocked = 5
	check(GameManager.daily_unlocked(), "daily opens after room 3")
	var dl := GameManager.daily_level()
	check(dl.get("mirrored", false) and Bot.play(dl, dl["solve"], 99)["won"], "today's daily room is a beatable mirror")
	GameManager.daily = {"last_done": "2000-01-01", "streak": 2, "best": 2}
	var dr := GameManager.finish_level("daily")
	check(GameManager.is_daily_done() and int(dr["coins"]) == 150, "daily pays 150 and is done for today")
	GameManager.daily = {"last_done": Time.get_date_string_from_unix_time(int(Time.get_unix_time_from_system()) - 86400), "streak": 2, "best": 2}
	var dr2 := GameManager.finish_level("daily")
	check(GameManager.daily_streak() == 3 and int(dr2["streak_bonus"]) == 100, "day-3 streak bonus")
	# login calendar
	GameManager.login = {"last_date": "", "day": 0}
	var li := GameManager.check_login_reward()
	check(int(li["day"]) == 1 and int(li["coins"]) == 40, "login day 1")
	var cc := GameManager.coins
	GameManager.claim_login_reward(li, 2)
	check(GameManager.coins == cc + 80 and GameManager.check_login_reward().is_empty(), "x2 claim, once a day")
	GameManager.reset_progress()
	GameManager.login["last_date"] = GameManager.today()


func _test_studio() -> void:
	print("-- studio rules")
	_fresh()
	GameManager.levels_played = 3
	check(Studio.should_ask_review(3), "review asked after the 3rd cleared room")
	check(not Studio.should_ask_review(1), "never after a 1-star (painful) clear")
	GameManager.levels_played = 9
	check(Studio.should_ask_review(2), "then every 6 rooms")
	GameManager.levels_played = 2
	check(not Studio.interstitial_allowed(false), "no full-screen ads in the first 3 rooms")
	GameManager.levels_played = 10
	Studio._last_fullscreen = -1.0e9
	check(Studio.interstitial_allowed(false), "full-screen ad allowed later")
	Studio._last_fullscreen = Studio._now()
	check(not Studio.interstitial_allowed(false), "60 s+ gap between full-screen ads")
	Studio._last_fullscreen = -1.0e9
	Studio._grant("starter_pack")
	check(GameManager.owns_skin("gold") and GameManager.hints >= 13 and GameManager.skips >= 4 and GameManager.is_payer, "starter pack grants skin, hints, skips; marks payer")
	check(not Studio.interstitial_allowed(false), "payers see no full-screen ads")
	Studio._grant("remove_ads")
	check(GameManager.no_ads and not Studio.banner_visible("menus"), "No Ads removes banners too")
	_fresh()


func _test_resolver() -> void:
	print("-- live ops resolver")
	var p := {
		"schema": 1, "version": 7,
		"values": {"ads.interstitial.startLevel": 6, "daily.reward": 80, "trickdoor.star3Deaths": 5},
		"countryTiers": {"T1": ["US"], "T2": ["AE"]},
		"segments": [
			{"enabled": true, "when": {"countryTiers": ["T3"]}, "values": {"daily.reward": 120}},
			{"enabled": true, "when": {"payer": "payer"}, "values": {"ads.interstitial.enabled": false}},
			{"enabled": false, "when": {}, "values": {"daily.reward": 1}},
		],
		"schedules": [{"enabled": true, "from": "2026-12-20", "to": "2026-12-26", "values": {"theme.active": "christmas"}}],
		"abKeys": {"trickdoor.adEveryDeaths": "lo_trickdoor_adEveryDeaths"},
	}
	var ctx := {"country": "IN", "installDays": 0, "payer": false, "engagement": "light", "appVersion": 1, "today": "2026-12-24"}
	var v := LiveOps.resolve(p, ctx)
	check(int(v["ads.interstitial.startLevel"]) == 6, "server value overrides default")
	check(int(v["trickdoor.star3Deaths"]) == 5, "game extra key comes from the server")
	check(int(v["daily.reward"]) == 120, "T3 segment applies (India)")
	check(bool(v["ads.interstitial.enabled"]) == true, "payer segment skipped for non-payer")
	check(str(v["theme.active"]) == "christmas", "schedule applies inside date range")
	Studio._remote_config = {"lo_trickdoor_adEveryDeaths": 25}
	v = LiveOps.resolve(p, ctx)
	check(int(v["trickdoor.adEveryDeaths"]) == 25, "Firebase A/B value wins (abKeys)")
	Studio._remote_config = {}
	ctx["country"] = "US"
	ctx["payer"] = true
	ctx["today"] = "2026-12-27"
	v = LiveOps.resolve(p, ctx)
	check(int(v["daily.reward"]) == 80 and bool(v["ads.interstitial.enabled"]) == false, "T1 payer segment")
	check(str(v["theme.active"]) == "default", "schedule ends after 'to' date")
	p["values"]["liveops.enabled"] = false
	v = LiveOps.resolve(p, ctx)
	check(int(v["ads.interstitial.startLevel"]) == 4, "kill switch restores defaults")


func _test_music() -> void:
	print("-- music")
	var t0 := Time.get_ticks_msec()
	var data := MusicManager.render()
	var ms := Time.get_ticks_msec() - t0
	var secs := float(data.size()) / 2.0 / MusicManager.RATE
	check(absf(secs - 16.0) < 0.01, "music loop is exactly 8 bars at 120 BPM (%.2f s)" % secs)
	var loud := 0
	for i in range(0, data.size(), 2000):
		if absi(data.decode_s16(i)) > 2000:
			loud += 1
	check(loud > 20, "music has sound in it")
	var st := MusicManager.make_stream(data)
	check(st.loop_mode == AudioStreamWAV.LOOP_FORWARD and st.loop_end == data.size() / 2, "music stream loops seamlessly")
	check(st.data.size() >= data.size() + 512, "music has a safety pad after the loop end (no read past the buffer)")
	check(AudioServer.get_bus_index("Music") >= 0, "Music audio bus exists")
	check(ms < 20000, "music renders in the background quickly (%d ms)" % ms)
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--musicwav="):
			st.save_to_wav(a.substr(11))   # listen to the loop outside the game


func _touch(pad: Control, idx: int, p: Vector2, pressed: bool) -> void:
	var e := InputEventScreenTouch.new()
	e.index = idx
	e.position = p
	e.pressed = pressed
	pad._input(e)


func _drag(pad: Control, idx: int, p: Vector2) -> void:
	var e := InputEventScreenDrag.new()
	e.index = idx
	e.position = p
	pad._input(e)


# --- Real UI ------------------------------------------------------------------
func _find_button(root: Node, text_part: String) -> Button:
	if root is Button and (root as Button).text.findn(text_part) >= 0 and not (root as Button).disabled and (root as Button).is_visible_in_tree():
		return root
	for c in root.get_children():
		var b := _find_button(c, text_part)
		if b:
			return b
	return null


func _press(text_part: String) -> bool:
	var b := _find_button(get_tree().root, text_part)
	if b == null:
		print("     (no button '%s')" % text_part)
		return false
	b.pressed.emit()
	await frames(4)
	return true


## Plays the current gameplay screen with the room's bot solution through GameScreen.
func _play_through(gs: Node) -> bool:
	var b := Bot.new(gs.lv["solve"])
	for i in 40 * 120:
		b.think(gs.world)
		gs.sim(1, b.dir, b.jump)
		if gs.world.won or gs.world.dead:
			break
	await frames(3)
	return gs.world.won


func _test_ui() -> void:
	print("-- UI")
	_fresh()
	main.show_screen("home")
	await frames(6)
	await shot("01_home")
	check(main.current_name == "home", "home screen opens")
	var dio: Node = main.current.find_child("Diorama", true, false)
	check(dio != null and main.current.find_child("ComicTitle", true, false) != null, "living home: comic logo + diorama")
	await get_tree().create_timer(4.0).timeout
	check(dio._round >= 2, "diorama loops (round %d)" % dio._round)

	await shot("00_home_living")
	var play := main.current.find_child("PlayButton", true, false) as Button
	check(play != null, "PLAY button on home")
	play.pressed.emit()
	await frames(6)
	check(main.current_name == "gameplay" and main.current.key == "1", "PLAY starts room 1")
	var gs: Node = main.current
	await shot("02_room1")
	# die once on purpose (the floor drops), then respawn
	gs.sim(1200, 1, false)
	check(gs.world.dead, "walking straight on dies in room 1")
	gs._process(0.016)
	check(GameManager.deaths_on("1") == 1 and GameManager.total_deaths == 1, "death is counted")
	await shot("03_death")
	gs._process(1.0)
	gs._process(0.016)
	check(not gs.world.dead, "respawns after a short pause")
	# touch controls: slide the rocker without lifting, then jump
	var pad: Control = gs.pad
	var rr: Rect2 = pad.rocker_rect()
	_touch(pad, 0, rr.position + Vector2(rr.size.x * 0.2, rr.size.y / 2), true)
	check(pad.dir() == -1, "rocker: thumb on the left half = left")
	_drag(pad, 0, rr.position + Vector2(rr.size.x * 0.8, rr.size.y / 2))
	check(pad.dir() == 1, "rocker: slide to the right half = right, without lifting")
	_drag(pad, 0, rr.position + Vector2(rr.size.x * 1.4, rr.size.y / 2))
	check(pad.dir() == 1, "rocker keeps tracking when the thumb slides past it")
	_touch(pad, 0, Vector2.ZERO, false)
	check(pad.dir() == 0, "lifting the thumb stops")
	var jr: Rect2 = pad.jump_rect()
	_touch(pad, 1, jr.position - Vector2(10, 10), true)
	check(pad.jump_held(), "jump pill has an extended hit margin")
	_touch(pad, 1, Vector2.ZERO, false)
	pad.release_all()
	# quick tap: down + up before the game takes a step -> the jump must still happen
	var w0: World = gs.world
	gs.sim(40, 0, false)   # settle on the floor
	var y0: float = w0.pos.y
	_touch(pad, 2, jr.get_center(), true)
	_touch(pad, 2, jr.get_center(), false)
	check(not pad.jump and pad.jump_held(), "a quick tap still counts as a jump press")
	var top := y0
	for i in 30:
		w0.step(0, pad.jump_held())
		pad.step_done()
		top = minf(top, w0.pos.y)
	check(top < y0 - 10.0, "a quick tap makes the stickman hop (%.0f px)" % (y0 - top))
	check(not pad.jump_held(), "the tap is released after a few steps")
	await shot("02b_controls")
	# hint
	var h0 := GameManager.hints
	gs._on_hint()
	await frames(2)
	check(gs.view.hint and GameManager.hints == h0 - 1, "hint reveals the traps")
	await shot("04_hint")
	var won := await _play_through(gs)
	check(won, "room 1 played to the door through the UI")
	gs._process(0.016)
	await get_tree().create_timer(1.0).timeout
	await frames(4)
	check(main.has_modal(), "result screen shows")
	await shot("05_result")
	check(GameManager.is_cleared(1) and GameManager.unlocked == 2, "room 1 cleared, room 2 unlocked")
	await _press("Next room")
	await frames(6)
	check(main.current_name == "gameplay" and main.current.key == "2", "Next room opens room 2")
	# skip room 2 with the skip token
	gs = main.current
	var sk := GameManager.skips
	gs._on_skip()
	await frames(3)
	await _press("Use a skip")
	await frames(4)
	check(GameManager.skips == sk - 1 and GameManager.is_cleared(2), "skip token clears the room")
	await _press("Next room")
	await frames(6)
	# room 3 -> review prompt after the 3rd clear (studio rule)
	gs = main.current
	won = await _play_through(gs)
	gs._process(0.016)
	await get_tree().create_timer(1.0).timeout
	await frames(3)
	await _press("Next room")
	await frames(4)
	check(_find_button(get_tree().root, "Not now") != null, "review prompt after the 3rd cleared room (instead of an ad)")
	await shot("06_review")
	await _press("Not now")
	await frames(6)
	check(main.current_name == "gameplay" and main.current.key == "4", "then room 4")
	# watch-the-solution (simulated video) plays the bot
	gs = main.current
	gs._watch_solution()
	await frames(3)
	await get_tree().create_timer(2.2).timeout
	await _press("Claim reward")
	await frames(3)
	check(gs.demo_bot != null and gs.view.demo, "solution video starts the demo")
	await shot("07_demo")
	for i in 40 * 120:
		gs.demo_bot.think(gs.world)
		gs.sim(1, gs.demo_bot.dir, gs.demo_bot.jump)
		if gs.world.won:
			break
	gs._process(0.016)
	gs._process(1.0)
	gs._process(0.016)
	check(gs.demo_bot == null and not gs.view.demo and not GameManager.is_cleared(4), "after the demo it's your turn (demo doesn't clear the room)")
	gs.show_pause()
	await frames(3)
	await shot("08_pause")
	await _press("Rooms")
	await frames(6)
	check(main.current_name == "levels", "pause → rooms list")
	await shot("09_rooms")
	main.show_screen("skins")
	await frames(6)
	await shot("10_skins")
	GameManager.add_coins(1000)
	var bimp := main.current.find_child("Btn_imp", true, false) as Button
	bimp.pressed.emit()
	await frames(4)
	check(GameManager.skin == "imp", "buy a skin in the skins screen")
	main.show_screen("shop")
	await frames(6)
	await shot("11_shop")
	await _press("$2.99")
	await frames(3)
	await _press("Buy")
	await frames(4)
	check(GameManager.no_ads, "simulated No Ads purchase works")
	# daily
	GameManager.unlocked = 6
	main.show_screen("home")
	await frames(6)
	await shot("12_home_daily")
	var home: Node = main.current
	home.show_login({"day": 3, "coins": 80, "hints": 0})
	await frames(4)
	await shot("13_login")
	await _press("Claim")
	main.play_level("daily")
	await frames(6)
	gs = main.current
	check(gs.lv.get("mirrored", false), "daily room is mirrored")
	won = await _play_through(gs)
	check(won, "daily room played through the UI")
	gs._process(0.016)
	await get_tree().create_timer(1.0).timeout
	check(GameManager.is_daily_done(), "daily marked done")
	await _press("Continue")
	await frames(6)
	check(main.current_name == "home", "daily returns home")
	# endless: hard tower room through the UI
	GameManager.unlocked = 36
	main.show_screen("levels")
	await frames(8)
	await shot("15_rooms_endless")
	main.play_level("36")
	await frames(6)
	gs = main.current
	check(gs.lv.get("hard", false), "room 36 opens as a hard room")
	# Ravi's phone (16 Dec): the top-floor door hid behind "Watch how" / "Skip" + the tip bar
	gs._show_tip("Three floors, two springs. Take your time.")
	gs._add_offer("eye", "Watch how (video)", UITheme.RED, UITheme.RED_DARK, func() -> void: pass)
	gs._add_offer("skip", "Stuck? Skip room", UITheme.PURPLE, UITheme.PURPLE_DARK, func() -> void: pass)
	for i in 30:
		await get_tree().process_frame
	var doors: Array = gs._keep_rects()
	var blocked := 0
	for c in [gs._offers, gs._banner]:
		for d in doors:
			if c.get_global_rect().intersects(d):
				blocked += 1
	check(doors.size() > 0 and blocked == 0, "Watch how / Skip / tip never cover the door (%d doors)" % doors.size())
	check(not gs._banner.get_global_rect().intersects(gs._offers.get_global_rect()), "the tip bar doesn't sit on the Watch how / Skip buttons")
	var pr: Rect2 = gs.pad.get_global_rect()
	var rk: Rect2 = Rect2(pr.position + gs.pad.rocker_rect().position, gs.pad.rocker_rect().size)
	var jp: Rect2 = Rect2(pr.position + gs.pad.jump_rect().position, gs.pad.jump_rect().size)
	check(not gs._banner.get_global_rect().intersects(rk) and not gs._banner.get_global_rect().intersects(jp), "the tip bar never covers the move / jump buttons")
	await shot("16_tower")
	for b in gs._offers.get_children():
		b.queue_free()
	gs._banner.queue_free()
	var c36 := GameManager.coins
	won = await _play_through(gs)
	check(won, "hard tower played to the door through the UI")
	gs._process(0.016)
	await get_tree().create_timer(1.0).timeout
	check(GameManager.coins - c36 >= 150 and GameManager.unlocked == 37, "hard room pays triple and unlocks room 37")
	await shot("17_tower_done")
	main.close_all_modals()
	main.show_settings()
	await frames(3)
	await shot("14_settings")
	main.close_all_modals()
	_ui_done = true


# --- Play Store screenshots ------------------------------------------------------
## Clean shots for the store listing (no test banner): godot --path . -- --selftest --storeshots=/dir
func _store_shots(dir: String) -> void:
	shots_dir = dir
	_fresh()
	GameManager.no_ads = true
	GameManager.unlocked = 37
	GameManager.total_deaths = 1287
	for n in range(1, 37):
		GameManager.level_stars[str(n)] = 3 if n % 4 else 2
	GameManager.tutorial_done = true
	GameManager.add_coins(2350)
	main.show_screen("home")
	await get_tree().create_timer(2.6).timeout
	await shot("s1_home")
	# room 10: run in, the floor has just dropped, door about to run
	await _room_shot(10, 1.15, "s2_floor_drop", false)
	# room 2 stairs, mid-climb
	await _room_shot(2, 1.25, "s3_stairs", false)
	# a death: walk naively into room 5 and catch the shatter
	main.play_level("5")
	await frames(6)
	var gs: Node = main.current
	var nb := Bot.new(gs.lv["naive"])
	var b := 0
	while not gs.world.dead and b < 2400:
		nb.think(gs.world)
		gs.sim(1, nb.dir, nb.jump)
		b += 1
		if b % 6 == 0:
			await get_tree().process_frame
	gs._on_death()
	gs._respawn_t = 99.0   # hold the moment
	await get_tree().create_timer(0.22).timeout
	await shot("s4_shatter")
	# hard tower
	GameManager.skin = "imp"
	await _room_shot(36, 6.6, "s5_tower", false)
	# hint mode in room 4 (invisible bridge + fake stones revealed)
	GameManager.skin = "ninja"
	await _room_shot(4, 0.75, "s6_hint", true)
	# two more hard towers, at chosen moments of their solution
	GameManager.skin = "frog"
	await _room_shot_frac(43, 0.36, "s9_hard_spring")
	GameManager.skin = "robo"
	await _room_shot_frac(50, 0.86, "s10_hard_top")
	GameManager.skin = "blob"
	main.show_screen("skins")
	await frames(8)
	await shot("s7_skins")
	main.show_screen("levels")
	await frames(8)
	await shot("s8_rooms")


## Plays room n with its bot solution for `secs`, then takes a screenshot.
func _room_shot(n: int, secs: float, name: String, hint: bool) -> void:
	main.play_level(str(n))
	await frames(6)
	var gs: Node = main.current
	if hint:
		gs._reveal()
	var bot := Bot.new(gs.lv["solve"])
	for i in int(secs * 120):
		bot.think(gs.world)
		gs.sim(1, bot.dir, bot.jump)
		if i % 6 == 0:
			await get_tree().process_frame
	await frames(2)
	await shot(name)


## Like _room_shot, but at a fraction of the bot's full solve time; hides the tip banner.
func _clip(n: int, mode: String, secs: float) -> void:
	_fresh()
	GameManager.unlocked = 99
	main.play_level(str(n))
	await frames(2)
	var gs: Node = main.current
	if mode == "solve":   # the solve scripts expect every trap phase switched on
		gs.world = World.new()
		gs.world.setup(gs.lv, 99)
		gs.view.set_world(gs.world, gs._palette())
	if gs._banner and is_instance_valid(gs._banner):
		gs._banner.queue_free()   # keep the room clear for the video
	gs.auto_bot = Bot.new(gs.lv[mode])
	print("CLIP_START %d %s %d" % [n, mode, Engine.get_frames_drawn()])
	await get_tree().create_timer(secs).timeout
	print("CLIP_END %d %s %d" % [n, mode, Engine.get_frames_drawn()])
	gs.auto_bot = null


func _room_shot_frac(n: int, frac: float, name: String) -> void:
	var lv := Levels.get_level(n)
	var total: float = Bot.play(lv, lv["solve"], 99, 70.0)["time"]
	main.play_level(str(n))
	await frames(6)
	var gs: Node = main.current
	if gs._banner and is_instance_valid(gs._banner):
		gs._banner.visible = false
	gs.set_process(false)   # only the bot moves the world while staging the shot
	var bot := Bot.new(gs.lv["solve"])
	for i in int(total * frac * 120):
		bot.think(gs.world)
		gs.sim(1, bot.dir, bot.jump)
		if i % 6 == 0:
			await get_tree().process_frame
	await frames(2)
	await shot(name)

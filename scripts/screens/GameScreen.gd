extends Control
## Gameplay: runs the World at a fixed 120 Hz, draws it, counts deaths, and handles the
## studio moments: tips, hint (show traps), watch-the-solution video, skip offer,
## breather ad every N deaths, win → stars/coins → review prompt OR full-screen ad.

const DEATH_LINES := ["Didn't see that coming?", "Trust no floor.", "Rude.", "The level says hi.", "Oof!",
	"Again!", "So close!", "Classic.", "It lied to you.", "Nope!", "Ha!", "That's the troll."]

var main: Node
var key := "1"
var lv: Dictionary
var world: World
var view: WorldView
var pad: TouchControls
var demo_bot: Bot = null
var auto_bot: Bot = null   # test/video only: plays like a person (real deaths, texts, counter)
const OFFERS_W := 446.0
const OFFERS_Y := 130.0
const TIP_SIDE := 120.0       # tip bar width taken by the bulb icon + padding
var _offers_left := false     # Watch how / Skip column: right side unless the door is there
var _banner_low := false      # tip bar: top centre unless the door is there
const GROUND_PAD := 1.2   # extra rows of ground below the room: room for the lifted buttons

var _acc := 0.0
var _respawn_t := -1.0
var _finished := false
var _hint_on := false
var _deaths_since_ad := 0
var _tip_shown := false
var _solution_offered := false
var _skip_offered := false
var _started_at := 0.0

var _deaths_pill: PanelContainer
var _hint_btn: Button
var _skip_btn: Button
var _offers: VBoxContainer
var _banner: PanelContainer
var _demo_label: Label
var _tutorial: Label


func setup(params: Dictionary) -> void:
	key = str(params.get("key", "1"))
	if key == "daily":
		lv = GameManager.daily_level()
	else:
		lv = Levels.get_level(int(key))


func _palette() -> Dictionary:
	if key == "daily":
		return Levels.WORLDS[2] if Time.get_datetime_dict_from_system(true)["weekday"] % 2 == 0 else Levels.WORLDS[1]
	return Levels.world_of(int(key))


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	view = WorldView.new()
	view.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	view.skin_id = GameManager.skin
	view.view_cells = Rect2(0, 0, World.COLS, World.ROWS + GROUND_PAD)
	add_child(view)
	pad = TouchControls.new()
	add_child(pad)
	_build_hud()
	_start_attempt()
	_started_at = Time.get_ticks_msec() / 1000.0
	Studio.log_event("level_start", {"level": key, "deaths_so_far": GameManager.deaths_on(key), "hard": lv.get("hard", false), "generated": lv.get("generated", false)})
	if key != "daily":
		RoomGen.prefetch(int(key) + 1)   # build the next room in the background
	if lv.get("hard", false):
		_show_tip("HARD ROOM: three floors. Springs take you up, pits drop you down.")
		_tip_shown = false
	elif lv.get("rage", false) and key != "daily":
		_show_tip("☠ RAGE ROOM: long way, lots of tricks. You WILL die. Good luck.")
		_tip_shown = false   # the room's real tip still comes after a few deaths
	if key == "1" and not GameManager.tutorial_done:
		_tutorial = UITheme.label("◀ ▶  move      ▲  jump      Reach the door!", 46, Color.WHITE, Color("#2B1B33"), HORIZONTAL_ALIGNMENT_CENTER)
		_tutorial.set_anchors_preset(Control.PRESET_CENTER_TOP)
		_tutorial.position = Vector2(-500, 150)
		_tutorial.size = Vector2(1000, 80)
		add_child(_tutorial)


func _build_hud() -> void:
	var top := HBoxContainer.new()
	top.set_anchors_preset(Control.PRESET_TOP_WIDE)
	top.offset_left = 24
	top.offset_right = -24
	top.offset_top = 18
	top.add_theme_constant_override("separation", 14)
	add_child(top)
	var pause := UITheme.icon_button("pause", Color(0.1, 0.07, 0.13, 0.75), Color(0, 0, 0, 0.5), 92)
	pause.pressed.connect(show_pause)
	top.add_child(pause)
	top.add_child(MusicManager.make_toggle(76))
	var title := "%s  %s" % [("DAILY" if key == "daily" else ("⚠ HARD ROOM " if lv.get("hard", false) else ("☠ RAGE ROOM " if lv.get("rage", false) else "ROOM ")) + key), str(lv["name"]).to_upper()]
	var tl := UITheme.label(title, 34, Color.WHITE, Color("#2B1B33"))
	top.add_child(tl)
	_deaths_pill = UITheme.pill("0", Color(0.1, 0.07, 0.13, 0.8), Color(0, 0, 0, 0.6), "skull", 32)
	_deaths_pill.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	top.add_child(_deaths_pill)
	top.add_child(UITheme.spacer(0, 0, true))
	_hint_btn = UITheme.icon_button("hint", UITheme.GOLD, UITheme.GOLD_DARK, 92)
	_hint_btn.pressed.connect(_on_hint)
	top.add_child(_hint_btn)
	_skip_btn = UITheme.icon_button("skip", UITheme.PURPLE, UITheme.PURPLE_DARK, 92)
	_skip_btn.pressed.connect(_on_skip)
	_skip_btn.visible = key != "daily"
	top.add_child(_skip_btn)
	_offers = VBoxContainer.new()
	_offers.custom_minimum_size = Vector2(OFFERS_W, 0)
	_offers.position = Vector2(-9999, OFFERS_Y)   # placed by _keep_clear() every frame
	_offers.add_theme_constant_override("separation", 10)
	add_child(_offers)
	_demo_label = UITheme.label("WATCHING THE SOLUTION", 44, UITheme.GOLD, Color(0, 0, 0, 0.8), HORIZONTAL_ALIGNMENT_CENTER)
	_demo_label.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_demo_label.position = Vector2(-400, 130)
	_demo_label.size = Vector2(800, 70)
	_demo_label.visible = false
	add_child(_demo_label)
	_refresh_hud()


func _badge(btn: Button, n: int) -> void:
	var b := btn.get_node_or_null("Badge") as Label
	if b == null:
		b = UITheme.label("", 26, Color.WHITE, UITheme.RED_DARK, HORIZONTAL_ALIGNMENT_CENTER)
		b.name = "Badge"
		b.position = Vector2(56, -8)
		b.size = Vector2(44, 40)
		btn.add_child(b)
	b.text = str(n) if n > 0 else "+"


func _refresh_hud() -> void:
	UITheme.set_pill_text(_deaths_pill, str(GameManager.deaths_on(key)))
	_badge(_hint_btn, GameManager.hints)
	_badge(_skip_btn, GameManager.skips)


func _start_attempt() -> void:
	world = World.new()
	var d := GameManager.deaths_on(key)
	world.setup(lv, d, d >= LiveOps.get_int("trickdoor.mercyAfterDeaths", 20))
	view.set_world(world, _palette())
	view.hint = _hint_on
	view.demo = false
	_respawn_t = -1.0
	_acc = 0.0
	pad.release_all()


# --- Loop ---------------------------------------------------------------------
func _process(delta: float) -> void:
	_keep_clear(delta)
	if _finished or (main and main.has_modal()):
		return
	if _respawn_t > 0.0:
		_respawn_t -= delta
		if _respawn_t <= 0.0:
			if demo_bot != null:
				_end_demo()
			else:
				_start_attempt()
		return
	_acc += minf(delta, 0.1)
	var steps := 0
	while _acc >= World.DT and steps < 14:
		_acc -= World.DT
		steps += 1
		var d := pad.dir()
		var j := pad.jump_held()
		if demo_bot != null:
			demo_bot.think(world)
			d = demo_bot.dir
			j = demo_bot.jump
		elif auto_bot != null:
			auto_bot.think(world)
			d = auto_bot.dir
			j = auto_bot.jump
		world.step(d, j)
		pad.step_done()
		_drain_events()
		if world.dead or world.won:
			break
	if world.dead and _respawn_t < 0.0:
		_on_death()
	elif world.won and not _finished:
		_on_win()


## Headless helper for the self-test: advance n fixed steps with the given input.
func sim(n: int, d: int, j: bool) -> void:
	for i in n:
		if world.dead or world.won:
			break
		world.step(d, j)
		_drain_events()


func _drain_events() -> void:
	for e in world.events:
		var kind: String = e[0]
		view.on_event(kind, e[1])
		match kind:
			"jump":
				AudioSynth.play_jump()
			"land":
				AudioSynth.play_land()
			"spring":
				AudioSynth.play_spring()
			"trap":
				AudioSynth.play_trap()
			"door_run":
				AudioSynth.play_door_run()
	world.events.clear()


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_PAUSED:
		if is_inside_tree() and main and not main.has_modal() and not _finished:
			show_pause()


# --- Death --------------------------------------------------------------------
func _on_death() -> void:
	_respawn_t = LiveOps.get_float("trickdoor.respawnDelay", 0.25)
	AudioSynth.play_die()
	if demo_bot != null:
		return
	if _tutorial and is_instance_valid(_tutorial):
		_tutorial.text = "Everything here lies. Try again!"
	var d := GameManager.record_death(key)
	view.float_text(DEATH_LINES[randi() % DEATH_LINES.size()], world.death_pos * 1.0)
	_refresh_hud()
	UITheme.bounce(_deaths_pill)
	if d >= LiveOps.get_int("trickdoor.tipAfterDeaths", 3) and not _tip_shown and lv.has("tip"):
		_tip_shown = true
		_show_tip(str(lv["tip"]))
	if d >= LiveOps.get_int("trickdoor.solutionAfterDeaths", 5) and not _solution_offered and Studio.rewarded_enabled("boosters") and lv.has("solve"):
		_solution_offered = true
		_add_offer("eye", "Watch how (video)", UITheme.RED, UITheme.RED_DARK, _watch_solution)
	if key != "daily" and d >= LiveOps.get_int("difficulty.skipAfterLosses", 8) and not _skip_offered:
		_skip_offered = true
		_add_offer("skip", "Stuck? Skip room", UITheme.PURPLE, UITheme.PURPLE_DARK, _on_skip)
	# breather ad: never mid-run, only during the respawn pause, same guardrails as always
	_deaths_since_ad += 1
	var every := LiveOps.get_int("trickdoor.adEveryDeaths", 15)
	if every > 0 and _deaths_since_ad >= every and Studio.interstitial_allowed(true):
		_deaths_since_ad = 0
		pad.release_all()
		Studio.maybe_show_interstitial(true, func() -> void: pass)


func _show_tip(text: String) -> void:
	if _banner and is_instance_valid(_banner):
		_banner.queue_free()
	_banner = PanelContainer.new()
	_banner.add_theme_stylebox_override("panel", UITheme.box(Color(0.1, 0.07, 0.13, 0.85), Color(0, 0, 0, 0.6), 24, 4, 0, 22))
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 12)
	_banner.add_child(h)
	var ic := IconRect.new()
	ic.kind = "bulb"
	ic.custom_minimum_size = Vector2(56, 56)
	h.add_child(ic)
	var tl := UITheme.label("Tip: " + text, 32, Color.WHITE)
	tl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	tl.custom_minimum_size.x = 1120.0 - TIP_SIDE
	tl.name = "TipText"
	h.add_child(tl)
	_banner.custom_minimum_size = Vector2(1120, 0)
	add_child(_banner)
	_banner.position = _banner_pos(_banner_low)
	UITheme.pop_in(_banner)


func _add_offer(icon: String, text: String, bg: Color, edge: Color, cb: Callable) -> void:
	var b := UITheme.make_button("", bg, edge, 30, 84)
	var h := HBoxContainer.new()
	h.set_anchors_preset(Control.PRESET_FULL_RECT)
	h.alignment = BoxContainer.ALIGNMENT_CENTER
	h.add_theme_constant_override("separation", 10)
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var ic := IconRect.new()
	ic.kind = icon
	ic.custom_minimum_size = Vector2(54, 54)
	ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.add_child(ic)
	var l := UITheme.label(text, 30, Color.WHITE, edge)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.add_child(l)
	b.add_child(h)
	b.pressed.connect(cb)
	_offers.add_child(b)
	UITheme.pop_in(b)


# --- Keep the door and the stickman visible ----------------------------------------
## Floating UI (Watch how / Skip column, tip bar, tutorial, demo label) must never hide
## the door or the player: the column swaps sides, the tip bar drops to the bottom
## middle, and whatever still overlaps fades to see-through.
func _to_screen(r: Rect2) -> Rect2:
	var o := view.global_position + view.origin
	return Rect2(o + r.position * view.scale_f, r.size * view.scale_f)


func _keep_rects() -> Array:
	var out := []
	if world == null:
		return out
	var T := World.T
	var doors: Array = world.fake_doors.duplicate()
	if not world.door.is_empty():
		doors.append(world.door["pos"])
	for d in doors:
		out.append(_to_screen(Rect2(d + Vector2(4, -T * 0.7), Vector2(T - 8, T * 1.7))).grow(24))
	return out


func _offers_rect(left: bool) -> Rect2:
	var h := maxf(_offers.size.y, 84.0)
	var x := 24.0 if left else size.x - 24.0 - OFFERS_W
	return Rect2(x, OFFERS_Y, OFFERS_W, h)


## Tip bar width: 1120 at the top; at the bottom it fits between the move pill and JUMP.
func _banner_w(low: bool) -> float:
	if not low or pad == null:
		return 1120.0
	var o := pad.get_global_rect().position
	var l := o.x + pad.rocker_rect().end.x + 24.0
	var r := o.x + pad.jump_rect().position.x - 24.0
	return clampf(r - l, 600.0, 1120.0)


func _banner_pos(low: bool) -> Vector2:
	var w := _banner_w(low)
	var h := _banner.size.y if _banner and is_instance_valid(_banner) and _banner.size.y > 0 else 80.0
	if low and pad != null:
		var o := pad.get_global_rect().position
		var mid := o.x + (pad.rocker_rect().end.x + pad.jump_rect().position.x) / 2.0
		return Vector2(mid - w / 2.0, size.y - h - 40.0)
	return Vector2((size.x - w) / 2.0, 128.0)


static func _hits(r: Rect2, rects: Array) -> int:
	var n := 0
	for k in rects:
		if r.intersects(k):
			n += 1
	return n


func _keep_clear(delta: float) -> void:
	if world == null or view == null:
		return
	var keep := _keep_rects()
	# column side: switch only when the other side is clearly better (no flicker)
	if _offers.get_child_count() > 0:
		var here := _hits(_offers_rect(_offers_left), keep)
		var there := _hits(_offers_rect(not _offers_left), keep)
		if there < here:
			_offers_left = not _offers_left
		_offers.position = _offers_rect(_offers_left).position
	if _banner and is_instance_valid(_banner):
		var avoid := keep.duplicate()
		if _offers.get_child_count() > 0:
			avoid.append(_offers_rect(_offers_left).grow(12))
		var r_here := Rect2(_banner_pos(_banner_low), Vector2(_banner_w(_banner_low), _banner.size.y))
		var r_there := Rect2(_banner_pos(not _banner_low), Vector2(_banner_w(not _banner_low), _banner.size.y))
		if _hits(r_there, avoid) < _hits(r_here, avoid):
			_banner_low = not _banner_low
		var bw := _banner_w(_banner_low)
		if absf(_banner.custom_minimum_size.x - bw) > 1.0:
			_banner.custom_minimum_size.x = bw
			var tl := _banner.find_child("TipText", true, false) as Label
			if tl:
				tl.custom_minimum_size.x = bw - TIP_SIDE
			_banner.reset_size()
		_banner.position = _banner_pos(_banner_low)
	# fade whatever still covers the door or the stickman
	var cover := keep.duplicate()
	cover.append(_to_screen(world.player_rect()).grow(30))
	var k := minf(1.0, delta * 10.0)
	for c in [_offers, _banner, _tutorial, _demo_label]:
		if c == null or not is_instance_valid(c) or not c.visible:
			continue
		var target := 0.3 if _hits(c.get_global_rect(), cover) > 0 else 1.0
		c.modulate.a = lerpf(c.modulate.a, target, k)


# --- Hint / solution / skip -----------------------------------------------------
func _on_hint() -> void:
	if _hint_on:
		view.hint = not view.hint
		return
	if GameManager.use_hint():
		_reveal()
		return
	var price := LiveOps.get_int("puzzle.hintPrice", 120)
	pad.release_all()
	var vb: VBoxContainer = main.open_modal("SHOW THE TRAPS?", UITheme.GOLD_DARK, true, 900)
	vb.add_child(UITheme.rich("Reveal every trap, trigger zone, fake block and invisible block in this room.", 32, UITheme.INK, true))
	var specs := []
	if Studio.rewarded_enabled("boosters"):
		specs.append(["Free (video)", UITheme.RED, UITheme.RED_DARK, func() -> void:
			main.close_modal()
			Studio.show_rewarded("boosters", _reveal)])
	specs.append(["%d coins" % price, UITheme.GOLD, UITheme.GOLD_DARK, func() -> void:
		if GameManager.spend_coins(price):
			main.close_modal()
			_reveal()
		else:
			main.close_modal()
			main.not_enough_coins()])
	main.modal_buttons(vb, specs)


func _reveal() -> void:
	_hint_on = true
	view.hint = true
	AudioSynth.play_unlock()
	Studio.log_event("hint_used", {"level": key})
	_refresh_hud()


func _watch_solution() -> void:
	pad.release_all()
	Studio.show_rewarded("boosters", func() -> void:
		Studio.log_event("solution_watched", {"level": key})
		world = World.new()
		world.setup(lv, 99)
		view.set_world(world, _palette())
		view.demo = true
		view.hint = true
		demo_bot = Bot.new(lv["solve"])
		_demo_label.visible = true
		pad.enabled = false
		_respawn_t = -1.0)


func _end_demo() -> void:
	demo_bot = null
	_demo_label.visible = false
	pad.enabled = true
	_start_attempt()
	main.toast("Your turn!")


func _on_skip() -> void:
	if key == "daily" or _finished:
		return
	pad.release_all()
	var vb: VBoxContainer = main.open_modal("SKIP THIS ROOM?", UITheme.PURPLE, true, 900)
	vb.add_child(UITheme.rich("Move on to the next room. You can come back for stars any time.", 32, UITheme.INK, true))
	var specs := []
	if GameManager.skips > 0:
		specs.append(["Use a skip (%d)" % GameManager.skips, UITheme.PURPLE, UITheme.PURPLE_DARK, func() -> void:
			main.close_modal()
			if GameManager.use_skip():
				_do_skip()])
	elif Studio.rewarded_enabled("skipLevel"):
		specs.append(["Skip (video)", UITheme.RED, UITheme.RED_DARK, func() -> void:
			main.close_modal()
			Studio.show_rewarded("skipLevel", _do_skip)])
	var price := LiveOps.get_int("trickdoor.skipPrice", 300)
	specs.append(["%d coins" % price, UITheme.GOLD, UITheme.GOLD_DARK, func() -> void:
		main.close_modal()
		if GameManager.spend_coins(price):
			_do_skip()
		else:
			main.not_enough_coins()])
	main.modal_buttons(vb, specs)


func _do_skip() -> void:
	_finished = true
	var res := GameManager.finish_level(key, true)
	Studio.log_event("level_skip", {"level": key, "deaths": res["deaths"]})
	_show_result(res)


# --- Win ------------------------------------------------------------------------
func _on_win() -> void:
	if demo_bot != null:
		_respawn_t = 0.8
		return
	_finished = true
	pad.release_all()
	AudioSynth.play_door()
	if key == "1":
		GameManager.tutorial_done = true
	var res := GameManager.finish_level(key)
	Studio.log_event("level_complete", {"level": key, "deaths": res["deaths"], "stars": res["stars"],
		"seconds": int(Time.get_ticks_msec() / 1000.0 - _started_at)})
	var tw := create_tween()
	tw.tween_interval(0.7)
	tw.tween_callback(func() -> void: _show_result(res))


func _show_result(res: Dictionary) -> void:
	var stars := int(res["stars"])
	var title := "SKIPPED" if res["skipped"] else ("DAILY DONE!" if key == "daily" else ("HARD ROOM CLEARED!" if res.get("hard", false) else "ROOM CLEARED!"))
	var vb: VBoxContainer = main.open_modal(title, UITheme.GREEN_DARK, false, 900)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 10)
	vb.add_child(row)
	for i in 3:
		var ic := IconRect.new()
		ic.kind = "star" if i < stars else "star_empty"
		ic.custom_minimum_size = Vector2(110, 110)
		row.add_child(ic)
		if i < stars:
			var k := i
			get_tree().create_timer(0.15 + i * 0.18).timeout.connect(func() -> void: AudioSynth.play_star(k))
			UITheme.pop_in(ic, 0.15 + i * 0.18)
	var d := int(res["deaths"])
	var line := "Died [b]%d[/b] time%s" % [d, "" if d == 1 else "s"]
	if d == 0:
		line = "[b]No deaths?![/b] Are you the developer?"
	var coins := int(res["coins"])
	if coins > 0:
		line += "   ·   +%d coins" % coins
	if int(res.get("streak_bonus", 0)) > 0:
		line += "\nStreak bonus +%d!" % int(res["streak_bonus"])
	vb.add_child(UITheme.rich(line, 34, UITheme.INK, true))
	var next_text := "Next room"
	if key == "daily":
		next_text = "Continue"
	var go_next := func() -> void:
		main.close_modal()
		_after_level(stars)
	var specs := []
	if coins > 0 and LiveOps.get_bool("rewards.doubleWithVideo", true) and Studio.rewarded_enabled("doubleCoins"):
		specs.append(["x2 coins (video)", UITheme.RED, UITheme.RED_DARK, func() -> void:
			Studio.show_rewarded("doubleCoins", func() -> void:
				GameManager.add_coins(coins)
				AudioSynth.play_coin()
				main.toast("+%d coins!" % coins)
				main.close_modal()
				_after_level(stars))])
	specs.append([next_text, UITheme.GREEN, UITheme.GREEN_DARK, go_next])
	main.modal_buttons(vb, specs)
	var small := HBoxContainer.new()
	small.alignment = BoxContainer.ALIGNMENT_CENTER
	small.add_theme_constant_override("separation", 16)
	vb.add_child(small)
	var share := UITheme.make_button("Share", UITheme.BLUE, UITheme.BLUE_DARK, 28, 76)
	share.pressed.connect(func() -> void: main.share_death_count(key, d))
	small.add_child(share)
	var rooms := UITheme.make_button("Rooms", UITheme.GREY, UITheme.GREY_DARK, 28, 76)
	rooms.pressed.connect(func() -> void:
		main.close_modal()
		_after_level(stars, "levels"))
	small.add_child(rooms)


## After a cleared room: the review prompt (studio rule) OR a full-screen ad, never both.
func _after_level(stars: int, go: String = "next") -> void:
	var leave := func() -> void:
		if go == "levels":
			main.show_screen("levels")
		elif key == "daily":
			main.show_screen("home")
		else:
			main.play_level(str(int(key) + 1))
	if Studio.should_ask_review(stars):
		main.show_review_prompt(leave)
	else:
		Studio.maybe_show_interstitial(false, leave)


# --- Pause ----------------------------------------------------------------------
func show_pause() -> void:
	if _finished or main.has_modal():
		return
	pad.release_all()
	var vb: VBoxContainer = main.open_modal("PAUSED", UITheme.BLUE, false, 760)
	main._modal.set_meta("back_closes", true)   # back = resume
	var resume := UITheme.primary_button("Resume", 44, 110)
	resume.pressed.connect(main.close_modal)
	vb.add_child(resume)
	main.modal_buttons(vb, [
		["Restart", UITheme.ORANGE, UITheme.ORANGE_DARK, func() -> void:
			main.close_modal()
			_start_attempt()],
		["Rooms", UITheme.GREY, UITheme.GREY_DARK, func() -> void:
			main.close_modal()
			main.show_screen("levels")],
	])
	var snd := UITheme.make_button("Sound: " + ("OFF" if AudioSynth.muted else "ON"), UITheme.SKY, UITheme.SKY_DARK, 32, 90)
	snd.pressed.connect(func() -> void:
		var m := AudioSynth.toggle_mute()
		snd.text = "Sound: " + ("OFF" if m else "ON"))
	vb.add_child(snd)

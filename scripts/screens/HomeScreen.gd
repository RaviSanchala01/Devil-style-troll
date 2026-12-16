extends Control
## Living home screen.
##  Left:  the comic "TRICK DOOR" logo (its first O is a trapdoor that creaks open to show
##         glowing eyes + teeth, then snaps shut) above a looping mini-room where the stickman
##         keeps running at the door and gets trolled (floor collapse, spikes, runaway door),
##         shatters, respawns in a puff of smoke, with a sarcastic speech bubble.
##  Right: giant pulsing + shining PLAY, then Daily Mirror Room, +100 coins, Starter Pack.
## Also shows the 7-day login calendar once a day.

var main: Node
var diorama: _Diorama


func build_header(slot: HBoxContainer) -> void:
	var deaths := UITheme.pill("%s deaths" % UITheme.format_int(GameManager.total_deaths), Color(0.1, 0.07, 0.13, 0.85), Color(0, 0, 0, 0.6), "skull", 30)
	slot.add_child(deaths)
	slot.add_child(UITheme.label("★ %d" % GameManager.total_stars(), 34, UITheme.GOLD, Color("#2B1B33")))


func _ready() -> void:
	var row := HBoxContainer.new()
	row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	row.add_theme_constant_override("separation", 28)
	add_child(row)

	var left := VBoxContainer.new()
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.size_flags_stretch_ratio = 1.15
	left.add_theme_constant_override("separation", 6)
	row.add_child(left)
	var title := _ComicTitle.new()
	title.name = "ComicTitle"
	title.custom_minimum_size = Vector2(0, 250)
	left.add_child(title)
	diorama = _Diorama.new()
	diorama.name = "Diorama"
	diorama.size_flags_vertical = Control.SIZE_EXPAND_FILL
	left.add_child(diorama)

	var col := VBoxContainer.new()
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.alignment = BoxContainer.ALIGNMENT_CENTER
	col.add_theme_constant_override("separation", 16)
	row.add_child(col)
	if LiveOps.get_bool("announce.enabled", false) and LiveOps.get_str("announce.text", "") != "":
		col.add_child(_announcement())
	col.add_child(_play_card())
	if GameManager.daily_unlocked():
		col.add_child(_daily_card())
	var small := HBoxContainer.new()
	small.add_theme_constant_override("separation", 14)
	col.add_child(small)
	if Studio.rewarded_enabled("freeCoins") and GameManager.levels_played >= 1:
		var amt := LiveOps.get_int("economy.videoCoins", 100)
		small.add_child(_wide_button("video", "+%d coins" % amt, UITheme.RED, UITheme.RED_DARK, func() -> void:
			Studio.show_rewarded("freeCoins", func() -> void:
				GameManager.add_coins(amt)
				AudioSynth.play_coin()
				main.toast("+%d coins!" % amt)
				main.show_screen("home"))))
	if Studio.store_ready() and not GameManager.starter_bought and LiveOps.get_bool("shop.starterPack.enabled", true) and GameManager.levels_played >= 2:
		small.add_child(_wide_button("crown", "Starter Pack " + Studio.product_price("starter_pack"), UITheme.PURPLE, UITheme.PURPLE_DARK, func() -> void: main.show_screen("shop")))
	_check_login.call_deferred()


func refresh() -> void:
	pass


func _play_card() -> Control:
	var n := GameManager.next_level()
	var hard := Levels.is_hard(n)
	var w := Levels.world_of(n)
	RoomGen.prefetch(n)   # build it in the background while the player looks at the menu
	var card := UITheme.card(UITheme.CREAM, Color(w["accent"]).darkened(0.2), 22)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	card.add_child(v)
	var section := "⚠ HARD ROOM · 3 FLOORS · x%d COINS" % LiveOps.get_int("trickdoor.hardCoinsMultiplier", 3) if hard else Levels.world_name(n).to_upper()
	v.add_child(UITheme.label(section, 28, UITheme.RED if hard else Color(w["accent"]).lightened(0.2), Color(0, 0, 0, 0), HORIZONTAL_ALIGNMENT_CENTER))
	v.add_child(UITheme.label("ROOM %d · %s" % [n, Levels.title(n).to_upper()], 42, Color.WHITE, Color("#2B1B33"), HORIZONTAL_ALIGNMENT_CENTER))
	var d := GameManager.deaths_on(str(n))
	if d > 0:
		v.add_child(UITheme.label("You died here %d time%s. Again?" % [d, "" if d == 1 else "s"], 26, UITheme.INK_SOFT, Color(0, 0, 0, 0), HORIZONTAL_ALIGNMENT_CENTER))
	var b := UITheme.make_button("PLAY", Color("#1FBF75"), Color("#0E7A49"), 88, 170)
	b.add_theme_font_override("font", UITheme.title_font())
	b.add_theme_constant_override("outline_size", 14)
	b.name = "PlayButton"
	b.clip_contents = true
	b.pressed.connect(func() -> void: main.play_level(str(n)))
	var shine := _Shine.new()
	shine.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shine.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(shine)
	v.add_child(b)
	b.resized.connect(func() -> void: b.pivot_offset = b.size / 2.0)
	var pulse := b.create_tween().set_loops()
	pulse.tween_property(b, "scale", Vector2(1.04, 1.04), 0.55).set_trans(Tween.TRANS_SINE)
	pulse.tween_property(b, "scale", Vector2.ONE, 0.55).set_trans(Tween.TRANS_SINE)
	return card


func _daily_card() -> Control:
	var card := UITheme.card(Color("#3A2140"), UITheme.GOLD_DARK, 16)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 16)
	card.add_child(h)
	var ic := IconRect.new()
	ic.kind = "calendar"
	ic.custom_minimum_size = Vector2(88, 88)
	h.add_child(ic)
	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(v)
	v.add_child(UITheme.label("DAILY MIRROR ROOM", 32, UITheme.GOLD))
	var streak := GameManager.daily_streak()
	v.add_child(UITheme.label("Streak: %d day%s · +%d coins" % [streak, "" if streak == 1 else "s", LiveOps.get_int("daily.reward", 150)], 26, UITheme.INK_SOFT))
	var done := GameManager.is_daily_done()
	var b := UITheme.make_button("DONE" if done else "PLAY", UITheme.GREY if done else UITheme.ORANGE, UITheme.GREY_DARK if done else UITheme.ORANGE_DARK, 34, 86)
	b.custom_minimum_size = Vector2(190, 86)
	b.pressed.connect(func() -> void:
		if done:
			main.toast("Come back tomorrow for a new mirror room!")
		else:
			main.play_level("daily"))
	h.add_child(b)
	return card


func _wide_button(icon: String, text: String, bg: Color, edge: Color, cb: Callable) -> Button:
	var b := UITheme.make_button("", bg, edge, 30, 92)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var h := HBoxContainer.new()
	h.set_anchors_preset(Control.PRESET_FULL_RECT)
	h.alignment = BoxContainer.ALIGNMENT_CENTER
	h.add_theme_constant_override("separation", 12)
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var ic := IconRect.new()
	ic.kind = icon
	ic.custom_minimum_size = Vector2(60, 60)
	ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.add_child(ic)
	var l := UITheme.label(text, 30, Color.WHITE, edge)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.add_child(l)
	b.add_child(h)
	b.pressed.connect(cb)
	return b


func _announcement() -> Control:
	var card := UITheme.card(Color("#3A2140"), UITheme.GOLD_DARK, 18)
	var v := VBoxContainer.new()
	card.add_child(v)
	if LiveOps.get_str("announce.title", "") != "":
		v.add_child(UITheme.label(LiveOps.get_str("announce.title", ""), 34, UITheme.GOLD))
	v.add_child(UITheme.rich(LiveOps.get_str("announce.text", ""), 28, UITheme.INK))
	var btn_text := LiveOps.get_str("announce.button", "")
	var link := LiveOps.get_str("announce.link", "")
	if btn_text != "" and link != "":
		var b := UITheme.make_button(btn_text, UITheme.GOLD, UITheme.GOLD_DARK, 30, 80)
		b.pressed.connect(func() -> void:
			if link.begins_with("http"):
				OS.shell_open(link)
			elif main.SCREENS.has(link):
				main.show_screen(link))
		v.add_child(b)
	return card




# --- Login calendar ----------------------------------------------------------------
func _check_login() -> void:
	if main == null or main.has_modal() or OS.get_cmdline_user_args().has("--selftest"):
		return
	var info := GameManager.check_login_reward()
	if info.is_empty():
		return
	show_login(info)


func show_login(info: Dictionary) -> void:
	var vb: VBoxContainer = main.open_modal("DAILY GIFT · DAY %d" % int(info["day"]), UITheme.GOLD_DARK, false, 1100)
	var grid := HBoxContainer.new()
	grid.add_theme_constant_override("separation", 8)
	grid.alignment = BoxContainer.ALIGNMENT_CENTER
	vb.add_child(grid)
	var rewards: Array = LiveOps.get_list("login.rewards", [40, 60, 80, 100, 130, 160, 250])
	for d in 7:
		var p := PanelContainer.new()
		var today := d + 1 == int(info["day"])
		var past := d + 1 < int(info["day"])
		p.add_theme_stylebox_override("panel", UITheme.box(UITheme.GOLD if today else (UITheme.GREEN_DARK if past else Color("#3A2E44")), Color.BLACK, 14, 4, 0, 8))
		p.custom_minimum_size = Vector2(130, 0)
		var cv := VBoxContainer.new()
		cv.add_child(UITheme.label("Day %d" % (d + 1), 24, Color.WHITE, Color(0, 0, 0, 0), HORIZONTAL_ALIGNMENT_CENTER))
		var ic := IconRect.new()
		ic.kind = "bulb" if d == 6 else "coin"
		ic.custom_minimum_size = Vector2(70, 60)
		cv.add_child(ic)
		cv.add_child(UITheme.label(str(rewards[mini(d, rewards.size() - 1)]) + (" +2 hints" if d == 6 else ""), 22, Color.WHITE, Color(0, 0, 0, 0), HORIZONTAL_ALIGNMENT_CENTER))
		p.add_child(cv)
		grid.add_child(p)
	vb.add_child(UITheme.rich("Come back every day! Day 7 also gives [b]2 hints[/b].", 30, UITheme.INK, true))
	var specs := [["Claim", UITheme.GREEN, UITheme.GREEN_DARK, func() -> void:
		main.close_modal()
		GameManager.claim_login_reward(info, 1)
		AudioSynth.play_coin()]]
	if LiveOps.get_bool("rewards.doubleWithVideo", true) and Studio.rewarded_enabled("doubleCoins"):
		specs.push_front(["x2 (video)", UITheme.RED, UITheme.RED_DARK, func() -> void:
			Studio.show_rewarded("doubleCoins", func() -> void:
				main.close_modal()
				GameManager.claim_login_reward(info, 2)
				AudioSynth.play_coin())])
	main.modal_buttons(vb, specs)


## The player walks toward a door, which runs away. Forever.

## A light band that sweeps across the PLAY button every few seconds.
class _Shine extends Control:
	var _t := 0.0

	func _process(d: float) -> void:
		_t += d
		queue_redraw()

	func _draw() -> void:
		var cyc := fmod(_t, 2.6) / 0.7
		if cyc > 1.0:
			return
		var x := lerpf(-size.y, size.x + size.y, cyc)
		var w := size.y * 0.45
		draw_colored_polygon(PackedVector2Array([Vector2(x, 0), Vector2(x + w, 0), Vector2(x + w - size.y * 0.5, size.y), Vector2(x - size.y * 0.5, size.y)]), Color(1, 1, 1, 0.28))
		draw_colored_polygon(PackedVector2Array([Vector2(x + w * 1.25, 0), Vector2(x + w * 1.45, 0), Vector2(x + w * 1.45 - size.y * 0.5, size.y), Vector2(x + w * 1.25 - size.y * 0.5, size.y)]), Color(1, 1, 1, 0.18))


## Chunky tilted comic logo. The first O of DOOR is a trapdoor: every few seconds it creaks
## open (eyes + teeth glow inside) and snaps shut with a little jolt.
class _ComicTitle extends Control:
	const INK := Color("#1D1E2C")
	const YEL := Color("#FFD54F")
	var _t := 0.0
	var _next := 2.0
	var _open := 0.0        # 0 closed .. 1 open
	var _phase := ""        # "", opening, holding, closing
	var _hold := 0.0
	var _jolt := 0.0
	var _font: Font

	func _ready() -> void:
		_font = UITheme.title_font()
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _process(d: float) -> void:
		_t += d
		_jolt = maxf(0.0, _jolt - d * 5.0)
		match _phase:
			"":
				_next -= d
				if _next <= 0.0:
					_phase = "opening"
			"opening":
				_open = minf(1.0, _open + d / 0.45)   # slow creak
				if _open >= 1.0:
					_phase = "holding"
					_hold = 0.8
			"holding":
				_hold -= d
				if _hold <= 0.0:
					_phase = "closing"
			"closing":
				_open = maxf(0.0, _open - d / 0.06)   # snap!
				if _open <= 0.0:
					_phase = ""
					_jolt = 1.0
					_next = randf_range(2.5, 4.5)
		queue_redraw()

	func _word(pos: Vector2, text: String, fs: int, fill: Color) -> void:
		for i in range(7, 0, -1):   # chunky 3D depth
			draw_string_outline(_font, pos + Vector2(i, i) * 0.9, text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 18, INK)
			draw_string(_font, pos + Vector2(i, i) * 0.9, text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, INK)
		draw_string_outline(_font, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 18, INK)
		draw_string(_font, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, fill)

	func _draw() -> void:
		var fs := int(clampf(size.y * 0.46, 60.0, 130.0))
		var jolt := Vector2(randf_range(-1, 1), randf_range(-1, 1)) * 4.0 * _jolt
		draw_set_transform(Vector2(24, fs * 0.98) + jolt, -0.07, Vector2.ONE)
		_word(Vector2(0, 0), "TRICK", fs, Color.WHITE)
		var y2 := fs * 0.92
		var x := fs * 0.35
		var dw := _font.get_string_size("D", HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		var ow := _font.get_string_size("O", HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		_word(Vector2(x, y2), "DOOR", fs, YEL)
		# the trapdoor inside the first O
		var c := Vector2(x + dw + ow * 0.5, y2 - fs * 0.355)
		var rx := ow * 0.19
		var ry := fs * 0.19
		if _open > 0.0:
			var h := ry * 2.0 * _open
			var top := c.y - ry
			var pts := PackedVector2Array()
			for i in 20:
				var a := TAU * i / 20.0
				pts.append(Vector2(c.x + cos(a) * rx, top + h / 2.0 + sin(a) * h / 2.0))
			draw_colored_polygon(pts, INK)
			if _open > 0.45:
				var glow := Color(1.0, 0.92, 0.3, clampf((_open - 0.45) * 2.5, 0.0, 1.0))
				var ey := top + h * 0.38
				for sx in [-1.0, 1.0]:
					draw_circle(Vector2(c.x + sx * rx * 0.42, ey), rx * 0.2, glow)
				var ty := top + h * 0.72
				for k in 3:
					var tx := c.x - rx * 0.55 + k * rx * 0.55
					draw_colored_polygon(PackedVector2Array([Vector2(tx - rx * 0.2, ty), Vector2(tx + rx * 0.2, ty), Vector2(tx, ty + rx * 0.35)]), Color(1, 1, 1, glow.a))
			# the lid, swinging up on its top hinge
			var lid_h := ry * 2.0 * (1.0 - _open) + 4.0
			draw_rect(Rect2(c.x - rx * 1.05, c.y - ry - 4.0, rx * 2.1, minf(lid_h, 8.0)), INK)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


## Looping mini-room: the stickman runs for the door and the room trolls him.
class _Diorama extends Control:
	const LINES_START := ["Every door lies.", "Easy one.", "Trust me.", "Here we go!", "Door, I'm coming!"]
	const LINES_DIE := ["Try again!", "Rude!", "Every door lies.", "Again?!", "Not fair!"]
	var view: WorldView
	var world: World
	var bot: Bot
	var _acc := 0.0
	var _wait := -1.0
	var _last := ""
	var _round := 0
	var lost := 0

	func _ready() -> void:
		clip_contents = true
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		view = WorldView.new()
		view.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		view.view_cells = Rect2(7, 8, 18, 8.7)
		view.quiet = true
		view.skin_id = GameManager.skin
		add_child(view)
		_next_round()

	static func rooms() -> Dictionary:
		var fl := "###############aa###############"
		return {
			"collapse": {"name": "demo", "map": Levels.room(["........P...............D.......", fl, fl, fl]),
				"t": [{"if": [13, 6, 13, 14], "do": [["drop", "a"]]}], "solve": [["go", 24.5]]},
			"spikes": {"name": "demo", "map": Levels.room(["........P.......ss......D.......", Levels.F, Levels.F, Levels.F]), "g": {"s": "hspike:up"},
				"t": [{"if": [14, 6, 14, 14], "do": [["pop", "s"]]}], "solve": [["go", 24.5]]},
			# the door runs off-screen and a spike pops where it stood
			"door": {"name": "demo", "map": Levels.room(["........P...............sD......", Levels.F, Levels.F, Levels.F]), "g": {"s": "hspike:up"},
				"t": [{"if": [21, 6, 21, 14], "do": [["door", 31, 14]]}, {"if": [22, 6, 22, 14], "after": 0, "do": [["pop", "s"]]}],
				"solve": [["go", 25.5]]},
			"win": {"name": "demo", "map": Levels.room(["........P...............D.......", fl, fl, fl]),
				"t": [{"if": [13, 6, 13, 14], "do": [["drop", "a"]]}], "solve": [["run", 14.0], ["jump", 19.0], ["go", 24.5]]},
		}

	func _next_round() -> void:
		var all := rooms()
		var keys := ["collapse", "spikes", "door"]
		var pick: String = keys[randi() % keys.size()]
		if _round % 4 == 3:
			pick = "win"
		while pick == _last and pick != "win":
			pick = keys[randi() % keys.size()]
		_last = pick
		_round += 1
		var lv: Dictionary = all[pick]
		world = World.new()
		world.setup(lv, 0)
		var was_dead := view.stick != null and view.stick.dead
		view.set_world(world, Levels.WORLDS[0])
		if not was_dead and view.stick:
			view.stick.revive(true)
		bot = Bot.new(lv["solve"])
		_wait = -1.0
		view.say(LINES_START[randi() % LINES_START.size()], 1.4)

	func _process(delta: float) -> void:
		if world == null:
			return
		if _wait >= 0.0:
			_wait -= delta
			if _wait < 0.0:
				_next_round()
			return
		_acc += minf(delta, 0.1)
		while _acc >= World.DT:
			_acc -= World.DT
			bot.think(world)
			world.step(bot.dir, bot.jump)
			for e in world.events:
				view.on_event(e[0], e[1])
			world.events.clear()
			if world.dead or world.won:
				break
		if world.dead and _wait < 0.0:
			lost += 1
			view.say(LINES_DIE[randi() % LINES_DIE.size()], 1.0)
			_wait = 1.1
		elif world.won and _wait < 0.0:
			view.say("Just testing, right?", 1.4)
			_wait = 1.6
		elif bot.done() and not world.won and _wait < 0.0:
			_wait = 0.8

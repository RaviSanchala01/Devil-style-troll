extends Control
## Home: logo + death counter on the left; next room (PLAY), Daily Mirror challenge,
## free coins video, starter pack and the Live Ops announcement on the right.
## Also shows the 7-day login calendar once a day.

var main: Node


func build_header(slot: HBoxContainer) -> void:
	slot.add_child(UITheme.label("TRICK DOOR", 54, Color.WHITE, Color("#2B1B33")))


func _ready() -> void:
	var row := HBoxContainer.new()
	row.set_anchors_preset(Control.PRESET_FULL_RECT)
	row.add_theme_constant_override("separation", 28)
	add_child(row)

	# left: brand + stats
	var left := VBoxContainer.new()
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.alignment = BoxContainer.ALIGNMENT_CENTER
	left.add_theme_constant_override("separation", 10)
	row.add_child(left)
	left.add_child(UITheme.label("Every door lies.", 48, Color.WHITE, Color("#2B1B33"), HORIZONTAL_ALIGNMENT_CENTER))
	var art := _HeroArt.new()
	art.custom_minimum_size = Vector2(0, 300)
	left.add_child(art)
	var deaths := UITheme.pill("%s deaths so far" % UITheme.format_int(GameManager.total_deaths), Color(0.1, 0.07, 0.13, 0.85), Color(0, 0, 0, 0.6), "skull", 34)
	deaths.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	left.add_child(deaths)
	left.add_child(UITheme.label("★ %d   ·   room %d" % [GameManager.total_stars(), GameManager.unlocked], 34, UITheme.GOLD, Color("#2B1B33"), HORIZONTAL_ALIGNMENT_CENTER))

	# right: actions
	var scroll := ScrollContainer.new()
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	row.add_child(scroll)
	var col := VBoxContainer.new()
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.add_theme_constant_override("separation", 16)
	scroll.add_child(col)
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
	if not GameManager.starter_bought and LiveOps.get_bool("shop.starterPack.enabled", true) and GameManager.levels_played >= 2:
		small.add_child(_wide_button("crown", "Starter Pack " + Studio.product_price("starter_pack"), UITheme.PURPLE, UITheme.PURPLE_DARK, func() -> void: main.show_screen("shop")))
	_check_login.call_deferred()


func refresh() -> void:
	pass


func _play_card() -> Control:
	var n := GameManager.next_level()
	var done_all := false
	var hard := Levels.is_hard(n)
	var w := Levels.world_of(n)
	RoomGen.prefetch(n)   # build it in the background while the player looks at the menu
	var card := UITheme.card(UITheme.CREAM, Color(w["accent"]).darkened(0.2), 24)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	card.add_child(v)
	var section := "⚠ HARD ROOM · 3 FLOORS · x%d COINS" % LiveOps.get_int("trickdoor.hardCoinsMultiplier", 3) if hard else Levels.world_name(n).to_upper()
	v.add_child(UITheme.label(section, 30, UITheme.RED if hard else Color(w["accent"]).lightened(0.2), Color(0, 0, 0, 0), HORIZONTAL_ALIGNMENT_CENTER))
	var title := "ROOM %d · %s" % [n, Levels.title(n).to_upper()]
	v.add_child(UITheme.label(title, 46, Color.WHITE, Color("#2B1B33"), HORIZONTAL_ALIGNMENT_CENTER))
	var d := GameManager.deaths_on(str(n))
	if d > 0 and not done_all:
		v.add_child(UITheme.label("You died here %d time%s. Again?" % [d, "" if d == 1 else "s"], 28, UITheme.INK_SOFT, Color(0, 0, 0, 0), HORIZONTAL_ALIGNMENT_CENTER))
	var b := UITheme.primary_button("PLAY" if not done_all else "ROOMS", 60, 130)
	b.name = "PlayButton"
	b.pressed.connect(func() -> void:
		if done_all:
			main.show_screen("levels")
		else:
			main.play_level(str(n)))
	v.add_child(b)
	var pulse := b.create_tween().set_loops()
	pulse.tween_property(b, "modulate", Color(1.12, 1.12, 1.12), 0.6)
	pulse.tween_property(b, "modulate", Color.WHITE, 0.6)
	return card


func _daily_card() -> Control:
	var card := UITheme.card(Color("#3A2140"), UITheme.GOLD_DARK, 18)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 16)
	card.add_child(h)
	var ic := IconRect.new()
	ic.kind = "calendar"
	ic.custom_minimum_size = Vector2(96, 96)
	h.add_child(ic)
	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(v)
	v.add_child(UITheme.label("DAILY MIRROR ROOM", 34, UITheme.GOLD))
	var streak := GameManager.daily_streak()
	v.add_child(UITheme.label("A known room, flipped. Streak: %d day%s · +%d coins" % [streak, "" if streak == 1 else "s", LiveOps.get_int("daily.reward", 150)], 26, UITheme.INK_SOFT))
	var done := GameManager.is_daily_done()
	var b := UITheme.make_button("DONE" if done else "PLAY", UITheme.GREY if done else UITheme.ORANGE, UITheme.GREY_DARK if done else UITheme.ORANGE_DARK, 34, 90)
	b.custom_minimum_size = Vector2(200, 90)
	b.pressed.connect(func() -> void:
		if done:
			main.toast("Come back tomorrow for a new mirror room!")
		else:
			main.play_level("daily"))
	h.add_child(b)
	return card


func _wide_button(icon: String, text: String, bg: Color, edge: Color, cb: Callable) -> Button:
	var b := UITheme.make_button("", bg, edge, 30, 96)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var h := HBoxContainer.new()
	h.set_anchors_preset(Control.PRESET_FULL_RECT)
	h.alignment = BoxContainer.ALIGNMENT_CENTER
	h.add_theme_constant_override("separation", 12)
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var ic := IconRect.new()
	ic.kind = icon
	ic.custom_minimum_size = Vector2(64, 64)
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
class _HeroArt extends Control:
	var _t := 0.0

	func _process(d: float) -> void:
		_t += d
		queue_redraw()

	func _draw() -> void:
		var s := size
		var block := Color(Levels.WORLDS[0]["block"])
		var gy := s.y - 40.0
		draw_rect(Rect2(s.x * 0.08, gy, s.x * 0.84, 40), block)
		draw_rect(Rect2(s.x * 0.08, gy, s.x * 0.84, 6), block.lightened(0.2))
		var cyc := fmod(_t, 4.0) / 4.0
		var px := lerpf(s.x * 0.18, s.x * 0.62, minf(1.0, cyc * 1.4))
		var dx := s.x * 0.72 + (s.x * 0.12 * clampf((cyc - 0.55) * 5.0, 0.0, 1.0))
		PlayerArt.paint_player(self, Vector2(px, gy), Vector2(2.2, 2.2) * Vector2(1.0, 1.0 + 0.05 * sin(_t * 12.0)), GameManager.skin, 1, _t)
		PlayerArt.paint_door(self, Rect2(dx - 45, gy - 170, 90, 170), block, Color(Levels.WORLDS[0]["accent"]), 0.5)
